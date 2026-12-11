//
//  StoriesV3FeedTests.swift
//  REES46CoreTests
//
//  DEV-4960, point 4: `show(code:)` of an empty v3 feed ends with `onError` and opens nothing, and
//  the onboarding scenario — a block with the rule "Slide of stories viewed — No" shown again right
//  after its last slide — gets a feed built after the server took the `view`: the GET waits for the
//  events in flight.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3FeedTests: XCTestCase {

    private var savedTransport: ((URLRequest, @escaping (Data?, URLResponse?, Error?) -> Void) -> Void)!
    private var savedWait: TimeInterval = 0
    private var window: UIWindow?

    override func setUp() {
        super.setUp()
        savedTransport = StoriesApiV3.transport
        savedWait = StoriesApiV3.eventsWait
    }

    override func tearDown() {
        // The events sent by the test reach the stub, not the network.
        StoriesApiV3.waitForEvents(timeout: 2)
        StoriesApiV3.transport = savedTransport
        StoriesApiV3.eventsWait = savedWait
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    private func response(_ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://app.test/")!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    private static let emptyFeed = Data(#"{"status":"success","payload":{"id":7,"settings":{},"stories":[]}}"#.utf8)

    private func hostOnScreen() -> UIViewController {
        let host = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        return host
    }

    func test_show_of_an_empty_v3_feed_ends_with_onError_and_opens_nothing() {
        StoriesApiV3.transport = { _, completion in completion(Self.emptyFeed, self.response(200), nil) }
        let host = hostOnScreen()
        let failed = expectation(description: "onError")
        PersonalizationStories.show(
            code: "onboarding",
            sdk: StoriesFakeSDK(shopId: "shop"),
            apiV3Domain: "app.test",
            from: host,
            onError: { _ in failed.fulfill() },
            onClose: { XCTFail("an empty feed shows nothing, so there is nothing to close") }
        )
        wait(for: [failed], timeout: 5)
        XCTAssertNil(host.presentedViewController)
    }

    /// Records the requests; the events wait for `release` before their answer.
    private final class Server {
        private let lock = NSLock()
        private var requests: [URLRequest] = []
        private var heldEvents: [() -> Void] = []

        func handle(_ request: URLRequest, _ completion: @escaping (Data?, URLResponse?, Error?) -> Void, feed: Data, ok: HTTPURLResponse) {
            lock.lock()
            requests.append(request)
            let isEvent = request.httpMethod == "POST"
            if isEvent { heldEvents.append { completion(Data("{}".utf8), ok, nil) } }
            lock.unlock()
            if !isEvent { completion(feed, ok, nil) }
        }

        var paths: [String] {
            lock.lock()
            defer { lock.unlock() }
            return requests.map { ($0.httpMethod ?? "GET") + " " + ($0.url?.path ?? "") }
        }

        func release() {
            lock.lock()
            let held = heldEvents
            heldEvents = []
            lock.unlock()
            held.forEach { $0() }
        }
    }

    func test_the_feed_waits_for_the_view_of_the_last_slide() {
        let server = Server()
        let ok = response(200)
        StoriesApiV3.transport = { request, completion in server.handle(request, completion, feed: Self.emptyFeed, ok: ok) }
        let sdk = StoriesFakeSDK(shopId: "shop")
        let session = StoriesSession(sdk: sdk, code: "onboarding", v3Domain: "app.test")
        let slide = PersonalizationStorySlide(id: "11", kind: .image)
        session.slideShown(PersonalizationStory(id: "5", name: "S", slides: [slide]), slide)

        let loaded = expectation(description: "feed")
        StoriesBlockLoader.load(sdk: sdk, code: "onboarding", v3Domain: "app.test") { result in
            XCTAssertEqual((try? result.get())?.count, 0, "the rule hides the viewed campaign")
            loaded.fulfill()
        }
        let pending = expectation(description: "the feed is held while the view is in flight")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            XCTAssertFalse(server.paths.isEmpty)
            XCTAssertEqual(Set(server.paths), ["POST /api/v3/storefront/stories/onboarding/events"], "no GET yet")
            server.release()
            pending.fulfill()
        }
        wait(for: [pending, loaded], timeout: 5, enforceOrder: true)
        XCTAssertEqual(server.paths.last, "GET /api/v3/storefront/stories/onboarding")
    }

    func test_an_event_without_an_answer_holds_the_feed_no_longer_than_the_wait() {
        let server = Server()
        let ok = response(200)
        StoriesApiV3.transport = { request, completion in server.handle(request, completion, feed: Self.emptyFeed, ok: ok) }
        StoriesApiV3.eventsWait = 0.3
        let sdk = StoriesFakeSDK(shopId: "shop")
        let session = StoriesSession(sdk: sdk, code: "b", v3Domain: "app.test")
        let slide = PersonalizationStorySlide(id: "11", kind: .image)
        session.slideShown(PersonalizationStory(id: "5", name: "S", slides: [slide]), slide)
        let loaded = expectation(description: "feed")
        StoriesBlockLoader.load(sdk: sdk, code: "b", v3Domain: "app.test") { _ in loaded.fulfill() }
        wait(for: [loaded], timeout: 5)
        server.release()
    }

    func test_events_of_another_block_or_shop_do_not_hold_the_feed() {
        let server = Server()
        let ok = response(200)
        StoriesApiV3.transport = { request, completion in server.handle(request, completion, feed: Self.emptyFeed, ok: ok) }
        StoriesApiV3.eventsWait = 10
        let shop = "feed-\(UUID().uuidString)"
        let sdk = StoriesFakeSDK(shopId: shop)
        let slide = PersonalizationStorySlide(id: "11", kind: .image)
        let story = PersonalizationStory(id: "5", name: "S", slides: [slide])
        // Unanswered: a view of another block of the shop and a view of the same block of another shop.
        StoriesSession(sdk: sdk, code: "other", v3Domain: "app.test").slideShown(story, slide)
        StoriesSession(sdk: StoriesFakeSDK(shopId: shop + "-other"), code: "onboarding", v3Domain: "app.test").slideShown(story, slide)
        let started = Date()
        let loaded = expectation(description: "feed")
        StoriesBlockLoader.load(sdk: sdk, code: "onboarding", v3Domain: "app.test") { _ in loaded.fulfill() }
        wait(for: [loaded], timeout: 5)
        XCTAssertLessThan(Date().timeIntervalSince(started), 3, "no wait for the events of others: they are held for good")
        server.release()
    }
}
