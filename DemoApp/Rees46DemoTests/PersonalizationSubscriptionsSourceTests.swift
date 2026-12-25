import XCTest
@_spi(Bridge) @testable import REES46

/// Where the subscriptions screen reads and writes, on the stub server: `GET subscriptions/check` and
/// `POST subscriptions/manage` of the device on both cores — the namespace on the new one, the
/// instance's own requests on the old one, which an app on iOS runs —, the flags read by their names
/// and only the flags given sent. A device the server does not know yet (400, "Client not found") is
/// subscribed to nothing on the old core; any other refusal is an error.
final class PersonalizationSubscriptionsSourceTests: ContractTestCase {

    private static let unknownClient = #"{"status":"error","message":"Client not found"}"#

    func test_the_old_core_reads_through_the_instance_and_the_new_one_through_the_namespace() {
        onBothCores { sdk in
            let source = SubscriptionsSource.of(sdk)
            answer("/subscriptions/check", json: #"{"email_transactional": true, "sms_bulk": true, "max_chain": true, "web_push_bulk": true}"#)

            let flags = success(outcome { completion in source.check(completion) })
            XCTAssertEqual(flags?[.emailTransactional], true)
            XCTAssertEqual(flags?[.smsBulk], true)
            XCTAssertEqual(flags?[.maxChain], true)
            XCTAssertEqual(flags?[.webPushBulk], true)
            XCTAssertEqual(flags?[.smsTransactional], false, "a flag the answer has not is off")
            XCTAssertEqual(flags?.count, SubscriptionFlag.allCases.count)

            let sent = request(sdk, "/subscriptions/check")
            XCTAssertEqual(sent?.method, "GET")
            XCTAssertEqual(sent?.query["shop_id"], sdk.shopId)
            XCTAssertEqual(sent?.query["did"], "stub-did")
        }
    }

    func test_an_empty_answer_is_no_subscription() {
        onBothCores { sdk in
            answer("/subscriptions/check", json: "")
            let flags = success(outcome { completion in SubscriptionsSource.of(sdk).check(completion) })
            XCTAssertEqual(flags?.values.filter { $0 }.count, 0)
        }
    }

    func test_a_failed_check_is_an_error() {
        onBothCores { sdk in
            answer("/subscriptions/check", status: 400, json: #"{"status":"error","message":"no client"}"#)
            guard case .failure = outcome(of: { completion in SubscriptionsSource.of(sdk).check(completion) }) else {
                return XCTFail("a 400 is no subscriptions")
            }
        }
    }

    func test_a_client_the_server_does_not_know_is_subscribed_to_nothing() {
        // The old core, which an app on iOS runs: the instance's own request sees the answer's body.
        let sdk = readySDK(coreV2: false)
        answer("/subscriptions/check", status: 400, json: Self.unknownClient)

        let flags = success(outcome { completion in SubscriptionsSource.of(sdk).check(completion) })
        XCTAssertEqual(flags?.count, SubscriptionFlag.allCases.count)
        XCTAssertEqual(flags?.values.filter { $0 }.count, 0, "every flag is off")
    }

    func test_any_other_refusal_of_the_check_stays_an_error() {
        let sdk = readySDK(coreV2: false)
        let refusals: [(status: Int, body: String)] = [
            (400, #"{"status":"error","message":"Shop not found"}"#),
            (400, #"{"status":"error","message":"Client not found for the shop"}"#),
            (400, #"{"status":"error"}"#),
            (400, "Client not found"),
            (400, ""),
            (404, Self.unknownClient),
            (403, Self.unknownClient)
        ]
        for refusal in refusals {
            answer("/subscriptions/check", status: refusal.status, json: refusal.body)
            guard case .failure = outcome(of: { completion in SubscriptionsSource.of(sdk).check(completion) }) else {
                XCTFail("\(refusal.status) \(refusal.body) is an error")
                continue
            }
        }
    }

    func test_the_screen_of_a_client_the_server_does_not_know_is_all_off_without_an_error_and_saves() {
        let sdk = readySDK(coreV2: false)
        answer("/subscriptions/check", status: 400, json: Self.unknownClient)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let screen = PersonalizationSubscriptionsScreen()
        screen.frame = window.bounds
        screen.reportScreen = { _, _ in }
        screen.showToast = { _ in }
        var errors: [SdkError] = []
        screen.onError = { errors.append($0) }
        screen.attach(sdk)
        window.addSubview(screen)

        waitUntil("loaded") { screen.phase != .idle && screen.phase != .loading }
        XCTAssertEqual(screen.phase, .content, "the form, not the error state")
        XCTAssertTrue(screen.errorState.isHidden)
        XCTAssertTrue(errors.isEmpty)
        for toggle in SubscriptionToggle.allCases {
            XCTAssertEqual(screen.toggleRows[toggle]?.isOn, false, "\(toggle)")
        }

        StubURLProtocol.handler = StubURLProtocol.defaultHandler
        screen.toggleRows[.mailings]?.sendActions(for: .touchUpInside)
        XCTAssertTrue(screen.hasChanges)
        screen.saveButton.sendActions(for: .touchUpInside)
        waitUntil("saved") { !screen.isSaving }

        let body = request(sdk, "/subscriptions/manage")?.body ?? [:]
        XCTAssertEqual(body["email_bulk"] as? Bool, true)
        XCTAssertEqual(body["sms_bulk"] as? Bool, true)
        XCTAssertEqual(body["mobile_push_bulk"] as? Bool, true)
        XCTAssertFalse(screen.hasChanges, "saved as usual")
        XCTAssertTrue(errors.isEmpty)
    }

    // MARK: - An instance that is not ready

    /// The screen on a window with `sdk`; its errors go into `errors`.
    private func shownScreen(of sdk: PersonalizationSDK, errors: @escaping (SdkError) -> Void) -> (PersonalizationSubscriptionsScreen, UIWindow) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let screen = PersonalizationSubscriptionsScreen()
        screen.frame = window.bounds
        screen.reportScreen = { _, _ in }
        screen.showToast = { _ in }
        screen.onError = errors
        screen.attach(sdk)
        window.addSubview(screen)
        return (screen, window)
    }

    func test_the_screen_of_a_released_instance_fails_its_load_without_a_crash_and_tries_again() {
        onBothCores { sdk in
            sdk.release()
            var errors: [SdkError] = []
            let (screen, window) = shownScreen(of: sdk) { errors.append($0) }
            defer { screen.removeFromSuperview(); _ = window }

            waitUntil("failed") { screen.phase == .error }
            XCTAssertEqual(errors.count, 1)
            XCTAssertFalse(screen.errorState.isHidden, "the error state with Retry")

            screen.errorState.onAction?()
            waitUntil("failed again") { screen.phase == .error && errors.count == 2 }
            screen.removeFromSuperview()
            window.addSubview(screen)
            waitUntil("a new show tries again") { screen.phase == .error && errors.count == 3 }
            XCTAssertTrue(StubURLProtocol.requests(to: "/subscriptions/check", shop: sdk.shopId).isEmpty, "nothing sent")
        }
    }

    func test_the_screen_of_an_instance_whose_init_is_on_its_way_waits_for_it_and_loads() {
        for coreV2 in [false, true] {
            XCTContext.runActivity(named: coreV2 ? "the new core" : "the old core") { _ in
                let shop = StubSDK.shopId()
                let initGoes = DispatchSemaphore(value: 0)
                var initHeld = true
                StubURLProtocol.handler = { request in
                    if request.path == "/init" { _ = initGoes.wait(timeout: .now() + 10) }
                    return request.path == "/subscriptions/check"
                        ? StubReply(json: #"{"email_transactional": true}"#)
                        : StubURLProtocol.defaultHandler(request)
                }
                let sdk = StubSDK.make(shopId: shop, coreV2: coreV2)
                defer {
                    if initHeld { initGoes.signal() }
                    sdk.release()
                    StubSDK.removeSavedInit(shopId: shop)
                }
                var errors: [SdkError] = []
                let (screen, window) = shownScreen(of: sdk) { errors.append($0) }
                defer { screen.removeFromSuperview(); _ = window }

                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                XCTAssertEqual(screen.phase, .loading, "the loader while the instance has no device")
                XCTAssertTrue(StubURLProtocol.requests(to: "/subscriptions/check", shop: shop).isEmpty, "the check waits for /init")

                initHeld = false
                initGoes.signal()
                waitUntil("loaded") { screen.phase == .content }
                XCTAssertTrue(errors.isEmpty)
                XCTAssertEqual(screen.toggleRows[.email]?.isOn, true)
                XCTAssertEqual(StubURLProtocol.requests(to: "/subscriptions/check", shop: shop).last?.query["did"], "stub-did")
            }
        }
    }

    /// Runs the main loop until `condition` holds, for at most five seconds.
    private func waitUntil(_ what: String, file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertTrue(condition(), "not \(what) in time", file: file, line: line)
    }

    func test_manage_sends_the_flags_given_and_no_other() {
        onBothCores { sdk in
            StubURLProtocol.handler = StubURLProtocol.defaultHandler
            let changes: [SubscriptionFlag: Bool] = [.emailBulk: false, .telegramBulk: true, .walletChain: false, .mobilePushTransactional: true]
            _ = success(outcome { completion in SubscriptionsSource.of(sdk).manage(changes, completion) })

            let sent = request(sdk, "/subscriptions/manage")
            XCTAssertEqual(sent?.method, "POST")
            let body = sent?.body ?? [:]
            XCTAssertEqual(body["shop_id"] as? String, sdk.shopId)
            XCTAssertEqual(body["did"] as? String, "stub-did")
            for (flag, value) in changes {
                XCTAssertEqual(body[flag.rawValue] as? Bool, value, flag.rawValue)
            }
            for flag in SubscriptionFlag.allCases where changes[flag] == nil {
                XCTAssertNil(body[flag.rawValue], flag.rawValue)
            }
            XCTAssertNil(body["email"], "the device is the subscriber: no contact")
            XCTAssertNil(body["phone"])
        }
    }

    func test_a_failed_manage_is_an_error() {
        onBothCores { sdk in
            answer("/subscriptions/manage", status: 500, json: "{}")
            guard case .failure = outcome(of: { completion in SubscriptionsSource.of(sdk).manage([.smsBulk: true], completion) }) else {
                return XCTFail("a 500 is no save")
            }
        }
    }
}
