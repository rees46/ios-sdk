//
//  CoreBridgeTests.swift
//  REES46Tests
//
//  The API of the bridges (`@_spi(Bridge)`), as Flutter and React Native will call it: push events and
//  tokens beside the app's callbacks, the whole error behind an old one, an event through the queue
//  with the contract's result, the session's changes, the answers of `/init` the instance applied and
//  the instance's own push callbacks.
//

import XCTest
@_spi(Bridge) @testable import REES46

final class CoreBridgeTests: XCTestCase {

    private var shops: [String] = []
    private var clock = FakeClock()
    private var scheduler: ManualScheduler!
    private var lifecycle = ManualAppLifecycle()
    private var network = FakeConnectivity(online: true)
    private var deviceToken: Rees46.PushToken?

    override func setUp() {
        super.setUp()
        StubURLProtocol.install()
        Rees46.reset()
        SdkRegistry.shared.reset()
        clock = FakeClock()
        scheduler = ManualScheduler(clock: clock)
        lifecycle = ManualAppLifecycle()
        network = FakeConnectivity(online: true)
        deviceToken = DeviceStore.shared.deviceToken
        // The device of the test: no token of another one.
        DeviceStore.shared.deviceToken = nil
        let inits = Locked(0)
        StubURLProtocol.handler = { request in
            guard request.path == "/init" else { return StubReply(json: #"{"status":"success"}"#) }
            var call = 0
            inits.mutate { $0 += 1; call = $0 }
            return StubReply(json: #"{"did":"d","seance":"s-\#(call)"}"#)
        }
    }

    override func tearDown() {
        Rees46.reset()
        SdkRegistry.shared.reset()
        StubURLProtocol.uninstall()
        CoreFlag.reset()
        DeviceStore.shared.deviceToken = deviceToken
        shops.forEach { StubSDK.removeSavedInit(shopId: $0) }
        shops.removeAll()
        super.tearDown()
    }

    private var environment: CoreEnvironment {
        CoreEnvironment(clock: clock, scheduler: scheduler, lifecycle: lifecycle, random: { 0.5 })
    }

    /// An instance with a known device inside its window, registered, its launch's `/init` heard.
    private func make(coreV2: Bool = true) -> SimplePersonalizationSDK {
        let shop = StubSDK.shopId()
        shops.append(shop)
        let known = InMemoryUserIdentityRepository()
        known.deviceId = "d"
        known.seance = "s-0"
        known.seanceLastActTime = clock.now()
        let sdk = StubSDK.make(shopId: shop, identity: known, connectivity: network, coreV2: coreV2, environment: environment)
        SdkRegistry.shared.register(shopId: shop, sdk: sdk)
        if coreV2 {
            XCTAssertTrue(eventually { sdk.settledInitCount >= 2 })
            sdk.eventQueue?.settle()
        } else {
            XCTAssertTrue(eventually { StubURLProtocol.answered(to: "/init", shop: shop) >= 1 && sdk.state == .ready })
        }
        return sdk
    }

    private func push(_ shop: String, code: String = "m-1") -> [AnyHashable: Any] {
        ["shop_id": shop, "type": "bulk", "id": code, "title": "T", "body": "B", "event": #"{"type":"web","uri":"https://x"}"#]
    }

    // MARK: - Pushes and tokens

    func test_on_push_event_hears_every_event_with_the_whole_payload_beside_the_apps_callbacks() {
        let sdk = make()
        let heard = Locked<[(Rees46.PushEvent, Rees46.PushPayload, Bool)]>([])
        let app = Locked(0)
        Rees46.setPushCallbacks(Rees46.PushCallbacks(onOpened: { _ in app.mutate { $0 += 1 } }))
        let subscription = Rees46.onPushEvent { event, payload in heard.mutate { $0.append((event, payload, Thread.isMainThread)) } }
        Rees46.handlePush(push(sdk.shopId), event: .opened)
        Rees46.handlePush(push(sdk.shopId), event: .opened)
        Rees46.handlePush(push(sdk.shopId), event: .closed)
        XCTAssertTrue(eventually { heard.current.count == 2 && app.current == 1 })
        XCTAssertEqual(heard.current.map { $0.0 }, [.opened, .closed], "once per event of a message")
        for (_, payload, main) in heard.current {
            XCTAssertTrue(main)
            XCTAssertEqual(payload.shopId, sdk.shopId)
            XCTAssertEqual(payload.title, "T")
            XCTAssertEqual(payload.body, "B")
            XCTAssertEqual(payload.target?.uri, "https://x")
            XCTAssertEqual(payload.data["id"], "m-1")
        }
        subscription.cancel()
        Rees46.handlePush(push(sdk.shopId, code: "m-2"), event: .clicked)
        XCTAssertTrue(eventually { StubURLProtocol.requests(to: "/track/clicked", shop: sdk.shopId).count == 1 })
        XCTAssertEqual(heard.current.count, 2, "cancelled")
    }

    func test_on_push_token_hears_the_token_the_sdk_has_at_once_then_each_new_one_once() {
        let sdk = make()
        DeviceStore.shared.deviceToken = Rees46.PushToken(token: "known", provider: .apns)
        let heard = Locked<[Rees46.PushToken]>([])
        let subscription = Rees46.onPushToken { token in heard.mutate { $0.append(token) } }
        XCTAssertTrue(eventually { heard.current == [Rees46.PushToken(token: "known", provider: .apns)] })

        let service = NotificationService(sdk: sdk, notificationLogger: NotificationLogger())
        service.didReceiveRegistrationFCMToken(fcmToken: "fcm-1")
        service.didReceiveRegistrationFCMToken(fcmToken: "fcm-1")
        XCTAssertTrue(eventually { heard.current.count == 2 })
        XCTAssertEqual(heard.current.last, Rees46.PushToken(token: "fcm-1", provider: .fcm))
        subscription.cancel()
    }

    func test_on_push_token_does_not_hear_again_a_token_it_heard_on_subscribing_and_misses_none_told_before() {
        let sdk = make()
        DeviceStore.shared.deviceToken = Rees46.PushToken(token: "stored-apns", provider: .apns)
        // Told in this process and not stored yet: the device's FCM token all the same.
        PushCenter.notify(Rees46.PushToken(token: "told-fcm", provider: .fcm), instance: nil)
        let app = Locked<[String]>([])
        Rees46.setPushCallbacks(Rees46.PushCallbacks(onToken: { token in app.mutate { $0.append(token.token) } }))
        let heard = Locked<[String]>([])
        let subscription = Rees46.onPushToken { token in heard.mutate { $0.append(token.token) } }
        defer { subscription.cancel() }
        XCTAssertTrue(eventually { heard.current == ["stored-apns", "told-fcm"] })

        // APNs hands over the stored token again, as on every launch: the app hears it, the bridge did.
        let service = NotificationService(sdk: sdk, notificationLogger: NotificationLogger())
        service.didRegisterForRemoteNotificationsWithDeviceToken(deviceToken: Data([0x01]))
        PushCenter.notify(Rees46.PushToken(token: "stored-apns", provider: .apns), instance: nil)
        XCTAssertTrue(eventually { app.current == ["01", "stored-apns"] })
        drainMainQueue()
        XCTAssertEqual(heard.current, ["stored-apns", "told-fcm", "01"], "each token once")
    }

    func test_the_instances_own_push_callbacks_through_the_bridge() {
        let sdk = make()
        let bridge: PersonalizationSDK = sdk
        let heard = Locked<[String]>([])
        Rees46.setPushCallbacks(Rees46.PushCallbacks(onDelivered: { _ in heard.mutate { $0.append("facade") } }))
        bridge.setPushCallbacks(Rees46.PushCallbacks(onDelivered: { _ in heard.mutate { $0.append("instance") } }))
        Rees46.handlePush(push(sdk.shopId), event: .delivered)
        XCTAssertTrue(eventually { heard.current == ["instance"] })
    }

    // MARK: - The whole error

    func test_bridge_errors_give_the_whole_error_behind_an_old_one_on_both_cores() {
        for coreV2 in [true, false] {
            let sdk = make(coreV2: coreV2)
            func product() -> Result<ProductInfo, Rees46.SdkError>? {
                let done = expectation(description: "products/get")
                let result = Locked<Result<ProductInfo, Rees46.SdkError>?>(nil)
                sdk.getProductInfo(id: "37", completion: Rees46.BridgeErrors.completion { result.current = $0; done.fulfill() })
                wait(for: [done], timeout: 5)
                return result.current
            }
            StubURLProtocol.handler = { $0.path == "/products/get" ? StubReply(404) : StubReply(json: #"{"did":"d","seance":"s-1"}"#) }
            guard case .failure(.http(code: 404, serverCode: nil))? = product() else { return XCTFail("404, coreV2 = \(coreV2)") }
            StubURLProtocol.handler = { $0.path == "/products/get" ? StubReply(503) : StubReply(json: #"{"did":"d","seance":"s-1"}"#) }
            guard case .failure(.http(code: 503, serverCode: nil))? = product() else { return XCTFail("503, coreV2 = \(coreV2)") }
            if coreV2 {
                // The old core's sessions wait for the network; the new core fails at once without it.
                network.isOnline = false
                guard case .failure(.network)? = product() else { return XCTFail("offline") }
                network.isOnline = true
            }
            sdk.release()
        }
        XCTAssertNil(Rees46.BridgeErrors.currentError(), "only while the SDK calls a completion")
    }

    func test_an_argument_the_sdk_refuses_reaches_the_bridge_as_invalid_argument() {
        let sdk = make()
        let done = expectation(description: "refused")
        let result = Locked<Result<Void, Rees46.SdkError>?>(nil)
        sdk.tracking.categoryView(categoryId: "", completion: Rees46.BridgeErrors.completion { result.current = $0; done.fulfill() })
        wait(for: [done], timeout: 5)
        guard case .failure(.invalidArgument)? = result.current else { return XCTFail("\(String(describing: result.current))") }

        let token = expectation(description: "token")
        let tokenResult = Locked<Result<Void, Rees46.SdkError>?>(nil)
        sdk.setPushTokenNotification(token: "", isFirebaseNotification: false, completion: Rees46.BridgeErrors.completion { tokenResult.current = $0; token.fulfill() })
        wait(for: [token], timeout: 5)
        guard case .failure(.invalidArgument)? = tokenResult.current else { return XCTFail("\(String(describing: tokenResult.current))") }

        // The bridges' own setPushToken refuses an empty token and a provider of another platform on
        // both cores, before anything goes.
        for instance in [sdk, make(coreV2: false)] {
            for refused in [Rees46.PushToken(token: "", provider: .apns), Rees46.PushToken(token: "t", provider: .hms)] {
                let done = expectation(description: "bridge token")
                let result = Locked<Result<Void, Rees46.SdkError>?>(nil)
                (instance as PersonalizationSDK).setPushToken(refused) { result.current = $0; done.fulfill() }
                wait(for: [done], timeout: 5)
                guard case .failure(.invalidArgument)? = result.current else { return XCTFail("\(refused): \(String(describing: result.current))") }
            }
            XCTAssertTrue(StubURLProtocol.requests(to: "/mobile_push_tokens", shop: instance.shopId).isEmpty)
        }
    }

    func test_a_refused_shops_initialize_reaches_the_bridge_as_shop_blocked() {
        let shop = StubSDK.shopId()
        shops.append(shop)
        StubURLProtocol.handler = { $0.path == "/init" ? StubReply(403) : StubReply() }
        let first = expectation(description: "initialize")
        let later = expectation(description: "a later initialize")
        let heard = Locked<[Rees46.SdkError?]>([])
        let sdk = StubSDK.make(shopId: shop, connectivity: network, coreV2: true, environment: environment, completion: Rees46.BridgeErrors.completion { error in
            heard.mutate { $0.append(error) }
            first.fulfill()
        })
        wait(for: [first], timeout: 5)
        sdk.whenInitialized(Rees46.BridgeErrors.completion { error in
            heard.mutate { $0.append(error) }
            later.fulfill()
        })
        wait(for: [later], timeout: 5)
        XCTAssertEqual(heard.current, [.shopBlocked, .shopBlocked], "not the text of the old error")
        XCTAssertEqual(Rees46.BridgeErrors.error(of: .legacy(.shopBlocked)), .shopBlocked, "made from the old one")
        XCTAssertEqual(Rees46.BridgeErrors.error(of: .custom(error: "track: SDK is not initialized")), .notInitialized)
        XCTAssertEqual(Rees46.BridgeErrors.error(of: .custom(error: "track: the item id must not be empty")), .invalidArgument("track: the item id must not be empty"))
    }

    func test_a_request_release_cuts_off_reaches_the_bridge_as_cancelled() {
        let sdk = make()
        let held = DispatchSemaphore(value: 0)
        defer { held.signal() }
        StubURLProtocol.handler = { [handler = StubURLProtocol.handler] request in
            if request.path == "/products/get" { _ = held.wait(timeout: .now() + 10) }
            return handler(request)
        }
        let done = expectation(description: "products/get")
        let result = Locked<Result<ProductInfo, Rees46.SdkError>?>(nil)
        sdk.getProductInfo(id: "37", completion: Rees46.BridgeErrors.completion { result.current = $0; done.fulfill() })
        XCTAssertTrue(eventually { StubURLProtocol.requests(to: "/products/get", shop: sdk.shopId).count == 1 })
        sdk.release()
        wait(for: [done], timeout: 5)
        guard case .failure(.cancelled)? = result.current else { return XCTFail("\(String(describing: result.current))") }
    }

    func test_a_push_token_waiting_for_the_did_is_no_failure_to_the_bridge_on_both_cores() {
        for coreV2 in [true, false] {
            let shop = StubSDK.shopId()
            shops.append(shop)
            // The first /init fails: the device has no did; the next one brings it.
            let inits = Locked(0)
            StubURLProtocol.handler = { request in
                guard request.path == "/init" else { return StubReply(json: #"{"status":"success"}"#) }
                var call = 0
                inits.mutate { $0 += 1; call = $0 }
                return call == 1 ? StubReply(500) : StubReply(json: #"{"did":"d-new","seance":"s-1"}"#)
            }
            let settled = expectation(description: "the first /init settled")
            let sdk = StubSDK.make(shopId: shop, connectivity: network, coreV2: coreV2, environment: environment) { _ in settled.fulfill() }
            wait(for: [settled], timeout: 5)
            XCTAssertEqual(sdk.deviceId, "", "no did yet, coreV2 = \(coreV2)")

            let bridge: PersonalizationSDK = sdk
            let heard = expectation(description: "the bridge, once it went")
            let result = Locked<(Result<Void, Rees46.SdkError>, Bool)?>(nil)
            bridge.setPushToken(Rees46.PushToken(token: "t", provider: .fcm)) { result.current = ($0, Thread.isMainThread); heard.fulfill() }
            XCTAssertTrue(eventually { sdk.pendingPushToken != nil }, "it waits, coreV2 = \(coreV2)")
            XCTAssertNil(result.current)
            if !coreV2 {
                // The app's old completion is told at once, as it always was.
                let app = expectation(description: "the app")
                sdk.setPushTokenNotification(token: "t", isFirebaseNotification: true) { outcome in
                    if case .failure(let error) = outcome, error.isPushTokenWaitingForDeviceId { app.fulfill() }
                }
                wait(for: [app], timeout: 5)
            }

            // The next /init brings the did: the token goes, and the bridge hears that.
            if coreV2 {
                scheduler.advance(by: 1)
            } else {
                sdk.deleteUserCredentials()
            }
            wait(for: [heard], timeout: 5)
            guard case (.success, true)? = result.current else { return XCTFail("\(String(describing: result.current)), coreV2 = \(coreV2)") }
            XCTAssertEqual(StubURLProtocol.requests(to: "/mobile_push_tokens", shop: shop).first?.body["did"] as? String, "d-new")
            XCTAssertEqual(StubURLProtocol.requests(to: "/mobile_push_tokens", shop: shop).first?.body["platform"] as? String, "ios_firebase")
            sdk.release()
        }
    }

    // MARK: - An event through the queue

    func test_queue_event_completes_on_the_main_thread_once_accepted() throws {
        let sdk = make()
        network.isOnline = false
        func queue(_ path: String, _ body: [String: Any], on instance: PersonalizationSDK) -> (Result<Void, Rees46.SdkError>, Bool)? {
            let done = expectation(description: path)
            let result = Locked<(Result<Void, Rees46.SdkError>, Bool)?>(nil)
            instance.queueEvent(path: path, body: body) { result.current = ($0, Thread.isMainThread); done.fulfill() }
            wait(for: [done], timeout: 5)
            return result.current
        }
        let accepted = queue("push/custom", ["event": "promo"], on: sdk)
        guard case (.success, true)? = accepted else { return XCTFail("\(String(describing: accepted))") }
        let folder = try XCTUnwrap(sdk.storage.queueDirectory)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 1, "accepted: on disk, not sent")
        XCTAssertTrue(StubURLProtocol.requests(to: "/push/custom", shop: sdk.shopId).isEmpty)

        guard case (.failure(.invalidArgument), _)? = queue("products/get", [:], on: sdk) else { return XCTFail("not an event") }
        guard case (.failure(.invalidArgument), _)? = queue("push", ["value": Double.nan], on: sdk) else { return XCTFail("not JSON") }
        network.isOnline = true
        XCTAssertTrue(eventually { StubURLProtocol.requests(to: "/push/custom", shop: sdk.shopId).count == 1 })
        sdk.release()
        guard case (.failure(.notInitialized), _)? = queue("push", ["event": "view"], on: sdk) else { return XCTFail("released") }

        // The old core keeps no queue: the event goes at once and the bridge hears its answer.
        let legacy = make(coreV2: false)
        guard case (.success, true)? = queue("push", ["event": "view", "items": [["id": "37"]]], on: legacy) else { return XCTFail("sent") }
        XCTAssertEqual(StubURLProtocol.requests(to: "/push", shop: legacy.shopId).count, 1)
        XCTAssertEqual(StubURLProtocol.requests(to: "/push", shop: legacy.shopId).first?.body["did"] as? String, "d")
        StubURLProtocol.handler = { $0.path == "/push" ? StubReply(500) : StubReply() }
        guard case (.failure(.http(code: 500, serverCode: nil)), _)? = queue("push", ["event": "view"], on: legacy) else { return XCTFail("500") }
    }

    func test_queue_event_refuses_the_events_of_pushes_on_both_cores_which_go_through_handle_push() throws {
        for coreV2 in [true, false] {
            let sdk = make(coreV2: coreV2)
            for event in Rees46.PushEvent.allCases {
                let done = expectation(description: event.path)
                let result = Locked<Result<Void, Rees46.SdkError>?>(nil)
                sdk.queueEvent(path: event.path, body: ["code": "m-1", "type": "bulk"]) { result.current = $0; done.fulfill() }
                wait(for: [done], timeout: 5)
                guard case .failure(.invalidArgument(let what))? = result.current, what.contains("handlePush") else {
                    return XCTFail("\(event.path), coreV2 = \(coreV2): \(String(describing: result.current))")
                }
            }
            sdk.eventQueue?.settle()
            let folder = try XCTUnwrap(sdk.storage.queueDirectory)
            XCTAssertTrue(((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).isEmpty, "nothing queued")
            for event in Rees46.PushEvent.allCases {
                XCTAssertTrue(StubURLProtocol.requests(to: "/" + event.path, shop: sdk.shopId).isEmpty, "nothing sent")
            }
            sdk.release()
        }
    }

    // MARK: - The session

    func test_on_session_change_through_the_bridge_hears_each_new_sid_on_the_main_thread() {
        let sdk = make()
        let bridge: PersonalizationSDK = sdk
        let heard = Locked<[(String, Bool)]>([])
        let subscription = bridge.onSessionChange { sid in heard.mutate { $0.append((sid, Thread.isMainThread)) } }
        clock.advance(by: 2 * 60 * 60 + 1)
        lifecycle.send(.willEnterForeground)
        XCTAssertTrue(eventually { heard.current.count == 1 })
        XCTAssertEqual(heard.current.first?.0, "s-2")
        XCTAssertEqual(heard.current.first?.1, true)
        subscription.cancel()
        XCTAssertEqual(bridge.state, .ready)
        XCTAssertEqual(bridge.sessionId, "s-2")
    }

    // MARK: - The answers of /init

    /// An instance of a shop of its own, not waited for: its launch's `/init` is the test's to answer.
    private func makeUnsettled(identity: InMemoryUserIdentityRepository = InMemoryUserIdentityRepository(), coreV2: Bool = true) -> SimplePersonalizationSDK {
        let shop = StubSDK.shopId()
        shops.append(shop)
        return StubSDK.make(shopId: shop, identity: identity, connectivity: network, coreV2: coreV2, environment: environment)
    }

    /// `/init` answers in turn from `bodies`; the last one again once the others are used.
    private func answerInit(_ bodies: [String]) {
        let list = Locked(bodies)
        StubURLProtocol.handler = { request in
            guard request.path == "/init" else { return StubReply(json: #"{"status":"success"}"#) }
            var body = ""
            list.mutate { body = $0.count > 1 ? $0.removeFirst() : $0[0] }
            return StubReply(json: body)
        }
    }

    func test_on_init_answer_comes_on_the_main_thread_after_each_answer_with_its_agent_flag_set() {
        answerInit([
            #"{"did":"d","seance":"s-1","search":{"blank_mode":"agent"}}"#,
            #"{"did":"d","seance":"s-1","search":{"blank_mode":"history"}}"#,
        ])
        let sdk = makeUnsettled()
        let bridge: PersonalizationSDK = sdk
        // The answer is handed over on the main queue: the test, on it, subscribes before.
        let heard = Locked<[(agent: Bool, onMain: Bool)]>([])
        let subscription = bridge.onInitAnswer { heard.mutate { $0.append((bridge.search.agentEnabled, Thread.isMainThread)) } }
        XCTAssertTrue(eventually { heard.current.count == 1 }, "the launch's answer")
        XCTAssertEqual(heard.current.first?.agent, true, "the answer's flag is set when the bridge hears it")

        // A check of the shop: the next answer, with the same sid, comes too and brings its own flag.
        XCTAssertEqual(sdk.initMachine?.askShop(), .asked)
        XCTAssertTrue(eventually { heard.current.count == 2 }, "the check's answer")
        XCTAssertEqual(heard.current.map(\.agent), [true, false])
        XCTAssertTrue(heard.current.allSatisfy(\.onMain))
        subscription.cancel()
        sdk.release()
    }

    func test_on_init_answer_comes_on_a_launch_with_a_stored_device_id_and_the_same_sid_where_nothing_else_changes() {
        let answer = DispatchSemaphore(value: 0)
        defer { answer.signal() }
        StubURLProtocol.handler = { request in
            guard request.path == "/init" else { return StubReply(json: #"{"status":"success"}"#) }
            _ = answer.wait(timeout: .now() + 10)
            return StubReply(json: #"{"did":"d","seance":"s-0","search":{"blank_mode":"agent"}}"#)
        }
        let known = InMemoryUserIdentityRepository()
        known.deviceId = "d"
        known.seance = "s-0"
        known.seanceLastActTime = clock.now()
        let sdk = makeUnsettled(identity: known)
        let bridge: PersonalizationSDK = sdk
        XCTAssertEqual(bridge.state, .ready, "a stored device id is ready at once")
        XCTAssertFalse(bridge.search.agentEnabled, "no answer yet")

        let states = Locked<[Rees46.SdkState]>([])
        let sessions = Locked<[String]>([])
        let answers = Locked<[Bool]>([])
        let onState = bridge.onStateChange { state in states.mutate { $0.append(state) } }
        let onSession = bridge.onSessionChange { sid in sessions.mutate { $0.append(sid) } }
        let onAnswer = bridge.onInitAnswer { answers.mutate { $0.append(bridge.search.agentEnabled) } }
        answer.signal()

        XCTAssertTrue(eventually { answers.current == [true] }, "\(answers.current)")
        XCTAssertEqual(StubURLProtocol.answered(to: "/init", shop: sdk.shopId), 1)
        XCTAssertEqual(states.current, [.ready], "only the current state: it did not change")
        XCTAssertEqual(sessions.current, [], "the sid did not change")
        XCTAssertEqual(bridge.sessionId, "s-0")
        [onState, onSession, onAnswer].forEach { $0.cancel() }
        sdk.release()
    }

    func test_on_init_answer_comes_for_the_saved_answer_that_stands_in_and_then_for_the_servers() {
        let shop = StubSDK.shopId()
        shops.append(shop)
        let storage = ShopStorage(shopId: shop, logger: SdkLogger(shopId: shop, level: .none))
        XCTAssertTrue(storage.writeSavedInitAnswer(Data(#"{"did":"saved-did","seance":"s-0","search":{"blank_mode":"agent"}}"#.utf8)))
        let failing = Locked(true)
        StubURLProtocol.handler = { request in
            guard request.path == "/init" else { return StubReply(json: #"{"status":"success"}"#) }
            return failing.current ? StubReply(503) : StubReply(json: #"{"did":"saved-did","seance":"s-1"}"#)
        }
        let sdk = StubSDK.make(shopId: shop, connectivity: network, coreV2: true, environment: environment)
        let bridge: PersonalizationSDK = sdk
        let heard = Locked<[(agent: Bool, state: Rees46.SdkState)]>([])
        let subscription = bridge.onInitAnswer { heard.mutate { $0.append((bridge.search.agentEnabled, bridge.state)) } }

        XCTAssertTrue(eventually { heard.current.count == 1 }, "the saved answer stood in")
        XCTAssertEqual(heard.current.first?.agent, true, "its flag is set when the bridge hears it")
        XCTAssertEqual(heard.current.first?.state, .retrying)
        XCTAssertEqual(sdk.deviceId, "saved-did")

        failing.current = false
        XCTAssertTrue(eventually { self.scheduler.pending == 1 }, "/init is repeated after a pause")
        scheduler.advance(by: 1)
        XCTAssertTrue(eventually { heard.current.count == 2 }, "the server's answer")
        XCTAssertEqual(heard.current.last?.agent, false, "the server's answer has no agent")
        XCTAssertEqual(heard.current.last?.state, .ready)
        subscription.cancel()
        sdk.release()
    }

    func test_the_popups_v3_flag_is_nil_before_an_answer_and_each_answers_own_when_the_bridge_hears_it() {
        let answer = DispatchSemaphore(value: 0)
        defer { answer.signal() }
        let bodies = Locked([#"{"did":"d","seance":"s-1","popups_v3":true}"#, #"{"did":"d","seance":"s-1"}"#])
        StubURLProtocol.handler = { request in
            guard request.path == "/init" else { return StubReply(json: #"{"status":"success"}"#) }
            var body = ""
            bodies.mutate { body = $0.count > 1 ? $0.removeFirst() : $0[0] }
            _ = answer.wait(timeout: .now() + 10)
            return StubReply(json: body)
        }
        let sdk = makeUnsettled()
        let bridge: PersonalizationSDK = sdk
        XCTAssertNil(bridge.popupsV3InitFlag, "no answer yet")
        let heard = Locked<[Bool?]>([])
        let subscription = bridge.onInitAnswer { heard.mutate { $0.append(bridge.popupsV3InitFlag) } }
        answer.signal()
        XCTAssertTrue(eventually { heard.current == [true] }, "\(heard.current)")

        // A check of the shop, with the same sid: the shop has no popups v3 any more.
        answer.signal()
        XCTAssertEqual(sdk.initMachine?.askShop(), .asked)
        XCTAssertTrue(eventually { heard.current == [true, false] }, "\(heard.current)")
        subscription.cancel()
        sdk.release()
    }

    func test_the_popups_v3_flag_of_the_saved_answer_that_stands_in() {
        let shop = StubSDK.shopId()
        shops.append(shop)
        let storage = ShopStorage(shopId: shop, logger: SdkLogger(shopId: shop, level: .none))
        XCTAssertTrue(storage.writeSavedInitAnswer(Data(#"{"did":"saved-did","seance":"s-0","popups_v3":true}"#.utf8)))
        StubURLProtocol.handler = { request in
            request.path == "/init" ? StubReply(503) : StubReply(json: #"{"status":"success"}"#)
        }
        let sdk = StubSDK.make(shopId: shop, connectivity: network, coreV2: true, environment: environment)
        let bridge: PersonalizationSDK = sdk
        let heard = Locked<[Bool?]>([])
        let subscription = bridge.onInitAnswer { heard.mutate { $0.append(bridge.popupsV3InitFlag) } }
        XCTAssertTrue(eventually { heard.current == [true] }, "\(heard.current)")
        XCTAssertEqual(bridge.state, .retrying)
        subscription.cancel()
        sdk.release()
    }

    func test_the_popups_v3_flag_on_the_old_core() {
        answerInit([#"{"did":"d","seance":"s-1","popups_v3":true}"#])
        let sdk = makeUnsettled(coreV2: false)
        let bridge: PersonalizationSDK = sdk
        XCTAssertTrue(eventually { sdk.state == .ready })
        XCTAssertEqual(bridge.popupsV3InitFlag, true)
        sdk.release()
    }

    func test_a_cancelled_on_init_answer_hears_no_later_answer_and_the_others_still_do() {
        let sdk = make()
        // The launch's answer was handed over before it settled: it is heard by nobody below.
        drainMainQueue()
        let bridge: PersonalizationSDK = sdk
        let heard = Locked<[String]>([])
        let cancelled = bridge.onInitAnswer { heard.mutate { $0.append("cancelled") } }
        let kept = bridge.onInitAnswer { heard.mutate { $0.append("kept") } }
        XCTAssertEqual(sdk.initMachine?.askShop(), .asked)
        XCTAssertTrue(eventually { heard.current.count == 2 })
        XCTAssertEqual(heard.current, ["cancelled", "kept"], "in the order they subscribed")

        cancelled.cancel()
        clock.advance(by: 10 * 60)
        XCTAssertEqual(sdk.initMachine?.askShop(), .asked)
        // Both are told in one go: once the kept one heard it, the cancelled one would have too.
        XCTAssertTrue(eventually { heard.current.count == 3 })
        XCTAssertEqual(heard.current, ["cancelled", "kept", "kept"])
        kept.cancel()
        sdk.release()
    }

    func test_on_init_answer_on_the_old_core_is_never_called() {
        answerInit([#"{"did":"d","seance":"s-1","search":{"blank_mode":"agent"}}"#])
        let sdk = makeUnsettled(coreV2: false)
        let bridge: PersonalizationSDK = sdk
        let none = expectation(description: "an answer heard on the old core")
        none.isInverted = true
        let subscription = bridge.onInitAnswer { none.fulfill() }
        XCTAssertTrue(eventually { StubURLProtocol.answered(to: "/init", shop: sdk.shopId) >= 1 && sdk.state == .ready })
        wait(for: [none], timeout: 0.3)
        subscription.cancel()
        sdk.release()
    }
}
