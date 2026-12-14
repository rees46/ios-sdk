//
//  GamesTests.swift
//  REES46CoreTests
//
//  DEV-4968: games — the address of the game page, the bridge of its protocol (`ready` → `init`,
//  `started`, `finished`, `close`, `vibrate`, `share`, `open_link`, `motion_subscribe`), the events
//  `game_open` / `game_start` / `game_finish` / `game_close`, `PersonalizationGames.open` (`Games.open`),
//  the "Game" button of a story slide (the player pauses and goes on) and of a popup v3.
//
//  The CI runs these tests in a test process without an app, on a simulator booted just before.
//  There the first start of CoreMotion and of WebKit's processes took up to minutes: the main thread
//  waited in them, and while WebKit started, no work off the main thread got a thread at all — the
//  identity stage of `Games.open`, a predicate expectation, a global queue. So the waits here run
//  the main run loop until a state holds, looking at the state before the clock; those services
//  start outside the waits of the tests; and nothing of a test — a game, a request, a window, a
//  listener — is left for the next one.
//

import XCTest
import UIKit
@testable import REES46

final class GamesTests: XCTestCase {

    /// The most a wait for a state of the games takes; on a healthy machine it is met at once.
    private static let patience: TimeInterval = 120
    /// The most a first start of WebKit's processes may take on a simulator booted just before.
    private static let coldStart: TimeInterval = 300

    private var sdk: StoriesFakeSDK!
    private var stub: StoriesV3Stub!
    private var presented: [(game: PersonalizationGameViewController, presenter: UIViewController?)] = []
    /// Dismissals of the games that leave the screen only when the test lets them (`presentLeavingOnRequest`).
    private var dismissals: [() -> Void] = []
    /// The listeners of the test: the SDK holds a listener unowned, so they live until its games are closed.
    private var recorders: [StoriesEventRecorder] = []
    /// The windows the test shows.
    private var windows: [UIWindow] = []
    private var savedPresent: ((PersonalizationGameViewController, UIViewController, @escaping (Bool) -> Void) -> Void)!
    private var savedAwaitPresenter: ((UIViewController?, @escaping (UIViewController?) -> Void) -> Void)!

    /// The request queue of `sdk`, where the identity stage of `Games.open` runs: the test's own, so no
    /// other test waits for its requests, has its own held while it is suspended or gets them later.
    private var requests: OperationQueue { sdk.sessionQueue.queue }

    override class func setUp() {
        super.setUp()
        // A game's bridge asks CoreMotion, the device and the locale. The first ask on a simulator
        // booted just before held the main thread for minutes; asked here, it is before any wait.
        _ = GameBridge(code: "warm_up", source: .sdk, sourceId: nil) { _, _ in }.capabilities
    }

    override func setUp() {
        super.setUp()
        waitForWorkerThreads()
        PersonalizationGames.close()
        waitUntil("no game of an earlier test on the screen") { !PersonalizationGames.isOnScreen }
        stub = StoriesV3Stub()
        let queue = SessionQueue(name: "GamesTests.requests")
        queue.queue.qualityOfService = .userInitiated
        sdk = StoriesFakeSDK(shopId: "games-\(UUID().uuidString)", sessionQueue: queue)
        presented = []
        dismissals = []
        recorders = []
        windows = []
        savedPresent = PersonalizationGames.present
        savedAwaitPresenter = PersonalizationGames.awaitPresenter
        PersonalizationGames.awaitPresenter = { presenter, completion in completion(presenter ?? UIViewController()) }
        PersonalizationGames.present = { [unowned self] game, presenter, completion in
            game.dismissAction = { _, done in done() }
            self.presented.append((game, presenter))
            completion(true)
        }
        PersonalizationGames.apiHost = "app.rees46.ru"
        PersonalizationGames.cdnHost = nil
    }

    /// Whatever the test failed on, nothing of it is left: no game open, opening or leaving the screen,
    /// no request of it waiting (its events reach the stub, not the network), no window, no listener.
    override func tearDown() {
        // A stall the test set off (WebKit starting) is waited out here, not in the next test.
        waitForWorkerThreads()
        PersonalizationGames.close()
        // An identity stage still waiting for the did ends at once; the requests held run and find
        // their game closed.
        sdk.deviceId = "fake-device-id"
        requests.isSuspended = false
        drainIdentityQueue()
        dismissals.forEach { $0() }
        dismissals = []
        waitUntil("the games of the test off the screen") { !PersonalizationGames.isOnScreen }
        for window in windows {
            window.isHidden = true
            window.rootViewController = nil
        }
        windows = []
        recorders.forEach { sdk.removeEventListener($0) }
        recorders = []
        PersonalizationGames.awaitPresenter = savedAwaitPresenter
        PersonalizationGames.present = savedPresent
        PersonalizationGames.apiHost = nil
        PersonalizationGames.cdnHost = nil
        PersonalizationGames.deviceIdTimeout = 15
        stub.restore()
        sdk = nil
        super.tearDown()
    }

    // MARK: - Waiting

    /// Runs the main run loop until `condition` holds; fails after `timeout`. The state is looked at
    /// before the clock, so a main thread held past the limit does not fail a state that came
    /// meanwhile; and nothing here needs a worker thread, as a predicate expectation does.
    private func waitUntil(
        _ what: String, timeout: TimeInterval = GamesTests.patience,
        file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else {
                return XCTFail("Not \(what) in \(Int(timeout)) s", file: file, line: line)
            }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }

    /// Work off the main thread gets a thread again. While WebKit's processes first started on the CI,
    /// none did for minutes, and the tests run then timed out one after another on requests that had
    /// not started; a test starts once that is over.
    private func waitForWorkerThreads() {
        var ran = false
        DispatchQueue.global().async { DispatchQueue.main.async { ran = true } }
        waitUntil("a worker thread free", timeout: Self.coldStart) { ran }
    }

