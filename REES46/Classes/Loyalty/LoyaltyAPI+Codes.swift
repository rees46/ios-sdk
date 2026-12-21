//
//  LoyaltyAPI+Codes.swift
//  REES46
//
//  `loyalty.sendCode` and `loyalty.checkCode`: the loyalty program's one-time codes by SMS, server
//  methods with the shop's secret (decision 0006), beside the contract's `loyalty`.
//

import Foundation

@_spi(Bridge)
extension LoyaltyAPI {

    /**
     Sends the customer an SMS with a one-time code of the loyalty program (`POST loyalty/otp/send`), to
     confirm a login or a registration by phone; `checkCode` checks the code.

     A server method: it takes the shop's secret key, and a secret in an app's binary gives anyone who
     has the app the server's access to the shop. An app with a backend of its own sends the codes from
     there. The SDK sends the secret the caller passes, and never stores or logs it. The request carries
     `shop_id`, the secret, `identifier` — the `phone` as it is: the server keeps its digits — and
     `event`, and none of the device's fields. On the new core only, as the other methods of `loyalty`.

     `event` names what the code confirms — `login`, `registration` — and goes the same to `checkCode`.

     `completion` is called once, on the main thread: a success without a value, or the error —
     `invalidArgument` for an empty `shopSecret`, `phone` or `event` or an `event` not of `a-z`, `0-9`
     and `_`, before anything is sent; `http(403)` for a wrong secret; `http(400)` for what the server
     refuses, a phone without digits or a shop without SMS sending set up; `notInitialized` on the old
     core, `shopBlocked`, `network`, `timeout`, `cancelled`.
     */
    public func sendCode(shopSecret: String, phone: String, event: String, completion: @escaping (Result<Void, Rees46.SdkError>) -> Void) {
        guard let requests = (self as? LoyaltyAPIImpl)?.requests else {
            return SecretMethods.notImplemented(LoyaltyAPIImpl.sendCodeCall, owner: "LoyaltyAPI", completion)
        }
        requests.call(LoyaltyAPIImpl.sendCodeCall, completion: completion) {
            try LoyaltyAPIImpl.sendCodeRequest(shopSecret: shopSecret, phone: phone, event: event)
        }
    }

    /// `sendCode(shopSecret:phone:event:completion:)` for `async` code: throws the `Rees46.SdkError`;
    /// cancelling the task ends the call as `cancelled`.
    public func sendCode(shopSecret: String, phone: String, event: String) async throws {
        guard let requests = (self as? LoyaltyAPIImpl)?.requests else {
            SecretMethods.notImplemented(LoyaltyAPIImpl.sendCodeCall, owner: "LoyaltyAPI")
            throw Rees46.SdkError.notInitialized
        }
        try await requests.value(LoyaltyAPIImpl.sendCodeCall) {
            try LoyaltyAPIImpl.sendCodeRequest(shopSecret: shopSecret, phone: phone, event: event)
        }
    }

    /**
     Checks the one-time `code` the customer got by `sendCode` (`GET loyalty/otp/check`), with the same
     `phone` and `event`: `true` — the code is right; `false` — it is not (`HTTP 400` whose `message` says
     the `code` is not correct).

     A server method with the shop's secret, as `sendCode`: the same warning, the same request fields
     and `code`. `completion` is called once, on the main thread, with the answer or the error:
     `invalidArgument` for an empty `shopSecret`, `phone`, `event` or `code` or an `event` not of `a-z`,
     `0-9` and `_`, before anything is sent; `http(403)` for a wrong secret; `http(400)` for any other
     refusal; `notInitialized` on the old core, `shopBlocked`, `network`, `timeout`, `cancelled`.
     */
    public func checkCode(
        shopSecret: String,
        phone: String,
        event: String,
        code: String,
        completion: @escaping (Result<Bool, Rees46.SdkError>) -> Void
    ) {
        guard let requests = (self as? LoyaltyAPIImpl)?.requests else {
            return SecretMethods.notImplemented(LoyaltyAPIImpl.checkCodeCall, owner: "LoyaltyAPI", completion)
        }
        requests.call(LoyaltyAPIImpl.checkCodeCall, completion: completion) {
            try LoyaltyAPIImpl.checkCodeRequest(shopSecret: shopSecret, phone: phone, event: event, code: code)
        }
    }

    /// `checkCode(shopSecret:phone:event:code:completion:)` for `async` code: throws the
    /// `Rees46.SdkError`; cancelling the task ends the call as `cancelled`.
    public func checkCode(shopSecret: String, phone: String, event: String, code: String) async throws -> Bool {
        guard let requests = (self as? LoyaltyAPIImpl)?.requests else {
            SecretMethods.notImplemented(LoyaltyAPIImpl.checkCodeCall, owner: "LoyaltyAPI")
            throw Rees46.SdkError.notInitialized
        }
        return try await requests.value(LoyaltyAPIImpl.checkCodeCall) {
            try LoyaltyAPIImpl.checkCodeRequest(shopSecret: shopSecret, phone: phone, event: event, code: code)
        }
    }
}

