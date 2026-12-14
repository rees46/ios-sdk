//
//  StoriesV3LinkCampaignsTests.swift
//  REES46CoreTests
//
//  DEV-4942: link campaigns of API v3 — `campaign_types=link` in the feed request, `type` and the
//  links of a campaign, a tap on the preview follows `link_ios` (else `link`) after `preview_click`,
//  `view` and `click` with the slide `{id}_0` (`link_open` to the listener), a campaign without a
//  link is not shown, the player skips link campaigns.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3LinkCampaignsTests: XCTestCase {

    private var stub: StoriesV3Stub!
    private var sdk: StoriesFakeSDK!
    private var window: UIWindow?

    override func setUp() {
        super.setUp()
        stub = StoriesV3Stub()
        sdk = StoriesFakeSDK(shopId: "stories-links-\(UUID().uuidString)")
    }

    override func tearDown() {
        stub.restore()
        window?.isHidden = true
        window = nil
        sdk = nil
        super.tearDown()
    }

    private static let feed = #"""
    {"status":"success","payload":{"id":1,"stories":[
      {"id":1,"type":"default","slides":[{"id":11,"type":"image","background":"https://cdn.test/1.jpg"}]},
      {"id":42,"type":"link","name":"Tariffs","slides":[],"link":"https://shop.test/tariffs","link_ios":"t2app://tariff/1","link_android":""},
      {"id":43,"type":"link","slides":[],"link":"https://shop.test/site","link_ios":"","link_android":"app://x"},
      {"id":44,"type":"link","slides":[],"link":"","link_ios":"","link_android":"app://only"},
      {"id":2,"type":"product","slides":[{"id":"2_0","type":"","elements":[{"type":"product","item":{"id":"p","name":"P","price":"1"}}]}]}
    ]}}
    """#

    final class Delegate: StoriesCommunicationProtocol {
        var asked: [String] = []
        var allow = true
        func receiveIosLink(text: String) {}
        func receiveSelectedProductData(products: StoriesElement) {}
        func receiveSelectedCarouselProductData(products: StoriesProduct) {}
        func receiveSelectedPromocodeProductData(promoCodeSlide: StoriesPromoCodeElement) {}
        func shouldOpenLinkBySdk(url: String) -> Bool {
            asked.append(url)
            return allow
        }
    }

    // MARK: - Feed

    func test_the_feed_asks_for_link_campaigns_and_the_other_requests_do_not() throws {
        let api = StoriesApiV3(domain: "app.test")
        let identity = StoriesApiV3.Identity(shopId: "s", did: "d", sid: "i", segment: "", stream: "ios", testMode: false)
        let feed = try XCTUnwrap(api.feedURL(code: "block", identity: identity))
        let items = URLComponents(url: feed, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "campaign_types" }?.value, "link")
        XCTAssertEqual(items.first { $0.name == "shop_id" }?.value, "s")
        let story = try XCTUnwrap(api.storyURL(StoriesShareLink(code: "block", storyId: "1"), identity: identity))
        XCTAssertFalse(story.absoluteString.contains("campaign_types"))
    }

    func test_the_type_and_the_ios_link_of_a_campaign() throws {
        let stories = PersonalizationStory.list(json: try XCTUnwrap(json(Self.feed)["payload"] as? [String: Any]), v3: true)
        XCTAssertEqual(stories.map(\.id), ["1", "42", "43", "2"], "a link campaign without a link for iOS is not shown")
        XCTAssertEqual(stories.map(\.type), [.default, .link, .link, .product])
        XCTAssertEqual(stories[1].link, "t2app://tariff/1", "the iOS deeplink first")
        XCTAssertEqual(stories[2].link, "https://shop.test/site", "without it — the site link")
        XCTAssertNil(stories[0].link, "other types keep no links")
        XCTAssertTrue(stories[1].isLink)
        XCTAssertEqual(PersonalizationStory(id: "9", name: "", slides: []).type, .default, "no field — default")
    }

    // MARK: - Tap on the preview

    func test_a_tap_on_a_link_campaign_sends_the_events_and_follows_the_link_without_the_player() throws {
        stub.answers["block"] = Self.feed
        let host = UIViewController()
        let screen = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        screen.rootViewController = host
        screen.isHidden = false
        window = screen
        let recorder = StoriesEventRecorder()
        sdk.addEventListener(recorder, source: .stories)
        let delegate = Delegate()
        delegate.allow = false  // the host routes it: the system does not open the test scheme
        let widget = loadedWidget(sdk)
        widget.hostViewController = host
        widget.communicationDelegate = delegate
        XCTAssertEqual(widget.bar.items[1].state, .default, "not viewed yet")

        widget.open(at: 1)

        XCTAssertNil(host.presentedViewController, "no player")
        XCTAssertEqual(delegate.asked, ["t2app://tariff/1"], "the link goes the way of a slide button")
        XCTAssertEqual(recorder.types, ["link_open"], "one event for the listeners")
        XCTAssertEqual(recorder.events.first?.slideId, "42_0")
        XCTAssertEqual(recorder.events.first?.params["url"] as? String, "t2app://tariff/1")
        let bodies = stub.sent()
        XCTAssertEqual(bodies.compactMap { $0["event"] as? String }.sorted(), ["click", "preview_click", "view"])
        XCTAssertTrue(bodies.allSatisfy { $0["slide_id"] as? String == "42_0" && $0["story_id"] as? Int == 42 })
        XCTAssertEqual(widget.bar.items[1].state, .viewed, "viewed at once")
    }

    func test_the_session_opens_the_link_unless_the_delegate_refuses() {
        var story = PersonalizationStory(id: "42", name: "L", slides: [])
        story.type = .link
        story.link = "t2app://x"
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        var opened: [URL] = []
        session.openURL = { opened.append($0) }
        session.followLink(story)
        XCTAssertEqual(opened, [URL(string: "t2app://x")!])
        let delegate = Delegate()
        delegate.allow = false
        session.delegate = delegate
        session.followLink(story)
        XCTAssertEqual(opened.count, 1, "the host opens it itself")
        XCTAssertTrue(session.progress.isViewed(story))
    }

    // MARK: - Player

    func test_the_player_skips_link_campaigns() throws {
        let stories = PersonalizationStory.list(json: try XCTUnwrap(json(Self.feed)["payload"] as? [String: Any]), v3: true)
        let viewer = PersonalizationStoriesViewController(stories: stories, startIndex: 1)
        XCTAssertEqual(viewer.stories.map(\.id), ["1", "2"], "moving, neighbours and the start never meet a link campaign")
        XCTAssertEqual(viewer.currentIndex, 1, "a link campaign asked to start — the next one the player shows")
        XCTAssertEqual(PersonalizationStoriesViewController(stories: stories, startIndex: 0).currentIndex, 0)
    }

    func test_show_of_a_feed_of_link_campaigns_only_shows_nothing() throws {
        stub.answers["block"] = #"{"status":"success","payload":{"id":1,"stories":[{"id":42,"type":"link","slides":[],"link":"https://shop.test"}]}}"#
        let host = UIViewController()
        let screen = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        screen.rootViewController = host
        screen.isHidden = false
        window = screen
        let closed = expectation(description: "onClose")
        PersonalizationStories.show(code: "block", sdk: sdk, apiV3Domain: "app.test", from: host, onError: { _ in XCTFail("loaded") }, onClose: { closed.fulfill() })
        wait(for: [closed], timeout: 5)
        XCTAssertNil(host.presentedViewController)
    }
}
