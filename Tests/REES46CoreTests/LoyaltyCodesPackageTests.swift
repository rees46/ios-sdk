//
//  LoyaltyCodesPackageTests.swift
//  REES46CoreTests
//
//  `loyalty.sendCode` and `loyalty.checkCode` without a server: the requests they build, the arguments
//  they refuse, and what they make of the answers the live API gives — a wrong code is `false`, every
//  other refusal its HTTP code —, and the server's `message` the root methods and the kit's source read.
//

import XCTest
@_spi(Bridge) @testable import REES46

final class LoyaltyCodesPackageTests: XCTestCase {

    private func send(_ secret: String = "s", phone: String = "+7 (999) 123-45-67", event: String = "login") throws -> ApiRequest<Void> {
        try LoyaltyAPIImpl.sendCodeRequest(shopSecret: secret, phone: phone, event: event)
    }

    private func check(
        _ secret: String = "s", phone: String = "+7 (999) 123-45-67", event: String = "login", code: String = "1234"
    ) throws -> ApiRequest<Bool> {
        try LoyaltyAPIImpl.checkCodeRequest(shopSecret: secret, phone: phone, event: event, code: code)
    }

    private func refuses<Value>(_ make: () throws -> ApiRequest<Value>, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try make(), what, file: file, line: line) { error in
            guard case .invalidArgument? = error as? Rees46.SdkError else {
                return XCTFail("\(what): \(error)", file: file, line: line)
            }
        }
    }

    /// What the namespaces' one request path makes of an answer of `status` with `body`.
    private func outcome<Value>(_ request: ApiRequest<Value>, _ status: Int, _ body: String, call: String) -> Result<Value, Rees46.SdkError> {
        let data = Data(body.utf8)
        let answer = NetworkClient.Response(
            status: status, body: data, retryAfter: nil, result: NetworkClient.classify(status: status, body: data, path: request.path)
        )
        let logger = SdkLogger(shopId: "package-\(UUID().uuidString)", level: .none)
        return NamespaceRequests.value(of: answer, for: request, call: call, logger: logger)
    }

    private static let wrongCode = #"{"status":"error","message":"Value of `code` is not correct"}"#
    private static let noIdentifier = #"{"status":"error","message":"Parameter `identifier` is missing or empty"}"#
    private static let noCampaign = #"{"status":"error","message":"Transactional campaign for SMS notifications is not configured"}"#

    // MARK: - The requests

    func test_sendCode_posts_the_secret_the_phone_as_it_is_and_the_event() throws {
        let request = try send(event: "registration")
        XCTAssertEqual(request.method, .post)
        XCTAssertEqual(request.path, "loyalty/otp/send")
        XCTAssertEqual(request.body as NSDictionary, ["shop_secret": "s", "identifier": "+7 (999) 123-45-67", "event": "registration"] as NSDictionary)
        XCTAssertTrue(request.query.isEmpty)
        XCTAssertTrue(request.secret)
        XCTAssertTrue(request.coreRequest.secret, "it goes with shop_id alone")
        XCTAssertEqual(LoyaltyAPIImpl.sendCodeCall, "loyalty.sendCode")
    }

    func test_checkCode_asks_with_the_same_fields_and_the_code_in_the_query() throws {
        let request = try check(code: "0042")
        XCTAssertEqual(request.method, .get)
        XCTAssertEqual(request.path, "loyalty/otp/check")
        XCTAssertEqual(request.query, ["shop_secret": "s", "identifier": "+7 (999) 123-45-67", "event": "login", "code": "0042"])
        XCTAssertTrue(request.body.isEmpty)
        XCTAssertTrue(request.coreRequest.secret)
        XCTAssertEqual(LoyaltyAPIImpl.checkCodeCall, "loyalty.checkCode")
    }

    func test_both_refuse_an_empty_argument_and_an_event_of_other_characters() {
        refuses({ try send(" ") }, "an empty secret")
        refuses({ try send(phone: "") }, "an empty phone")
        refuses({ try send(event: " ") }, "an empty event")
        for event in ["Login", "log-in", "log in", "вход", "login\n"] {
            refuses({ try send(event: event) }, event)
            refuses({ try check(event: event) }, event)
        }
        refuses({ try check("") }, "an empty secret")
        refuses({ try check(phone: " ") }, "an empty phone")
        refuses({ try check(code: "") }, "an empty code")
        refuses({ try check(code: " ") }, "a blank code")
        for event in ["login", "registration", "sign_up_2"] {
            XCTAssertNoThrow(try send(event: event), event)
        }
    }

    // MARK: - The answers

    func test_a_send_succeeds_on_2xx_and_every_refusal_is_its_http_code() throws {
        let call = LoyaltyAPIImpl.sendCodeCall
        XCTAssertNoThrow(try outcome(try send(), 200, #"{"status":"success"}"#, call: call).get())
        XCTAssertNoThrow(try outcome(try send(), 200, "", call: call).get(), "a 2xx without a body")
        XCTAssertEqual(outcome(try send(), 400, Self.noCampaign, call: call).failureValue, .http(code: 400, serverCode: nil))
        XCTAssertEqual(outcome(try send(), 400, Self.noIdentifier, call: call).failureValue, .http(code: 400, serverCode: nil))
        XCTAssertEqual(outcome(try send(), 400, Self.wrongCode, call: call).failureValue, .http(code: 400, serverCode: nil), "a send has no wrong code")
        XCTAssertEqual(outcome(try send(), 403, "", call: call).failureValue, .http(code: 403, serverCode: nil))
        XCTAssertEqual(outcome(try send(), 200, #"{"status":"error","message":"no"}"#, call: call).failureValue, .decoding)
    }

    func test_a_check_is_true_on_2xx_false_for_a_wrong_code_and_any_other_refusal_its_http_code() throws {
        let call = LoyaltyAPIImpl.checkCodeCall
        XCTAssertEqual(try outcome(try check(), 200, #"{"status":"success"}"#, call: call).get(), true)
        XCTAssertEqual(try outcome(try check(), 400, Self.wrongCode, call: call).get(), false)
        XCTAssertEqual(outcome(try check(), 400, Self.noIdentifier, call: call).failureValue, .http(code: 400, serverCode: nil))
        XCTAssertEqual(outcome(try check(), 400, "", call: call).failureValue, .http(code: 400, serverCode: nil))
        XCTAssertEqual(outcome(try check(), 403, "", call: call).failureValue, .http(code: 403, serverCode: nil))
        XCTAssertEqual(
            outcome(try check(), 403, Self.wrongCode, call: call).failureValue, .http(code: 403, serverCode: nil),
            "only a 400 says the code is wrong"
        )
        XCTAssertEqual(outcome(try check(), 500, Self.wrongCode, call: call).failureValue, .http(code: 500, serverCode: nil))
    }

    func test_a_wrong_code_is_a_400_whose_message_says_the_code_is_not_correct() {
        let http400 = Rees46.SdkError.http(code: 400, serverCode: nil)
        XCTAssertTrue(LoyaltyAPIImpl.isWrongCode(http400, body: Data(Self.wrongCode.utf8)))
        XCTAssertTrue(LoyaltyAPIImpl.isWrongCode(http400, body: Data(#"{"message":"The code is not correct"}"#.utf8)))
        XCTAssertFalse(LoyaltyAPIImpl.isWrongCode(http400, body: Data(Self.noIdentifier.utf8)))
        XCTAssertFalse(LoyaltyAPIImpl.isWrongCode(http400, body: Data(#"{"message":"Value is not correct"}"#.utf8)), "not of the code")
        XCTAssertFalse(LoyaltyAPIImpl.isWrongCode(http400, body: Data(#"{"payload":{"message":"Value of `code` is not correct"}}"#.utf8)), "the top-level message")
        XCTAssertFalse(LoyaltyAPIImpl.isWrongCode(http400, body: Data()))
        XCTAssertFalse(LoyaltyAPIImpl.isWrongCode(.http(code: 422, serverCode: nil), body: Data(Self.wrongCode.utf8)))
        XCTAssertFalse(LoyaltyAPIImpl.isWrongCode(.timeout, body: Data(Self.wrongCode.utf8)))
    }

    func test_any_other_namespace_request_keeps_its_error() throws {
        let request = try LoyaltyAPIImpl.statusRequest(phone: "+7")
        XCTAssertNil(request.valueOfFailure)
        XCTAssertEqual(outcome(request, 400, Self.wrongCode, call: "loyalty.getStatus").failureValue, .http(code: 400, serverCode: nil))
    }
}

private extension Result {

    var failureValue: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