    /// The identity stage of every open so far has run, and what it put on the main queue too.
    private func drainIdentityQueue(file: StaticString = #filePath, line: UInt = #line) {
        var drained = false
        requests.addBarrierBlock { DispatchQueue.main.async { drained = true } }
        waitUntil("the identity stage drained", file: file, line: line) { drained }
    }

    /// The page of `game` answers a script: WebKit's processes have started. On the CI their first
    /// start took minutes; waited out in the test that started them (with the worker threads it held,
    /// in tearDown), it takes nothing from the tests after.
    private func settleWebKit(of game: PersonalizationGameViewController, file: StaticString = #filePath, line: UInt = #line) throws {
        let web = try XCTUnwrap(game.webView, file: file, line: line)
        var answered = false
        web.evaluateJavaScript("1") { _, _ in answered = true }
        waitUntil("an answer of the page", timeout: Self.coldStart, file: file, line: line) { answered }
    }

    /// A recorder of the events of `source`, until tearDown.
    private func listen(_ source: PersonalizationEventSource) -> StoriesEventRecorder {
        let recorder = StoriesEventRecorder()
        sdk.addEventListener(recorder, source: source)
        recorders.append(recorder)
        return recorder
    }

    /// A window of the test, key and visible, over `root`.
    private func showWindow(_ window: UIWindow, root: UIViewController = UIViewController()) {
        windows.append(window)
        window.rootViewController = root
        window.makeKeyAndVisible()
    }

    // MARK: - The page

    private func query(_ url: URL?) -> [String: String] {
        let hash = url?.fragment ?? ""
        var components = URLComponents()
        components.percentEncodedQuery = hash
        return Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { first, _ in first }
    }

    func test_the_address_of_the_game_page() throws {
        let url = try XCTUnwrap(GamePage.url(
            cdn: "cdn.rees46.ru", shopId: "shop-key", did: "d+1/2=", sid: "s&1", code: "spring_wheel", api: "https://app.rees46.ru/",
            source: .story, sourceId: "40", testMode: true, lang: "ru"
        ))
        XCTAssertEqual(url.absoluteString.components(separatedBy: "#").first, "https://cdn.rees46.ru/games/index.html")
        XCTAssertNil(url.query, "the parameters go in the hash: not in the logs of the CDN")
        XCTAssertEqual(query(url), [
            "shop_id": "shop-key", "did": "d+1/2=", "sid": "s&1", "code": "spring_wheel", "api": "https://app.rees46.ru",
            "source": "story", "source_id": "40", "platform": "ios", "lang": "ru", "testmode": "1"
        ])
        XCTAssertTrue(url.fragment?.contains("did=d%2B1%2F2%3D") == true, "`+` is not a space for URLSearchParams")
    }

    func test_the_page_of_a_game_of_the_sdk_without_the_test_mode() throws {
        let url = try XCTUnwrap(GamePage.url(
            cdn: "https://cdn.rees46.ru", shopId: "k", did: "d", sid: "s", code: "box", api: "app.rees46.ru",
            source: .sdk, sourceId: nil, testMode: false, lang: "en"
        ))
        let params = query(url)
        XCTAssertEqual(url.host, "cdn.rees46.ru")
        XCTAssertEqual(params["api"], "https://app.rees46.ru", "only https")
        XCTAssertEqual(params["source"], "sdk")
        XCTAssertNil(params["source_id"])
        XCTAssertNil(params["testmode"])
        XCTAssertNil(GamePage.url(cdn: "", shopId: "k", did: "d", sid: "s", code: "box", api: "app.test", source: .sdk, sourceId: nil, testMode: false, lang: "en"))
    }

    func test_the_cdn_of_the_cluster_of_the_sdk() {
        XCTAssertEqual(PersonalizationGames.cdn(apiBase: "https://api.rees46.ru/"), "cdn.rees46.ru")
        XCTAssertEqual(PersonalizationGames.cdn(apiBase: "api.rees46.kz"), "cdn.rees46.kz")
        XCTAssertEqual(PersonalizationGames.cdn(apiBase: "https://r46.technodom.kz"), "cdn.r46.technodom.kz")
        XCTAssertEqual(PersonalizationGames.cdn(apiBase: nil), "cdn.rees46.ru")
    }

    // MARK: - The bridge

    private final class Motion: GameMotionSource {
        var isAvailable = true
        private(set) var starts = 0
        private(set) var stops = 0
        var handler: ((Double, Double, Double) -> Void)?
        func start(_ handler: @escaping (Double, Double, Double) -> Void) { starts += 1; self.handler = handler }
        func stop() { stops += 1 }
    }

    private struct Sent {
        let type: String
        let payload: [String: Any]
    }

    /// The bridge with its outputs recorded.
    private func bridge(source: PersonalizationGameSource = .story, sourceId: String? = "40") -> (GameBridge, () -> [Sent], () -> [(String, [String: Any])]) {
        var scripts: [String] = []
        var events: [(String, [String: Any])] = []
        let bridge = GameBridge(code: "spring_wheel", source: source, sourceId: sourceId) { events.append(($0, $1)) }
        bridge.evaluate = { scripts.append($0) }
        bridge.canVibrate = true
        bridge.locale = "ru"
        let sent = { () -> [Sent] in
            scripts.compactMap { script in
                let prefix = "window.r46GameHost && window.r46GameHost.receive("
                guard script.hasPrefix(prefix), script.hasSuffix(")") else { return nil }
                let json = String(script.dropFirst(prefix.count).dropLast())
                guard let object = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
                      object["r46_game"] as? Int == 1, let type = object["type"] as? String else { return nil }
                return Sent(type: type, payload: object["payload"] as? [String: Any] ?? [:])
            }
        }
        return (bridge, sent, { events })
    }

    private func message(_ type: String, _ payload: [String: Any]? = nil) -> [String: Any] {
        var message: [String: Any] = ["r46_game": 1, "type": type]
        if let payload { message["payload"] = payload }
        return message
    }