extension LoyaltyAPIImpl {

    static let sendCodeCall = "loyalty.sendCode"
    static let checkCodeCall = "loyalty.checkCode"

    /// `POST loyalty/otp/send` with the secret, the phone as `identifier` and the event in the body. Any
    /// `2xx` but one that says `{"status": "error"}` is a success.
    static func sendCodeRequest(shopSecret: String, phone: String, event: String) throws -> ApiRequest<Void> {
        let fields = try codeFields(shopSecret: shopSecret, phone: phone, event: event)
        var request = ApiRequest<Void>(method: .post, path: "loyalty/otp/send", body: fields) { _ in () }
        request.secret = true
        return request
    }

    /// `GET loyalty/otp/check` with the secret, the phone as `identifier`, the event and the code in the
    /// query: a `2xx` is `true`, the server's refusal of the code `false`.
    static func checkCodeRequest(shopSecret: String, phone: String, event: String, code: String) throws -> ApiRequest<Bool> {
        var fields = try codeFields(shopSecret: shopSecret, phone: phone, event: event)
        guard !ApiArguments.isBlank(code) else {
            throw Rees46.SdkError.invalidArgument("code is empty")
        }
        fields["code"] = code
        var request = ApiRequest<Bool>(method: .get, path: "loyalty/otp/check", query: fields) { _ in true }
        request.secret = true
        request.valueOfFailure = { error, body in isWrongCode(error, body: body) ? false : nil }
        return request
    }

    /// Whether a refusal of `loyalty/otp/check` is a wrong code: `HTTP 400` whose `message` says the
    /// `code` is not correct — `Value of \`code\` is not correct`. Any other is an error.
    static func isWrongCode(_ error: Rees46.SdkError, body: Data) -> Bool {
        guard case .http(let status, _) = error, status == 400,
              let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let message = json["message"] as? String else {
            return false
        }
        return message.contains("code") && message.contains("not correct")
    }

    /// The fields both calls share: the secret, `identifier` — the phone as it is — and `event`.
    private static func codeFields(shopSecret: String, phone: String, event: String) throws -> [String: String] {
        var query = try SecretQuery(shopSecret: shopSecret)
        guard !ApiArguments.isBlank(phone) else {
            throw Rees46.SdkError.invalidArgument("phone is empty")
        }
        guard !ApiArguments.isBlank(event) else {
            throw Rees46.SdkError.invalidArgument("event is empty")
        }
        guard isEvent(event) else {
            throw Rees46.SdkError.invalidArgument("event must be of a-z, 0-9 and _")
        }
        try query.set("identifier", phone, "phone")
        try query.set("event", event, "event")
        return query.fields
    }

    /// An event of a code: `login`, `registration` — lower-case Latin letters, digits and `_`.
    static func isEvent(_ text: String) -> Bool {
        text.range(of: #"\A[a-z0-9_]+\z"#, options: .regularExpression) != nil
    }
}

/// The loyalty codes of an instance on either core, with the `message` of an error's body: the root
/// `sendLoyaltyCode` and `checkLoyaltyCode` of the apps and the kit's `PersonalizationLoyaltyAuthSource`
/// go through it. The new core sends the namespace's request (`NamespaceRequests`); the old one the same
/// request through the instance's queue and core, as the other old methods, with `shop_id` and the
/// method's fields only. The log has the call and the kind of a failure, never the secret, the phone or
/// the code.
enum LoyaltyCodes {

    /// What a call ended with, and the `message` of the error body the server sent with a failure.
    struct Outcome<Value> {
        let result: Result<Value, Rees46.SdkError>
        let serverMessage: String?
    }

    static func send(_ sdk: PersonalizationSDK, shopSecret: String, phone: String, event: String) async -> Outcome<Void> {
        await run(sdk, call: LoyaltyAPIImpl.sendCodeCall) {
            try LoyaltyAPIImpl.sendCodeRequest(shopSecret: shopSecret, phone: phone, event: event)
        }
    }

    static func check(_ sdk: PersonalizationSDK, shopSecret: String, phone: String, event: String, code: String) async -> Outcome<Bool> {
        await run(sdk, call: LoyaltyAPIImpl.checkCodeCall) {
            try LoyaltyAPIImpl.checkCodeRequest(shopSecret: shopSecret, phone: phone, event: event, code: code)
        }
    }

