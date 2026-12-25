import XCTest
@_spi(Bridge) @testable import REES46

/// The loyalty program's one-time codes end to end over the stub server: the namespace's
/// `loyalty.sendCode` and `loyalty.checkCode` on the new core, the root `sendLoyaltyCode` and
/// `checkLoyaltyCode` and the kit's `PersonalizationLoyaltyAuthSource` on both cores — the verb, the path
/// and the fields — `shop_id` and the method's own, none of the device's —, every answer the live API
/// gives, and a secret, a phone and a code that never reach the log. The kit's login with codes of 4
/// digits on the source. The cases of each request and answer are the package's
/// (`LoyaltyCodesPackageTests`). No real server: the stub answers.
final class LoyaltyCodesTests: CoreScenarioTestCase {

    private let secret = "the-shop-secret-5d1e"
    private let phone = "+7 (999) 123-45-67"
    private let digits = "79991234567"

    private static let success = StubReply(json: #"{"status":"success"}"#)
    private static let wrongCode = StubReply(400, json: #"{"status":"error","message":"Value of `code` is not correct"}"#)
    private static let noIdentifier = StubReply(400, json: #"{"status":"error","message":"Parameter `identifier` is missing or empty"}"#)
    private static let noCampaign = StubReply(400, json: #"{"status":"error","message":"Transactional campaign for SMS notifications is not configured"}"#)
    private static let refused = StubReply(403, json: "")
    private static let failed = StubReply(500, json: #"{"status":"error","message":"Internal error"}"#)

    // MARK: - Helpers

    private func send(_ sdk: PersonalizationSDK, phone: String? = nil, event: String = "login") -> Result<Void, Rees46.SdkError> {
        let done = expectation(description: "sendCode")
        let result = Locked<Result<Void, Rees46.SdkError>?>(nil)
        sdk.loyalty.sendCode(shopSecret: secret, phone: phone ?? self.phone, event: event) {
            XCTAssertTrue(Thread.isMainThread)
            result.current = $0
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return result.current ?? .failure(.cancelled)
    }

    private func check(_ sdk: PersonalizationSDK, code: String = "1234") -> Result<Bool, Rees46.SdkError> {
        let done = expectation(description: "checkCode")
        let result = Locked<Result<Bool, Rees46.SdkError>?>(nil)
        sdk.loyalty.checkCode(shopSecret: secret, phone: phone, event: "login", code: code) {
            XCTAssertTrue(Thread.isMainThread)
            result.current = $0
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return result.current ?? .failure(.cancelled)
    }

    /// The root method's result, and the whole error `Rees46.BridgeErrors` had while the completion ran.
    private func rootSend(_ sdk: PersonalizationSDK, secret: String? = nil, event: String = "registration") -> (Result<Void, SdkError>, Rees46.SdkError?) {
        let done = expectation(description: "sendLoyaltyCode")
        let result = Locked<(Result<Void, SdkError>, Rees46.SdkError?)?>(nil)
        sdk.sendLoyaltyCode(shopSecret: secret ?? self.secret, phone: phone, event: event) {
            XCTAssertTrue(Thread.isMainThread)
            result.current = ($0, Rees46.BridgeErrors.currentError())
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return result.current ?? (.failure(.noError), nil)
    }

    private func rootCheck(_ sdk: PersonalizationSDK, code: String = "1234") -> (Result<Bool, SdkError>, Rees46.SdkError?) {
        let done = expectation(description: "checkLoyaltyCode")
        let result = Locked<(Result<Bool, SdkError>, Rees46.SdkError?)?>(nil)
        sdk.checkLoyaltyCode(shopSecret: secret, phone: phone, event: "registration", code: code) {
            XCTAssertTrue(Thread.isMainThread)
            result.current = ($0, Rees46.BridgeErrors.currentError())
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return result.current ?? (.failure(.noError), nil)
    }

    private func run<T>(_ work: @escaping () async -> T) -> T? {
        let done = expectation(description: "async")
        let result = Locked<T?>(nil)
        _Concurrency.Task {
            result.current = await work()
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return result.current
    }

    private func message(_ error: SdkError?) -> String? {
        if case .custom(let text)? = error { return text }
        return nil
    }

    private func error<T>(_ result: Result<T, SdkError>) -> SdkError? {
        if case .failure(let error) = result { return error }
        return nil
    }

    // MARK: - The namespace, new core

    func test_the_namespace_sends_the_code_with_shop_id_and_its_own_fields_alone() throws {
        let shop = newShop()
        let sdk = makeV2(shop)
        answer("/loyalty/otp/send", Self.success)
        XCTAssertNoThrow(try send(sdk).get())
        let sent = try XCTUnwrap(requests("/loyalty/otp/send", shop).last)
        XCTAssertEqual(sent.method, "POST")
        XCTAssertEqual(sent.body as NSDictionary, [
            "shop_id": shop, "shop_secret": secret, "identifier": phone, "event": "login",
        ] as NSDictionary, "the phone as it is; no did, sid, seance, segment or stream of the device")
        XCTAssertTrue(sent.query.isEmpty)

        answer("/loyalty/otp/check", Self.success)
        XCTAssertEqual(try check(sdk).get(), true)
        let checked = try XCTUnwrap(requests("/loyalty/otp/check", shop).last)
        XCTAssertEqual(checked.method, "GET")
        XCTAssertEqual(checked.query, ["shop_id": shop, "shop_secret": secret, "identifier": phone, "event": "login", "code": "1234"])

        let secret = self.secret, phone = self.phone
        XCTAssertEqual(run { (try? await sdk.loyalty.sendCode(shopSecret: secret, phone: phone, event: "registration")) != nil }, true)
        XCTAssertEqual(requests("/loyalty/otp/send", shop).last?.body["event"] as? String, "registration")
        XCTAssertEqual(run { (try? await sdk.loyalty.checkCode(shopSecret: secret, phone: phone, event: "registration", code: "5678")) ?? false }, true)
        XCTAssertEqual(requests("/loyalty/otp/check", shop).last?.query["code"], "5678")
        sdk.release()
    }

    func test_the_namespace_reads_a_wrong_code_as_false_and_every_other_refusal_as_its_http_code() {
        let shop = newShop()
        let sdk = makeV2(shop)
        answer("/loyalty/otp/check", Self.wrongCode)
        XCTAssertEqual(try? check(sdk).get(), false, "a wrong code is an answer, not an error")
        answer("/loyalty/otp/check", Self.noIdentifier)
        XCTAssertEqual(check(sdk).failure, .http(code: 400, serverCode: nil))
        answer("/loyalty/otp/check", Self.refused)
        XCTAssertEqual(check(sdk).failure, .http(code: 403, serverCode: nil))
        answer("/loyalty/otp/check", Self.failed)
        XCTAssertEqual(check(sdk).failure, .http(code: 500, serverCode: nil))
        answer("/loyalty/otp/send", Self.wrongCode)
        XCTAssertEqual(send(sdk).failure, .http(code: 400, serverCode: nil), "a send has no wrong code")
        answer("/loyalty/otp/send", Self.noCampaign)
        XCTAssertEqual(send(sdk).failure, .http(code: 400, serverCode: nil))
        answer("/loyalty/otp/send", StubReply.noAnswer)
        XCTAssertEqual(send(sdk).failure, .network)
        answer("/loyalty/otp/send", StubReply(json: #"{"status":"error","message":"no"}"#))
        XCTAssertEqual(send(sdk).failure, .decoding, "a 2xx that says error is not a success")
        sdk.release()
    }

    func test_the_namespace_refuses_empty_arguments_and_an_event_of_other_characters_before_sending() {
        let shop = newShop()
        let sdk = makeV2(shop)
        XCTAssertEqual(send(sdk, phone: " ").failure.map(isInvalidArgument), true)
        XCTAssertEqual(send(sdk, event: "").failure.map(isInvalidArgument), true)
        XCTAssertEqual(send(sdk, event: "Login").failure.map(isInvalidArgument), true)
        XCTAssertEqual(send(sdk, event: "log-in").failure.map(isInvalidArgument), true)
        XCTAssertEqual(check(sdk, code: " ").failure.map(isInvalidArgument), true)
        XCTAssertTrue(requests("/loyalty/otp/send", shop).isEmpty)
        XCTAssertTrue(requests("/loyalty/otp/check", shop).isEmpty)
        sdk.release()
    }

    func test_on_the_old_core_the_namespace_is_not_initialized_and_sends_nothing() {
        let shop = newShop()
        let sdk = makeLegacy(shop)
        XCTAssertEqual(send(sdk).failure, .notInitialized)
        XCTAssertEqual(check(sdk).failure, .notInitialized)
        XCTAssertTrue(requests("/loyalty/otp/send", shop).isEmpty)
        XCTAssertTrue(requests("/loyalty/otp/check", shop).isEmpty)
        sdk.release()
    }

    private func isInvalidArgument(_ error: Rees46.SdkError) -> Bool {
        if case .invalidArgument = error { return true }
        return false
    }

    // MARK: - The root methods, both cores

    func test_the_root_methods_send_shop_id_and_their_own_fields_alone_on_either_core() throws {
        for coreV2 in [false, true] {
            let shop = newShop()
            let sdk = coreV2 ? makeV2(shop) : makeLegacy(shop)
            answer("/loyalty/otp/send", Self.success)
            answer("/loyalty/otp/check", Self.success, Self.wrongCode)
            XCTAssertNil(error(rootSend(sdk).0), "core v2 \(coreV2)")
            XCTAssertEqual(try? rootCheck(sdk).0.get(), true, "core v2 \(coreV2)")
            XCTAssertEqual(try? rootCheck(sdk).0.get(), false, "core v2 \(coreV2): a wrong code")

            let sent = try XCTUnwrap(requests("/loyalty/otp/send", shop).last)
            XCTAssertEqual(sent.method, "POST")
            XCTAssertEqual(sent.body as NSDictionary, [
                "shop_id": shop, "shop_secret": secret, "identifier": phone, "event": "registration",
            ] as NSDictionary, "core v2 \(coreV2): no did, sid, seance, segment or stream")
            let checked = try XCTUnwrap(requests("/loyalty/otp/check", shop).last)
            XCTAssertEqual(checked.method, "GET")
            XCTAssertEqual(checked.query, [
                "shop_id": shop, "shop_secret": secret, "identifier": phone, "event": "registration", "code": "1234",
            ], "core v2 \(coreV2)")
            sdk.release()
        }
    }

    func test_the_root_methods_give_the_servers_message_and_the_whole_error_behind_on_either_core() {
        for coreV2 in [false, true] {
            let shop = newShop()
            let sdk = coreV2 ? makeV2(shop) : makeLegacy(shop)
            answer("/loyalty/otp/send", Self.noCampaign)
            let campaign = rootSend(sdk)
            XCTAssertEqual(message(error(campaign.0)), "Transactional campaign for SMS notifications is not configured", "core v2 \(coreV2)")
            XCTAssertEqual(campaign.1, .http(code: 400, serverCode: nil))

            answer("/loyalty/otp/check", Self.noIdentifier)
            let identifier = rootCheck(sdk)
            XCTAssertEqual(message(error(identifier.0)), "Parameter `identifier` is missing or empty", "core v2 \(coreV2): a GET too")
            XCTAssertEqual(identifier.1, .http(code: 400, serverCode: nil))

            answer("/loyalty/otp/send", Self.refused)
            let refused = rootSend(sdk)
            XCTAssertNotNil(error(refused.0))
            XCTAssertNil(message(error(refused.0)), "core v2 \(coreV2): a 403 has no message")
            XCTAssertEqual(refused.1, .http(code: 403, serverCode: nil), "core v2 \(coreV2)")

            let empty = rootSend(sdk, secret: " ")
            XCTAssertEqual(message(error(empty.0)), "shopSecret is empty", "core v2 \(coreV2)")
            XCTAssertEqual(empty.1, .invalidArgument("shopSecret is empty"))
            XCTAssertEqual(requests("/loyalty/otp/send", shop).count, 2, "core v2 \(coreV2): a refused argument sends nothing")
            sdk.release()
        }
    }

    func test_the_secret_the_phone_and_the_code_never_reach_the_log() {
        let code = "8642"
        for coreV2 in [false, true] {
            let shop = newShop()
            let sdk = coreV2 ? makeV2(shop) : makeLegacy(shop)
            let source = PersonalizationLoyaltyAuthSource(sdk: sdk, shopSecret: secret)
            for reply in [Self.refused, Self.noIdentifier, Self.failed, StubReply(json: "not json")] {
                answer("/loyalty/otp/send", reply)
                answer("/loyalty/otp/check", reply)
                _ = run { await source.sendCode(phone: self.phone, purpose: .login) }
                _ = run { await source.checkCode(phone: self.phone, code: code, purpose: .login, form: nil) }
                _ = rootCheck(sdk, code: code)
            }
            if coreV2 {
                _ = check(sdk, code: code)
            }
            sdk.release()
        }
        drainMainQueue()
        let lines = heard.flatMap { [$0.message] + $0.context.values }
        XCTAssertFalse(lines.isEmpty)
        for value in [secret, digits, "999) 123", code] {
            XCTAssertFalse(lines.contains { $0.contains(value) }, "the log has none of the secret, the phone or the code")
        }
        XCTAssertTrue(lines.contains { $0.contains("the loyalty code's check failed: http 403") }, "the kind of the failure is there")
    }

    // MARK: - The kit's source

    func test_the_kit_source_sends_the_phones_digits_and_the_purposes_event_on_either_core() throws {
        for coreV2 in [false, true] {
            let shop = newShop()
            let sdk = coreV2 ? makeV2(shop) : makeLegacy(shop)
            let source = PersonalizationLoyaltyAuthSource(sdk: sdk, shopSecret: secret)
            answer("/loyalty/otp/send", Self.success)
            answer("/loyalty/otp/check", Self.success)
            XCTAssertEqual(run { await source.sendCode(phone: self.phone, purpose: .registration) }, .ok)
            XCTAssertEqual(run { await source.checkCode(phone: self.phone, code: "4321", purpose: .registration, form: nil) }, .ok)
            XCTAssertEqual(run { await source.sendCode(phone: "8 999 123 45 67", purpose: .login) }, .ok)
            let sends = requests("/loyalty/otp/send", shop)
            XCTAssertEqual(sends.map { $0.body["identifier"] as? String }, [digits, "89991234567"], "core v2 \(coreV2): digits only")
            XCTAssertEqual(sends.map { $0.body["event"] as? String }, ["registration", "login"])
            XCTAssertTrue(sends.allSatisfy { $0.body["shop_secret"] as? String == secret && $0.body["shop_id"] as? String == shop })
            let checked = try XCTUnwrap(requests("/loyalty/otp/check", shop).last)
            XCTAssertEqual(checked.query, [
                "shop_id": shop, "shop_secret": secret, "identifier": digits, "event": "registration", "code": "4321",
            ], "core v2 \(coreV2)")
            sdk.release()
        }
    }

    func test_the_kit_source_reads_every_answer_on_either_core() {
        for coreV2 in [false, true] {
            let shop = newShop()
            let sdk = coreV2 ? makeV2(shop) : makeLegacy(shop)
            let source = PersonalizationLoyaltyAuthSource(sdk: sdk, shopSecret: secret)
            let sends: [(StubReply?, PersonalizationAuthResult)] = [
                (Self.success, .ok),
                (Self.noCampaign, .error("Transactional campaign for SMS notifications is not configured")),
                (Self.noIdentifier, .error("Parameter `identifier` is missing or empty")),
                (Self.wrongCode, .error("Value of `code` is not correct")),
                (Self.refused, .error("The shop's secret was not accepted")),
                (Self.failed, .error("Internal error")),
                (StubReply(502, json: "<html>"), .error(nil)),
                (StubReply.noAnswer, .error(nil)),
            ]
            for (reply, expected) in sends {
                answer("/loyalty/otp/send", reply)
                XCTAssertEqual(run { await source.sendCode(phone: self.phone, purpose: .login) }, expected, "core v2 \(coreV2): \(expected)")
            }
            let checks: [(StubReply?, PersonalizationAuthResult)] = [
                (Self.success, .ok),
                (Self.wrongCode, .wrongCode),
                (Self.noIdentifier, .error("Parameter `identifier` is missing or empty")),
                (Self.refused, .error("The shop's secret was not accepted")),
                (StubReply(json: #"{"status":"error"}"#), .error(nil)),
                (StubReply.noAnswer, .error(nil)),
            ]
            for (reply, expected) in checks {
                answer("/loyalty/otp/check", reply)
                XCTAssertEqual(run { await source.checkCode(phone: self.phone, code: "1234", purpose: .login, form: nil) }, expected, "core v2 \(coreV2): \(expected)")
            }
            source.secretNotAcceptedText = "Секрет магазина не принят"
            answer("/loyalty/otp/send", Self.refused)
            XCTAssertEqual(run { await source.sendCode(phone: self.phone, purpose: .login) }, .error("Секрет магазина не принят"), "the host's text")
            sdk.release()
        }
    }

    func test_a_phone_without_digits_is_an_error_of_the_screens_own_and_nothing_goes() {
        let shop = newShop()
        let sdk = makeLegacy(shop)
        let source = PersonalizationLoyaltyAuthSource(sdk: sdk, shopSecret: secret)
        XCTAssertEqual(run { await source.sendCode(phone: "+()", purpose: .login) }, .error(nil))
        XCTAssertEqual(run { await PersonalizationLoyaltyAuthSource(sdk: sdk, shopSecret: "").sendCode(phone: self.phone, purpose: .login) }, .error(nil))
        XCTAssertTrue(requests("/loyalty/otp/send", shop).isEmpty)
        sdk.release()
    }

    func test_a_source_on_another_conformer_is_an_error_and_sends_nothing() {
        let source = PersonalizationLoyaltyAuthSource(sdk: FakeSDK(shopId: "fake-loyalty"), shopSecret: secret)
        XCTAssertEqual(run { await source.sendCode(phone: self.phone, purpose: .login) }, .error(nil))
        XCTAssertEqual(run { await source.checkCode(phone: self.phone, code: "1234", purpose: .login, form: nil) }, .error(nil))
    }

    // MARK: - The kit's login on the source, codes of 4 digits

    func test_the_login_on_the_loyalty_source_takes_codes_of_four_digits() throws {
        let shop = newShop()
        let sdk = makeLegacy(shop)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let screen = PersonalizationLoginScreen()
        screen.frame = window.bounds
        screen.reportScreen = { _, _ in }
        var toasts: [String] = []
        var signedIn: [String] = []
        screen.showToast = { toasts.append($0) }
        screen.onSignedIn = { signedIn.append($0) }
        screen.source = PersonalizationLoyaltyAuthSource(sdk: sdk, shopSecret: secret)
        screen.codeField.length = 4
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
        defer { window.isHidden = true }

        // Ten zeros: the server keeps no digits of them and refuses; the code step does not open.
        answer("/loyalty/otp/send", Self.noIdentifier, Self.success)
        screen.phoneField.editForTest("0000000000")
        screen.getCode.button.sendActions(for: .touchUpInside)
        XCTAssertTrue(spin(until: { !toasts.isEmpty }), "the server's error is shown")
        XCTAssertEqual(toasts, ["Parameter `identifier` is missing or empty"])
        XCTAssertEqual(screen.step, .phone)

        screen.phoneField.editForTest(phone)
        screen.getCode.button.sendActions(for: .touchUpInside)
        XCTAssertTrue(spin(until: { screen.step == .code }), "the code went")
        XCTAssertEqual(requests("/loyalty/otp/send", shop).map { $0.body["identifier"] as? String }, ["0000000000", digits])

        answer("/loyalty/otp/check", Self.wrongCode, Self.success)
        screen.codeField.typeForTest("123")
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled)
        spin(until: { false }, seconds: 0.2)
        XCTAssertTrue(requests("/loyalty/otp/check", shop).isEmpty, "three digits of four are not a code")
        screen.codeField.typeForTest("4")
        XCTAssertTrue(spin(until: { screen.codeField.danger }), "the server's wrong code is the field's error")
        XCTAssertEqual(requests("/loyalty/otp/check", shop).last?.query["code"], "1234")
        XCTAssertTrue(screen.codeStep.confirm.button.isEnabled, "Confirm checks four digits again")

        screen.fillCode("Your code: 5678")
        XCTAssertTrue(spin(until: { signedIn.count == 1 }), "a code of four digits from an SMS signs in")
        XCTAssertEqual(signedIn, [phone])
        XCTAssertEqual(requests("/loyalty/otp/check", shop).last?.query["code"], "5678")
        XCTAssertEqual(toasts.count, 1)
        sdk.release()
    }
}

private extension Result {

    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