    func test_ready_is_answered_with_init() {
        let (bridge, sent, _) = bridge()
        let motion = Motion()
        bridge.motion = motion
        var ready = 0
        bridge.onReady = { ready += 1 }
        bridge.receive(message("ready"))
        XCTAssertEqual(ready, 1)
        let answer = sent()
        XCTAssertEqual(answer.map(\.type), ["init"])
        XCTAssertEqual(answer.first?.payload["platform"] as? String, "ios")
        XCTAssertEqual(answer.first?.payload["locale"] as? String, "ru")
        XCTAssertEqual(answer.first?.payload["capabilities"] as? [String: Bool], ["vibrate": true, "share": true, "open_link": true, "motion": true])
        motion.isAvailable = false
        bridge.canVibrate = false
        bridge.receive(message("ready"))
        XCTAssertEqual(sent().last?.payload["capabilities"] as? [String: Bool], ["vibrate": false, "share": true, "open_link": true, "motion": false],
                       "no motion where the accelerometer is not there")
    }

    func test_other_messages_are_ignored_and_a_json_string_is_read() {
        let (bridge, sent, _) = bridge()
        bridge.receive(["r46_game": 2, "type": "ready"])
        bridge.receive(["type": "ready"])
        bridge.receive(["r46_game": 1])
        bridge.receive("not json")
        bridge.receive(42)
        XCTAssertTrue(sent().isEmpty)
        bridge.receive(#"{"r46_game":1,"type":"ready"}"#)
        XCTAssertEqual(sent().map(\.type), ["init"], "Android-style JSON strings work too")
    }

    func test_the_attempt_reaches_the_listener_with_the_source() {
        let (bridge, _, events) = bridge()
        bridge.receive(message("started", ["session_id": "s-1"]))
        bridge.receive(message("finished", [
            "session_id": "s-1", "won": true, "outcome": ["id": "o1", "name": "10%", "type": "promo"], "value": "SPRING10", "score": 0
        ]))
        let list = events()
        XCTAssertEqual(list.map(\.0), ["game_start", "game_finish"])
        XCTAssertEqual(list[0].1["session_id"] as? String, "s-1")
        XCTAssertEqual(list[0].1["source"] as? String, "story")
        XCTAssertEqual(list[0].1["source_id"] as? String, "40")
        XCTAssertEqual(list[1].1["won"] as? Bool, true)
        XCTAssertEqual(list[1].1["value"] as? String, "SPRING10")
        XCTAssertEqual((list[1].1["outcome"] as? [String: Any])?["id"] as? String, "o1")
        XCTAssertEqual(list[1].1["score"] as? Int, 0)
    }

    func test_close_vibrate_share_and_links() {
        let (bridge, _, _) = bridge()
        var closed = 0, vibrations: [Int] = [], shared: [(String, URL?)] = [], links: [URL] = []
        bridge.onClose = { closed += 1 }
        bridge.vibrate = { vibrations.append($0) }
        bridge.share = { shared.append(($0, $1)) }
        bridge.openLink = { links.append($0) }
        bridge.receive(message("vibrate", ["ms": 200]))
        bridge.receive(message("vibrate", ["ms": 5000]))
        bridge.receive(message("vibrate", ["ms": 0]))
        bridge.receive(message("vibrate", ["ms": Double.greatestFiniteMagnitude]))
        bridge.receive(message("vibrate", ["ms": -Double.greatestFiniteMagnitude]))
        bridge.receive(message("vibrate", ["ms": "1e100"]))
        bridge.receive(message("vibrate", ["ms": Double.nan]))
        bridge.receive(message("vibrate", ["ms": Double.infinity]))
        bridge.receive(message("vibrate", ["ms": "not a number"]))
        bridge.receive(message("vibrate", ["ms": "1e999"]))
        XCTAssertEqual(vibrations, [200, 1000, 1000, 1000], "at most a second")
        bridge.receive(message("share", ["text": "I won!", "url": "https://shop.test/game"]))
        bridge.receive(message("share", ["text": "No link", "url": "javascript:alert(1)"]))
        XCTAssertEqual(shared.map(\.0), ["I won!", "No link"])
        XCTAssertEqual(shared.map { $0.1?.absoluteString }, ["https://shop.test/game", nil])
        bridge.receive(message("open_link", ["url": "https://shop.test/rules"]))
        bridge.receive(message("open_link", ["url": "myapp://cart"]))
        bridge.receive(message("open_link", ["url": "javascript:void(0)"]))
        XCTAssertEqual(links.map(\.absoluteString), ["https://shop.test/rules"], "only http(s)")
        bridge.receive(message("close"))
        XCTAssertEqual(closed, 1)
        bridge.canVibrate = false
        bridge.receive(message("vibrate", ["ms": 200]))
        XCTAssertEqual(vibrations.count, 4, "no vibration without the capability")
    }

    func test_motion_is_sent_once_subscribed_and_stops_with_the_game() {
        let (bridge, sent, _) = bridge()
        let motion = Motion()
        bridge.motion = motion
        bridge.receive(message("motion_subscribe"))
        bridge.receive(message("motion_subscribe"))
        XCTAssertEqual(motion.starts, 1)
        motion.handler?(0.5, -1, 9.81)
        let last = sent().last
        XCTAssertEqual(last?.type, "motion")
        XCTAssertEqual(last?.payload["x"] as? Double, 0.5)
        XCTAssertEqual(last?.payload["y"] as? Double, -1)
        XCTAssertEqual(last?.payload["z"] as? Double, 9.81)
        bridge.stop()
        XCTAssertEqual(motion.stops, 1)
        let off = Motion()
        off.isAvailable = false
        bridge.motion = off
        bridge.receive(message("motion_subscribe"))
        XCTAssertEqual(off.starts, 0, "not without an accelerometer")
    }

    func test_only_the_main_frame_of_the_game_page_talks_to_the_bridge() throws {
        let page = try XCTUnwrap(URL(string: "https://cdn.rees46.ru/games/index.html#code=spring_wheel"))
        XCTAssertTrue(GameBridge.isGamePage(isMainFrame: true, scheme: "https", host: "cdn.rees46.ru", page: page))
        XCTAssertTrue(GameBridge.isGamePage(isMainFrame: true, scheme: "HTTPS", host: "CDN.rees46.ru", page: page), "the case does not matter")
        XCTAssertFalse(GameBridge.isGamePage(isMainFrame: false, scheme: "https", host: "cdn.rees46.ru", page: page), "an iframe of the page")
        XCTAssertFalse(GameBridge.isGamePage(isMainFrame: true, scheme: "https", host: "app.rees46.ru", page: page), "another host")
        XCTAssertFalse(GameBridge.isGamePage(isMainFrame: true, scheme: "https", host: "cdn.rees46.ru.evil.test", page: page))
        XCTAssertFalse(GameBridge.isGamePage(isMainFrame: true, scheme: "http", host: "cdn.rees46.ru", page: page), "only https")
        XCTAssertFalse(GameBridge.isGamePage(isMainFrame: true, scheme: "https", host: "", page: page))
        XCTAssertFalse(GameBridge.isGamePage(isMainFrame: true, scheme: nil, host: nil, page: page))
    }

    // MARK: - The container

    func test_the_container_closes_once_by_the_page_and_hides_its_close_button_on_ready() throws {
        var events: [String] = []
        let bridge = GameBridge(code: "spring_wheel", source: .sdk, sourceId: nil) { type, _ in events.append(type) }
        // A host that does not resolve: the page the container loads is no real server's.
        let url = try XCTUnwrap(URL(string: "https://cdn.test/games/index.html#code=spring_wheel"))
        let game = PersonalizationGameViewController(url: url, bridge: bridge)
        var dismissed = 0, closed = 0
        game.dismissAction = { _, done in dismissed += 1; done() }
        game.onClosed = { closed += 1 }
        game.didPresent()
        game.loadViewIfNeeded()
        XCTAssertEqual(game.modalPresentationStyle, .overFullScreen, "the player stays under the game")
        XCTAssertNotNil(game.webView)
        XCTAssertFalse(game.closeButton.isHidden, "for a page that has not loaded")
        bridge.receive(["r46_game": 1, "type": "ready"])
        XCTAssertTrue(game.closeButton.isHidden, "the page draws its own")
        bridge.receive(["r46_game": 1, "type": "close"])
        game.close()
        XCTAssertEqual(dismissed, 1)
        XCTAssertEqual(closed, 1)
        XCTAssertEqual(events, ["game_open", "game_close"])
        try settleWebKit(of: game)
    }

    // MARK: - Games.open

    private func waitPresented(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
        waitUntil("\(count) games shown", file: file, line: line) { presented.count >= count }
    }

    /// Games are shown at once and leave the screen only when the test calls their `dismissals`.
    private func presentLeavingOnRequest() {
        PersonalizationGames.present = { [unowned self] game, presenter, completion in
            game.dismissAction = { [unowned self] _, done in self.dismissals.append(done) }
            self.presented.append((game, presenter))
            completion(true)
        }
    }

    func test_games_open_shows_the_page_and_reports_the_events() throws {
        let recorder = listen(.game)
        var closed = 0
        XCTAssertTrue(Games.open("spring_wheel", sdk: sdk) { closed += 1 })
        waitPresented(1)
        let game = try XCTUnwrap(presented.first?.game)
        let params = query(game.url)
        XCTAssertEqual(game.url.host, "cdn.rees46.ru")
        XCTAssertEqual(params["shop_id"], sdk.shopId)
        XCTAssertEqual(params["did"], "fake-device-id")
        XCTAssertEqual(params["code"], "spring_wheel")
        XCTAssertEqual(params["api"], "https://app.rees46.ru")
        XCTAssertEqual(params["source"], "sdk")
        XCTAssertEqual(params["platform"], "ios")
        XCTAssertTrue(PersonalizationGames.isOpen)
        game.bridge.receive(["r46_game": 1, "type": "close"])
        XCTAssertFalse(PersonalizationGames.isOpen)
        XCTAssertEqual(closed, 1)
        waitUntil("game_open and game_close heard") { recorder.events.count >= 2 }
        XCTAssertEqual(recorder.types, ["game_open", "game_close"])
        XCTAssertEqual(recorder.events.first?.source, .game)
        XCTAssertEqual(recorder.events.first?.campaignId, "spring_wheel")
        XCTAssertNil(recorder.events.first?.blockId)
        XCTAssertNil(recorder.events.first?.slideId)
        XCTAssertEqual(recorder.events.first?.params["source"] as? String, "sdk")
        XCTAssertEqual(recorder.events.first?.json["campaign_id"] as? String, "spring_wheel")
    }

    func test_one_game_at_a_time_and_no_game_without_a_code() throws {
        XCTAssertFalse(Games.open("  ", sdk: sdk))
        Games.open("first", sdk: sdk)
        waitPresented(1)
        Games.open("second", sdk: sdk)
        waitPresented(2)
        XCTAssertTrue(try XCTUnwrap(presented.first?.game).isClosed, "a new game closes the previous one")
        XCTAssertFalse(try XCTUnwrap(presented.last?.game).isClosed)
        Games.close()
        XCTAssertTrue(try XCTUnwrap(presented.last?.game).isClosed)
    }

    func test_close_and_replacement_cancel_pending_identity_requests() {
        let recorder = listen(.game)
        var closed: [String] = []
        requests.isSuspended = true
        Games.open("cancelled", sdk: sdk) { closed.append("cancelled") }
        Games.close()
        Games.open("replaced", sdk: sdk) { closed.append("replaced") }
        Games.open("latest", sdk: sdk) { closed.append("latest") }
        XCTAssertEqual(closed, ["cancelled", "replaced"])
        requests.isSuspended = false
        drainIdentityQueue()
        XCTAssertEqual(presented.map { $0.game.bridge.code }, ["latest"])
        XCTAssertEqual(recorder.types, ["game_open"])
        Games.close()
        XCTAssertEqual(closed, ["cancelled", "replaced", "latest"])
    }

    func test_close_and_replacement_cancel_pending_presenters() {
        let recorder = listen(.game)
        var completions: [(UIViewController?) -> Void] = []
        PersonalizationGames.awaitPresenter = { _, completion in completions.append(completion) }
        var closed: [String] = []
        Games.open("cancelled", sdk: sdk) { closed.append("cancelled") }
        drainIdentityQueue()
        Games.close()
        Games.open("replaced", sdk: sdk) { closed.append("replaced") }
        drainIdentityQueue()
        Games.open("latest", sdk: sdk) { closed.append("latest") }
        drainIdentityQueue()
        XCTAssertEqual(completions.count, 3)
        XCTAssertEqual(closed, ["cancelled", "replaced"])
        XCTAssertTrue(recorder.types.isEmpty)
        completions.first?(UIViewController())
        completions.dropFirst().first?(nil)
        completions.last?(UIViewController())
        XCTAssertEqual(presented.map { $0.game.bridge.code }, ["latest"])
        XCTAssertEqual(recorder.types, ["game_open"])
        Games.close()
        XCTAssertEqual(closed, ["cancelled", "replaced", "latest"])
    }

    func test_missing_presenter_resumes_story_without_game_events() throws {
        let recorder = listen(.game)
        var completion: ((UIViewController?) -> Void)?
        PersonalizationGames.awaitPresenter = { _, reply in completion = reply }
        let slide = try storySlide([["type": "button", "title": "Play", "action": "game", "game_code": "spring_wheel"]])
        let story = PersonalizationStory(id: "40", name: "Spring", slides: [slide])
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        let viewer = session.makeViewer(stories: [story], startIndex: 0)
        session.buttonTapped(story, slide, try XCTUnwrap(slide.buttons.first), in: viewer)
        drainIdentityQueue()
        XCTAssertTrue(viewer.state.pauses.contains(.game))
        XCTAssertTrue(recorder.types.isEmpty)
        try XCTUnwrap(completion)(nil)
        XCTAssertFalse(viewer.state.pauses.contains(.game))
        XCTAssertFalse(Games.isOpen)
        XCTAssertTrue(presented.isEmpty)
        XCTAssertTrue(recorder.types.isEmpty)
    }

    func test_open_event_waits_for_successful_presentation() {
        let recorder = listen(.game)
        var completion: ((Bool) -> Void)?
        PersonalizationGames.present = { [unowned self] game, presenter, reply in
            game.dismissAction = { _, done in done() }
            self.presented.append((game, presenter))
            completion = reply
        }
        var closed = 0
        Games.open("pending", sdk: sdk) { closed += 1 }
        drainIdentityQueue()
        XCTAssertTrue(recorder.types.isEmpty)
        Games.close()
        completion?(true)
        XCTAssertEqual(closed, 1)
        XCTAssertTrue(recorder.types.isEmpty)
        Games.open("shown", sdk: sdk)
        drainIdentityQueue()
        XCTAssertTrue(recorder.types.isEmpty)
        completion?(true)
        XCTAssertEqual(recorder.types, ["game_open"])
        Games.close()
        XCTAssertEqual(recorder.types, ["game_open", "game_close"])
    }

    func test_a_new_game_is_shown_once_the_closed_one_has_left_the_screen() {
        presentLeavingOnRequest()
        var closed: [String] = []
        Games.open("first", sdk: sdk) { closed.append("first") }
        waitPresented(1)
        Games.open("second", sdk: sdk) { closed.append("second") }
        drainIdentityQueue()
        XCTAssertEqual(closed, ["first"])
        XCTAssertEqual(presented.map { $0.game.bridge.code }, ["first"], "not over the game that is leaving: UIKit would refuse")
        XCTAssertEqual(dismissals.count, 1)
        dismissals.first?()
        XCTAssertEqual(presented.map { $0.game.bridge.code }, ["first", "second"])
        XCTAssertTrue(Games.isOpen)
        XCTAssertTrue(PersonalizationGames.current === presented.last?.game)
        Games.close()
        dismissals.forEach { $0() }
        XCTAssertEqual(closed, ["first", "second"])
        XCTAssertNil(PersonalizationGames.leaving)
    }

    func test_a_game_closed_while_the_previous_one_leaves_is_not_shown() {
        presentLeavingOnRequest()
        var closed: [String] = []
        Games.open("first", sdk: sdk) { closed.append("first") }
        waitPresented(1)
        Games.open("second", sdk: sdk) { closed.append("second") }
        drainIdentityQueue()
        Games.close()
        XCTAssertEqual(closed, ["first", "second"])
        dismissals.forEach { $0() }
        XCTAssertEqual(presented.map { $0.game.bridge.code }, ["first"])
        XCTAssertFalse(Games.isOpen)
    }

    func test_rejected_presentation_closes_once_without_game_events() {
        let recorder = listen(.game)
        PersonalizationGames.present = { _, _, completion in completion(false) }
        var closed = 0
        Games.open("rejected", sdk: sdk) { closed += 1 }
        drainIdentityQueue()
        Games.close()
        XCTAssertEqual(closed, 1)
        XCTAssertFalse(Games.isOpen)
        XCTAssertTrue(recorder.types.isEmpty)
    }

    // MARK: - The window of the game: above the popups

    func test_the_window_of_a_game_is_above_the_windows_of_popups() throws {
        let popups = try ["banner", "modal", "fullscreen", "bottom_sheet", "toast"].map { layout in
            try XCTUnwrap(PopupsTestDesigns.popup(1, ["layout": layout, "placement": layout == "toast" ? "top" : "center"]))
        }
        for popup in popups {
            XCTAssertGreaterThan(PersonalizationGameViewController.windowLevel, PopupV3ViewController.windowLevel(popup), "\(popup.layout)")
        }
    }

    /// A test process has no window scene, and UIKit does not finish a presentation there: the game
    /// is answered as shown by hand and leaves the screen at once, as UIKit's dismissal would.
    private func presentInOwnWindowAsShown() {
        let own = savedPresent!
        PersonalizationGames.present = { game, host, completion in
            game.dismissAction = { _, done in done() }
            own(game, host) { _ in }
            completion(true)
        }
    }

    /// The cross of the game, as a tap on it calls it.
    private func tapCross(of game: PersonalizationGameViewController) {
        game.loadViewIfNeeded()
        for action in game.closeButton.actions(forTarget: game, forControlEvent: .touchUpInside) ?? [] {
            _ = game.perform(NSSelectorFromString(action))
        }
    }

    func test_the_window_of_a_game_is_the_key_one_while_it_is_on_the_screen_and_goes_with_it() throws {
        let app = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        showWindow(app)
        let page = try XCTUnwrap(URL(string: "https://cdn.test/games/index.html"))
        let game = PersonalizationGameViewController(url: page, bridge: GameBridge(code: "spring_wheel", source: .sdk, sourceId: nil) { _, _ in })
        game.dismissAction = { _, done in done() }
        game.presentInOwnWindow(over: app, statusBarFrom: app.rootViewController) { _ in }
        let window = try XCTUnwrap(game.gameWindow)
        XCTAssertFalse(window === app)
        XCTAssertEqual(window.windowLevel, PersonalizationGameViewController.windowLevel)
        XCTAssertFalse(window.isHidden)
        XCTAssertTrue(window.isKeyWindow, "the input and VoiceOver of the page are the game's")
        XCTAssertTrue(game.presentingViewController === window.rootViewController)

        game.close()
        XCTAssertNil(game.gameWindow)
        XCTAssertTrue(window.isHidden, "it takes no touches")
        XCTAssertNil(window.rootViewController, "nor holds the game")
        XCTAssertTrue(app.isKeyWindow, "the window of the app is the key one again")
        try settleWebKit(of: game)
    }

    /// The "Game" button of a popup: the tap made the popup's window the key one, so the key root the
    /// game is opened from is the popup's controller; the popup then closes and takes its window away.
    /// The game is not inside that window: it stays until its cross and reports its close.
    func test_a_game_opened_from_a_popup_stays_when_the_popup_window_goes_and_closes_by_its_cross() throws {
        let recorder = listen(.game)
        presentInOwnWindowAsShown()
        PersonalizationGames.cdnHost = "cdn.test"
        let app = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        showWindow(app)
        let popup = PopupV3Window(frame: app.bounds)
        popup.windowLevel = PopupV3ViewController.windowLevel(try XCTUnwrap(PopupsTestDesigns.popup(9050)))
        let popupController = UIViewController()
        showWindow(popup, root: popupController)
        PersonalizationGames.awaitPresenter = { _, completion in completion(popupController) }

        PersonalizationGames.open("mock_game", sdk: sdk, source: .popup, sourceId: "9050", apiHost: nil, from: nil, onClose: nil)
        waitUntil("game_open heard") { recorder.types.contains("game_open") }
        let game = try XCTUnwrap(PersonalizationGames.current)
        let window = try XCTUnwrap(game.gameWindow)
        XCTAssertFalse(window === popup, "not inside the window of the popup")
        XCTAssertGreaterThan(window.windowLevel, popup.windowLevel)
        XCTAssertTrue(game.presentingViewController === window.rootViewController)
        // The popup closes after its game button: its window hides and lets its controller go.
        popup.isHidden = true
        popup.rootViewController = nil
        RunLoop.main.run(until: Date().addingTimeInterval(0.7))
        XCTAssertTrue(Games.isOpen)
        XCTAssertFalse(game.isClosed)
        XCTAssertFalse(window.isHidden)
        XCTAssertTrue(game.presentingViewController === window.rootViewController)

        tapCross(of: game)
        waitUntil("game_close heard") { recorder.types.contains("game_close") }
        XCTAssertEqual(recorder.types, ["game_open", "game_close"])
        XCTAssertNil(game.gameWindow)
        XCTAssertTrue(window.isHidden)
        XCTAssertFalse(PersonalizationGames.isOnScreen)
        try settleWebKit(of: game)
    }

    // MARK: - On the screen: popups v3 wait for the game

    /// Times the games said they have left the screen, while `body` runs.
    private func countLeavings(_ body: (_ left: () -> Int) throws -> Void) rethrows {
        var left = 0
        let observer = NotificationCenter.default.addObserver(forName: .personalizationGameLeftScreen, object: nil, queue: nil) { _ in
            left += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        try body { left }
    }

    func test_a_game_is_on_the_screen_from_its_opening_until_it_has_left_and_then_says_so_once() {
        presentLeavingOnRequest()
        countLeavings { left in
            XCTAssertFalse(PersonalizationGames.isOnScreen)
            Games.open("first", sdk: sdk)
            XCTAssertTrue(PersonalizationGames.isOnScreen, "opening: no popup takes the screen meanwhile")
            waitPresented(1)
            Games.open("second", sdk: sdk)
            drainIdentityQueue()
            dismissals.first?()
            XCTAssertEqual(presented.count, 2)
            XCTAssertEqual(left(), 0, "the first game gave the screen to the second one")
            Games.close()
            XCTAssertFalse(Games.isOpen)
            XCTAssertTrue(PersonalizationGames.isOnScreen, "still leaving the screen")
            XCTAssertEqual(left(), 0)
            dismissals.forEach { $0() }
            XCTAssertFalse(PersonalizationGames.isOnScreen)
            XCTAssertEqual(left(), 1)
        }
    }

    func test_a_game_that_does_not_open_leaves_the_screen_to_popups() {
        var completion: ((UIViewController?) -> Void)?
        PersonalizationGames.awaitPresenter = { _, reply in completion = reply }
        countLeavings { left in
            Games.open("no_presenter", sdk: sdk)
            drainIdentityQueue()
            XCTAssertTrue(PersonalizationGames.isOnScreen)
            completion?(nil)
            XCTAssertFalse(PersonalizationGames.isOnScreen)
            XCTAssertEqual(left(), 1)
            Games.open("cancelled", sdk: sdk)
            Games.close()
            XCTAssertFalse(PersonalizationGames.isOnScreen)
            XCTAssertEqual(left(), 2)
            drainIdentityQueue()
            Games.close()
            XCTAssertEqual(left(), 2, "nothing was on the screen")
        }
    }

    /// Waits until no game is on the screen any more.
    private func waitOffTheScreen(file: StaticString = #filePath, line: UInt = #line) {
        waitUntil("off the screen", file: file, line: line) { !PersonalizationGames.isOnScreen }
    }

    func test_a_game_that_gets_no_device_id_in_time_is_not_opened_and_leaves_the_screen_to_popups() {
        PersonalizationGames.deviceIdTimeout = 0.3
        let recorder = listen(.game)
        var closed = 0
        // The SDK is initializing: its request queue does not let the identity stage start at all.
        requests.isSuspended = true
        countLeavings { left in
            Games.open("no_did", sdk: sdk) { closed += 1 }
            XCTAssertTrue(PersonalizationGames.isOnScreen, "opening")
            waitOffTheScreen()
            XCTAssertEqual(left(), 1, "the held popups come")
            XCTAssertEqual(closed, 1)
            requests.isSuspended = false
            drainIdentityQueue()
            XCTAssertTrue(presented.isEmpty, "the device id that comes later opens nothing")
            XCTAssertFalse(Games.isOpen)
            XCTAssertTrue(recorder.types.isEmpty)
            XCTAssertEqual(closed, 1)
            XCTAssertEqual(left(), 1)
        }
    }

    func test_a_game_is_not_opened_without_a_device_id() {
        PersonalizationGames.deviceIdTimeout = 0.3
        sdk.deviceId = ""
        var closed = 0
        countLeavings { left in
            Games.open("no_did", sdk: sdk) { closed += 1 }
            waitOffTheScreen()
            drainIdentityQueue()
            XCTAssertEqual(left(), 1)
            XCTAssertEqual(closed, 1)
            XCTAssertTrue(presented.isEmpty, "not with an empty did")
        }
    }

    func test_a_device_id_that_comes_in_time_opens_the_game_and_the_limit_does_not_close_it() throws {
        // The limit leaves a loaded machine room to start the identity stage before it.
        let limit: TimeInterval = 2
        PersonalizationGames.deviceIdTimeout = limit
        sdk.deviceId = ""
        var closed = 0
        let opened = Date()
        Games.open("late_did", sdk: sdk) { closed += 1 }
        // The did comes while the identity stage waits for it, as when the SDK's `/init` answers.
        waitUntil("the identity stage waiting") { requests.operations.contains { $0.isExecuting } }
        sdk.deviceId = "late-device-id"
        waitPresented(1)
        XCTAssertEqual(query(try XCTUnwrap(presented.first?.game).url)["did"], "late-device-id")
        // The limit passes with the game on the screen.
        RunLoop.main.run(until: opened.addingTimeInterval(limit + 0.5))
        XCTAssertTrue(Games.isOpen)
        XCTAssertEqual(closed, 0)
    }

    // MARK: - The "Game" button of a story slide

    private func storySlide(_ elements: [[String: Any]], v3: Bool = true) throws -> PersonalizationStorySlide {
        try XCTUnwrap(PersonalizationStorySlide(json: ["id": "11", "type": "image", "background": "https://cdn.test/1.jpg", "elements": elements], v3: v3))
    }

    func test_a_game_button_of_the_feed() throws {
        let game = try storySlide([["type": "button", "title": "Play", "action": "game", "game_code": "spring_wheel", "link": "https://shop.test/game"]])
        XCTAssertEqual(game.buttons.first?.action, .game)
        XCTAssertEqual(game.buttons.first?.gameCode, "spring_wheel")
        XCTAssertEqual(game.buttons.first?.link, "https://shop.test/game", "the fallback link stays")
        let noCode = try storySlide([["type": "button", "title": "Play", "action": "game", "link": "https://shop.test/game"]])
        XCTAssertEqual(noCode.buttons.first?.action, .link)
        let link = try storySlide([["type": "button", "title": "Go", "link": "https://shop.test"]])
        XCTAssertEqual(link.buttons.first?.action, .link, "link by default")
        let old = try storySlide([["type": "button", "title": "Play", "action": "game", "game_code": "spring_wheel"]], v3: false)
        XCTAssertEqual(old.buttons.first?.action, .link, "the old feed has no games")
    }

    func test_a_game_button_pauses_the_player_opens_the_game_and_the_player_goes_on() throws {
        let slide = try storySlide([["type": "button", "title": "Play", "action": "game", "game_code": "spring_wheel", "link": "https://shop.test/game"]])
        let story = PersonalizationStory(id: "40", name: "Spring", slides: [slide])
        let recorder = listen(.stories)
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        var opened: [URL] = []
        session.openURL = { opened.append($0) }
        var games: [(code: String, storyId: String, apiHost: String?, onClose: () -> Void)] = []
        session.openGame = { code, _, storyId, apiHost, _, onClose in
            games.append((code, storyId, apiHost, onClose))
            return true
        }
        let viewer = session.makeViewer(stories: [story], startIndex: 0)
        let button = try XCTUnwrap(slide.buttons.first)
        session.buttonTapped(story, slide, button, in: viewer)
        XCTAssertEqual(games.map(\.code), ["spring_wheel"])
        XCTAssertEqual(games.first?.storyId, "40", "source_id — the campaign")
        XCTAssertEqual(games.first?.apiHost, "app.test", "the host of the feed")
        XCTAssertTrue(viewer.state.pauses.contains(.game))
        XCTAssertFalse(viewer.state.isClosing, "the player stays under the game")
        XCTAssertTrue(opened.isEmpty, "the fallback link is not opened")
        XCTAssertEqual(recorder.types, ["click"])
        XCTAssertEqual(recorder.events.first?.params["url"] as? String, "https://shop.test/game")
        games.first?.onClose()
        XCTAssertFalse(viewer.state.pauses.contains(.game), "the player goes on")
    }

    func test_a_game_button_that_opens_no_game_works_as_its_link() throws {
        let slide = try storySlide([["type": "button", "title": "Play", "action": "game", "game_code": "spring_wheel", "link": "https://shop.test/game"]])
        let story = PersonalizationStory(id: "40", name: "Spring", slides: [slide])
        let recorder = listen(.stories)
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        var opened: [URL] = []
        session.openURL = { opened.append($0) }
        session.openGame = { _, _, _, _, _, _ in false }
        session.buttonTapped(story, slide, try XCTUnwrap(slide.buttons.first), in: nil)
        XCTAssertEqual(opened.map(\.absoluteString), ["https://shop.test/game"])
        XCTAssertEqual(recorder.types, ["click"], "one click for one tap")
        XCTAssertEqual(stub.sentEvents(), ["click"])
    }

    // MARK: - The "Game" button of a popup

    private final class Container: PopupV3Container {
        var toastHost: UIView? { nil }
        private(set) var closes: [Bool] = []
        private(set) var games = 0
        func close(sendingEvent: Bool) { closes.append(sendingEvent) }
        func linkFollowed() {}
        func gameOpened() { games += 1 }
        func relayout() {}
        func reveal(_ view: UIView) {}
    }

    private func tapButton(_ style: [String: Any], actions: PopupV3SDKActions) throws {
        let element = PopupV3Element(id: "b1", type: "button", style: style)
        let context = PopupV3RenderContext(runtime: [:], texts: .current, screenSize: CGSize(width: 390, height: 844), actions: actions)
        let view = try XCTUnwrap(PopupV3Elements.button(element, context))
        func control(in view: UIView) -> UIControl? {
            if let control = view as? UIControl { return control }
            return view.subviews.lazy.compactMap(control(in:)).first
        }
        // The targets of `touchUpInside` directly: `sendActions` needs a window on the newer systems.
        let button = try XCTUnwrap(control(in: view))
        let targets = button.allTargets.compactMap { $0 as? PopupV3ControlTarget }
        XCTAssertFalse(targets.isEmpty)
        targets.forEach { $0.fire() }
    }

    func test_a_game_button_of_a_popup_opens_the_game_and_closes_the_popup() throws {
        let spec = PopupV3ButtonSpec(PopupV3Element(id: "b1", type: "button", style: ["buttonAction": "game", "gameCode": "spring_wheel", "linkHref": "https://shop.test/game"]),
                                     texts: .current)
        XCTAssertEqual(spec.action, .game)
        XCTAssertEqual(spec.gameCode, "spring_wheel")
        XCTAssertEqual(spec.href, "https://shop.test/game")

        var events: [String] = []
        var links: [URL] = []
        let actions = PopupV3SDKActions(sdk: sdk, appHost: "app.test", linkHandler: { links.append($0); return true }, popupId: 512) { event, _ in
            events.append(event)
        }
        var games: [(code: String, popupId: Int, appHost: String)] = []
        actions.presentGame = { code, _, popupId, appHost in
            games.append((code, popupId, appHost))
            return true
        }
        let container = Container()
        actions.controller = container
        try tapButton(["buttonAction": "game", "gameCode": "spring_wheel", "linkHref": "https://shop.test/game"], actions: actions)
        XCTAssertEqual(events, ["click"])
        XCTAssertEqual(games.map(\.code), ["spring_wheel"])
        XCTAssertEqual(games.first?.popupId, 512, "source_id — the popup")
        XCTAssertEqual(games.first?.appHost, "app.test")
        XCTAssertEqual(container.games, 1, "the popup closes as on the web")
        XCTAssertTrue(links.isEmpty)
    }

    func test_a_popup_window_closes_with_close_after_its_game_and_a_banner_stays() throws {
        let window = try XCTUnwrap(PopupsTestDesigns.popup(1))
        var events: [String] = []
        let presentation = PopupV3Presentation(popup: window, design: PopupV3Design(json: window.design), runtime: [:],
                                               onEvent: { event, _ in events.append(event) }, onClose: {})
        let actions = PopupV3SDKActions(sdk: sdk, appHost: "app.test", linkHandler: nil, popupId: 1, onEvent: presentation.onEvent)
        let controller = PopupV3ViewController(presentation: presentation, actions: actions, hostStatusBar: nil)
        controller.gameOpened()
        XCTAssertTrue(controller.isClosing)
        XCTAssertEqual(events, ["close"])
        let banner = try XCTUnwrap(PopupsTestDesigns.banner(2))
        let page = PopupV3BannerPage(popup: banner, design: PopupV3Design(json: banner.design, layout: .inline), runtime: [:],
                                     actions: actions, screenSize: CGSize(width: 390, height: 844))
        page.gameOpened()
        XCTAssertFalse(page.isClosed, "a banner of a group stays on the screen")
    }

    func test_a_game_button_without_a_game_follows_its_link() throws {
        var links: [URL] = []
        let actions = PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: { links.append($0); return true }, popupId: 512) { _, _ in }
        var games = 0
        actions.presentGame = { _, _, _, _ in games += 1; return true }
        let container = Container()
        actions.controller = container
        try tapButton(["buttonAction": "game", "gameCode": "spring_wheel", "linkHref": "https://shop.test/game"], actions: actions)
        XCTAssertEqual(games, 0, "no SDK to open it with")
        XCTAssertEqual(links.map(\.absoluteString), ["https://shop.test/game?recommended_by=popup&recommended_code=512"])
        XCTAssertEqual(container.games, 0)
    }
}