    static func run<Value>(_ sdk: PersonalizationSDK, call: String, _ make: () throws -> ApiRequest<Value>) async -> Outcome<Value> {
        guard let instance = sdk as? SimplePersonalizationSDK else {
            SecretMethods.notImplemented(call, owner: "PersonalizationSDK")
            return Outcome(result: .failure(.notInitialized), serverMessage: nil)
        }
        if instance.usesCoreV2 {
            let answer = await NamespaceRequests(instance).answer(call, make)
            return outcome(answer.result, body: answer.body)
        }
        let request: ApiRequest<Value>
        do {
            request = try make()
        } catch {
            return Outcome(result: .failure(NamespaceRequests.refusal(error, call: call, logger: instance.logger)), serverMessage: nil)
        }
        var coreRequest = request.coreRequest
        // The old core adds no field to a server method's request: the shop is the caller's to put in.
        switch coreRequest.method {
        case .get: coreRequest.query["shop_id"] = instance.shopId
        case .post: coreRequest.body["shop_id"] = instance.shopId
        }
        let core = instance.core
        let response = await withCheckedContinuation { (continuation: CheckedContinuation<CoreResponse, Never>) in
            instance.sessionQueue.addOperation {
                core.send(coreRequest) { continuation.resume(returning: $0) }
            }
        }
        let answer: Result<Any, Rees46.SdkError>
        if let error = response.error {
            answer = .failure(error)
        } else if case .success(let json) = response.result {
            answer = .success(json)
        } else {
            answer = .failure(.decoding)
        }
        let read = NetworkClient.Response(status: response.status, body: response.body, retryAfter: nil, result: answer)
        return outcome(NamespaceRequests.value(of: read, for: request, call: call, logger: instance.logger), body: response.body)
    }

    private static func outcome<Value>(_ result: Result<Value, Rees46.SdkError>, body: Data) -> Outcome<Value> {
        guard case .failure = result else { return Outcome(result: result, serverMessage: nil) }
        let message = SdkError.serverMessage(in: body)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Outcome(result: result, serverMessage: message?.isEmpty == false ? message : nil)
    }
}

extension PersonalizationSDK {

    /**
     Sends the customer an SMS with a one-time code of the loyalty program (`POST loyalty/otp/send`), to
     confirm a login or a registration by `phone`; `checkLoyaltyCode` checks the code. `event` names what
     the code confirms — `login`, `registration` — and goes the same to `checkLoyaltyCode`.

     A server method: it takes the shop's secret key, and a secret in an app's binary gives anyone who
     has the app the server's access to the shop. An app with a backend of its own sends the codes from
     there. The SDK sends the secret the caller passes, and never stores or logs it. The request carries
     `shop_id`, the secret, `identifier` — the `phone` as it is: the server keeps its digits — and
     `event`, and none of the device's fields. On either core.

     `completion` is called once, on the main thread: a success, or the error — `.custom` with the text
     of an argument the SDK refuses (an empty `shopSecret`, `phone` or `event`, an `event` not of `a-z`,
     `0-9` and `_`), before anything is sent; `.custom` with the server's `message` when its refusal has
     one — a phone without digits, a shop without SMS sending set up —; otherwise the error the other
     methods give. While the completion runs, `Rees46.BridgeErrors.currentError()` has the whole error:
     `http(403)` for a wrong secret among them.
     */
    public func sendLoyaltyCode(shopSecret: String, phone: String, event: String, completion: @escaping (Result<Void, SdkError>) -> Void) {
        _Concurrency.Task {
            let outcome = await LoyaltyCodes.send(self, shopSecret: shopSecret, phone: phone, event: event)
            LoyaltyCodes.complete(outcome, completion)
        }
    }

    /**
     Checks the one-time `code` the customer got by `sendLoyaltyCode` (`GET loyalty/otp/check`), with the
     same `phone` and `event`: `true` — the code is right; `false` — it is not.

     A server method with the shop's secret, as `sendLoyaltyCode`: the same warning, the same request
     fields and `code`. `completion` is called once, on the main thread, with the answer or the error, as
     `sendLoyaltyCode` gives them; an empty `code` is refused too.
     */
    public func checkLoyaltyCode(
        shopSecret: String,
        phone: String,
        event: String,
        code: String,
        completion: @escaping (Result<Bool, SdkError>) -> Void
    ) {
        _Concurrency.Task {
            let outcome = await LoyaltyCodes.check(self, shopSecret: shopSecret, phone: phone, event: event, code: code)
            LoyaltyCodes.complete(outcome, completion)
        }
    }
}

extension LoyaltyCodes {

    /// The old methods' completion, on the main thread, with the old error — the server's `message` as
    /// `.custom` — and the whole one behind it (`Rees46.BridgeErrors`).
    static func complete<Value>(_ outcome: Outcome<Value>, _ completion: @escaping (Result<Value, SdkError>) -> Void) {
        let result = outcome.result.mapError { SdkError.legacy($0, serverMessage: outcome.serverMessage) }
        var full: Rees46.SdkError?
        if case .failure(let error) = outcome.result {
            full = error
        }
        DispatchQueue.main.async {
            CurrentError.with(full) { completion(result) }
        }
    }
}
