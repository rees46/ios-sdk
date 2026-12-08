//
//  StoriesV3EventsTests.swift
//  REES46CoreTests
//
//  DEV-4921: the stories events of API v3 — `preview_click`, `complete`, `close`, `view_time`
//  (`duration` ms, `progress` %), `like` / `dislike` / `unlike`, `favorite` / `unfavorite` — to the
//  server and to the listener of SDK events (DEV-4950); `reaction` and `favorite` of a campaign and
//  the `settings` of the feed in the model.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3EventsTests: XCTestCase {

    private var savedTransport: ((URLRequest, @escaping (Data?, URLResponse?, Error?) -> Void) -> Void)!
    private var shopId = ""
    private var sdk: StoriesFakeSDK!
    private var window: UIWindow?
    private let lock = NSLock()
    private var posted: [[String: Any]] = []
    private var feed = Data()

    override func setUp() {
        super.setUp()
        savedTransport = StoriesApiV3.transport
        posted = []
        feed = Data(#"{"status":"success","payload":{"id":1,"stories":[]}}"#.utf8)
        StoriesApiV3.transport = { [unowned self] request, completion in
            let ok = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)
            if request.httpMethod == "POST" {
                let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                self.lock.lock()
                self.posted.append(body)
                self.lock.unlock()
                completion(Data("{}".utf8), ok, nil)
            } else {
                completion(self.feed, ok, nil)
            }
        }
        shopId = "stories-events-\(UUID().uuidString)"
        sdk = StoriesFakeSDK(shopId: shopId)
    }

    override func tearDown() {
        _ = StoriesApiV3.eventsInFlight.wait(timeout: .now() + 2)
        StoriesApiV3.transport = savedTransport
        window?.isHidden = true
        window = nil
        sdk = nil
        super.tearDown()
    }

    /// What reached the server, once the events in flight are answered.
    private func sent() -> [[String: Any]] {
        _ = StoriesApiV3.eventsInFlight.wait(timeout: .now() + 2)
        lock.lock()
        defer { lock.unlock() }
        return posted
    }

    /// Events on the wire, sorted: they go out on the SDK's queue, so their order there is not
    /// fixed (the listener gets them in order).
    private func sentEvents() -> [String] {
        sent().compactMap { $0["event"] as? String }.sorted()
    }

    final class Recorder: PersonalizationEventListener {
        private(set) var events: [PersonalizationEvent] = []
        func personalizationSDK(didEmit event: PersonalizationEvent) { events.append(event) }
        var types: [String] { events.map(\.type) }
    }

    private func slides(_ ids: [String]) -> [PersonalizationStorySlide] {
        ids.map { PersonalizationStorySlide(id: $0, kind: .image) }
    }

    // MARK: - Model

    func test_the_campaign_carries_the_reaction_and_the_favorite_of_the_feed() throws {
        let json = """
        {"stories":[
          {"id":1,"reaction":"like","favorite":true,"slides":[{"id":10,"type":"image","background":"https://cdn.test/1.jpg"}]},
          {"id":2,"reaction":"dislike","favorite":false,"slides":[{"id":20,"type":"image","background":"https://cdn.test/2.jpg"}]},
          {"id":3,"reaction":null,"slides":[{"id":30,"type":"image","background":"https://cdn.test/3.jpg"}]},
          {"id":4,"reaction":"love","favorite":"1","slides":[{"id":40,"type":"image","background":"https://cdn.test/4.jpg"}]}
        ]}
        """
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let stories = PersonalizationStory.list(json: object, v3: true)
        XCTAssertEqual(stories.map(\.reaction), [.like, .dislike, nil, nil], "an unknown reaction is none")
        XCTAssertEqual(stories.map(\.favorite), [true, false, false, true])
        let plain = PersonalizationStory(id: "5", name: "S", slides: [])
        XCTAssertNil(plain.reaction)
        XCTAssertFalse(plain.favorite)
    }

    func test_the_settings_of_the_feed() {
        let settings = PersonalizationStoriesSettings(payload: [
            "settings": [
                "like_button": "visible", "dislike_button": "hidden", "save_button": "visible",
                "action_color": "#ff0000", "close_swipe": "down", "slow_network_video": "video", "viewed_order": "end"
            ],
            "saved_count": 3
        ])
        XCTAssertTrue(settings.likeButton)
        XCTAssertFalse(settings.dislikeButton)
        XCTAssertTrue(settings.saveButton)
        XCTAssertEqual(settings.actionColor, PersonalizationStoryColors.parse(css: "#ff0000"))
        XCTAssertNotNil(settings.actionColor)
        XCTAssertEqual(settings.closeSwipe, .down)
        XCTAssertEqual(settings.slowNetworkVideo, .video)
        XCTAssertEqual(settings.viewedOrder, .end)
        XCTAssertEqual(settings.savedCount, 3)
    }

    func test_settings_without_keys_or_with_unknown_values_are_the_defaults_of_the_contract() {
        XCTAssertEqual(PersonalizationStoriesSettings(payload: [:]), PersonalizationStoriesSettings())
        let odd = PersonalizationStoriesSettings(payload: [
            "settings": ["like_button": "shown", "close_swipe": "left", "slow_network_video": 1, "viewed_order": NSNull()],
            "saved_count": "-2"
        ])
        XCTAssertEqual(odd, PersonalizationStoriesSettings())
        XCTAssertEqual(odd.closeSwipe, .any)
        XCTAssertEqual(odd.slowNetworkVideo, .poster)
        XCTAssertEqual(odd.viewedOrder, .keep)
        XCTAssertEqual(PersonalizationStoriesSettings(payload: ["saved_count": "2"]).savedCount, 2)
        XCTAssertEqual(PersonalizationStoriesSettings(payload: ["saved_count": Double.infinity]).savedCount, 0)
    }

    func test_the_widget_keeps_the_settings_of_its_v3_feed() {
        feed = Data(#"{"status":"success","payload":{"id":1,"saved_count":1,"settings":{"save_button":"visible"},"stories":[{"id":5,"slides":[{"id":11,"type":"image","background":"https://cdn.test/1.jpg"}]}]}}"#.utf8)
        let widget = PersonalizationStories(code: "block", apiV3Domain: "app.test")
        let loaded = expectation(description: "loaded")
        widget.onLoaded = { _ in loaded.fulfill() }
        widget.attach(sdk)
        wait(for: [loaded], timeout: 5)
        XCTAssertEqual(widget.settings?.saveButton, true)
        XCTAssertEqual(widget.settings?.savedCount, 1)
    }

    // MARK: - view_time timer (fake clock)

    func test_the_timer_sends_the_left_slide_with_its_time_and_progress() {
        var clock: TimeInterval = 100
        var sentTimes: [(String, Int, Int)] = []
        let timer = StoriesViewTimer(now: { clock }) { _, slide, duration, progress in sentTimes.append((slide.id, duration, progress)) }
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["1", "2"]))
        var progress = 0.0
        timer.start(story, story.slides[0]) { progress }
        clock += 2.4567
        progress = 49.6
        timer.start(story, story.slides[1]) { 12 }
        XCTAssertEqual(sentTimes.map(\.0), ["1"])
        XCTAssertEqual(sentTimes.first?.1, 2457, "milliseconds, rounded")
        XCTAssertEqual(sentTimes.first?.2, 50, "percent, rounded")
        clock += 1
        timer.stop()
        timer.stop()
        XCTAssertEqual(sentTimes.map(\.0), ["1", "2"], "stop sends once")
        timer.finish()
        XCTAssertEqual(sentTimes.count, 2, "nothing is timed after stop")
    }

    func test_the_timer_keeps_the_values_the_server_accepts() {
        var clock: TimeInterval = 0
        var sentTimes: [(Int, Int)] = []
        let timer = StoriesViewTimer(now: { clock }) { _, _, duration, progress in sentTimes.append((duration, progress)) }
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["1"]))
        timer.start(story, story.slides[0]) { 140 }
        clock += 2 * 3600
        timer.finish()
        timer.start(story, story.slides[0]) { -3 }
        clock -= 5
        timer.finish()
        timer.start(story, story.slides[0]) { .nan }
        timer.finish()
        XCTAssertEqual(sentTimes.map(\.0), [3_600_000, 0, 0])
        XCTAssertEqual(sentTimes.map(\.1), [100, 0, 0])
    }

    func test_the_background_sends_the_slide_at_once_and_the_return_times_it_again() {
        var clock: TimeInterval = 0
        var sentTimes: [Int] = []
        let timer = StoriesViewTimer(now: { clock }) { _, _, duration, _ in sentTimes.append(duration) }
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["1"]))
        timer.start(story, story.slides[0]) { 30 }
        clock += 1
        timer.suspend()
        XCTAssertEqual(sentTimes, [1000], "sent without waiting for the return")
        clock += 60
        timer.resume()
        clock += 0.5
        timer.stop()
        XCTAssertEqual(sentTimes, [1000, 500], "the time in the background is not counted")
        timer.resume()
        timer.suspend()
        XCTAssertEqual(sentTimes.count, 2, "after stop the return times nothing")
    }

    // MARK: - Session events

    func test_opening_a_campaign_sends_preview_click_from_its_first_slide_and_view_time_on_leaving() throws {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .stories)
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11", "12"]))
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        _ = session.makeViewer(stories: [story], startIndex: 0)
        session.slideShown(story, story.slides[1])
        session.slideShown(story, story.slides[0])

        XCTAssertEqual(recorder.types, ["campaign_open", "slide_view", "slide_time", "slide_view"])
        XCTAssertEqual(recorder.events[0].slideId, "12", "the slide the campaign opened on")
        let time = recorder.events[2]
        XCTAssertEqual(time.slideId, "12", "the slide that was left")
        XCTAssertNotNil(time.params["duration"] as? Int)
        XCTAssertEqual(time.params["progress"] as? Int, 0)

        let bodies = sent()
        XCTAssertEqual(bodies.compactMap { $0["event"] as? String }.sorted(), ["preview_click", "view", "view", "view_time"])
        let viewTime = try XCTUnwrap(bodies.first { $0["event"] as? String == "view_time" })
        XCTAssertNotNil(viewTime["duration"] as? Int, "required, else 400")
        XCTAssertEqual(viewTime["progress"] as? Int, 0)
        XCTAssertEqual(viewTime["slide_id"] as? String, "12")
        XCTAssertEqual(viewTime["story_id"] as? Int, 5)
        XCTAssertEqual(viewTime["shop_id"] as? String, shopId)
    }

    func test_a_share_link_sends_no_preview_click() {
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        _ = session.makeViewer(stories: [story], startIndex: 0, link: StoriesShareLink(code: "block", storyId: "5", slideId: "11"))
        session.slideShown(story, story.slides[0])
        session.sharedOpened(story, story.slides[0])
        XCTAssertEqual(sentEvents(), ["shared_open", "view"])
    }

    func test_the_old_api_passes_the_new_events_to_the_listener_only() {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .stories)
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        let session = StoriesSession(sdk: sdk, code: "block")
        let viewer = session.makeViewer(stories: [story], startIndex: 0)
        session.slideShown(story, story.slides[0])
        viewer.onStoryComplete?(story)
        viewer.onDismiss?(story, story.slides[0])
        XCTAssertEqual(recorder.types, ["campaign_open", "slide_view", "campaign_complete", "close"], "no slide_time without API v3, as in the web")
        XCTAssertEqual(sentEvents(), [], "the old API knows none of them")
    }

    func test_the_background_sends_view_time_at_once() {
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        _ = session.makeViewer(stories: [story], startIndex: 0)
        session.slideShown(story, story.slides[0])
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertEqual(sentEvents(), ["preview_click", "view", "view_time"], "sorted")
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        session.viewTimer?.stop()
        XCTAssertEqual(sentEvents(), ["preview_click", "view", "view_time", "view_time"], "timed again after the return")
    }

    private func showViewer(_ viewer: PersonalizationStoriesViewController) throws -> PersonalizationStoryPageViewController {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        window.rootViewController = viewer
        window.isHidden = false
        self.window = window
        let page = try XCTUnwrap(viewer.pager.viewControllers?.first as? PersonalizationStoryPageViewController)
        viewer.settle(on: page)
        viewer.hasAppeared = true
        return page
    }

    func test_the_viewer_sends_complete_at_the_end_of_the_last_slide_and_close_with_the_slide_on_screen() throws {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .stories)
        let stories = [
            PersonalizationStory(id: "1", name: "A", slides: slides(["11", "12"])),
            PersonalizationStory(id: "2", name: "B", slides: slides(["21"]))
        ]
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        let viewer = session.makeViewer(stories: stories, startIndex: 0)
        _ = try showViewer(viewer)
        viewer.apply(viewer.state.next())
        XCTAssertFalse(recorder.types.contains("campaign_complete"), "not the last slide yet")
        viewer.apply(viewer.state.next())
        XCTAssertEqual(recorder.types.filter { $0 == "campaign_complete" }.count, 1)
        let complete = try XCTUnwrap(recorder.events.first { $0.type == "campaign_complete" })
        XCTAssertEqual(complete.campaignId, "1")
        XCTAssertEqual(complete.slideId, "12", "the last slide")

        viewer.close()
        let close = try XCTUnwrap(recorder.events.last)
        XCTAssertEqual(close.type, "close")
        XCTAssertNotNil(close.slideId, "the slide on screen")
        let beforeClose = recorder.events[recorder.events.count - 2]
        XCTAssertEqual(beforeClose.type, "slide_time", "the time of the slide on screen goes before close")
        viewer.close()
        XCTAssertEqual(recorder.types.filter { $0 == "close" }.count, 1, "closed once")
        XCTAssertTrue(sentEvents().contains("complete"))
        XCTAssertTrue(sentEvents().contains("close"))
    }

    func test_a_swipe_to_the_next_campaign_is_not_complete() throws {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .stories)
        let stories = [
            PersonalizationStory(id: "1", name: "A", slides: slides(["11"])),
            PersonalizationStory(id: "2", name: "B", slides: slides(["21"]))
        ]
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        let viewer = session.makeViewer(stories: stories, startIndex: 0)
        let first = try showViewer(viewer)
        viewer.pageViewController(viewer.pager, didFinishAnimating: true, previousViewControllers: [first], transitionCompleted: true)
        XCTAssertFalse(recorder.types.contains("campaign_complete"))
    }

    // MARK: - Reactions and favorites

    func test_reactions_and_favorites_send_their_events() {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .stories)
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        session.setReaction(.like, story, story.slides[0])
        session.setReaction(.dislike, story, story.slides[0])
        session.setReaction(nil, story, story.slides[0])
        session.setFavorite(true, story, story.slides[0])
        session.setFavorite(false, story, story.slides[0])
        let expected = ["like", "dislike", "unlike", "favorite", "unfavorite"]
        XCTAssertEqual(recorder.types, expected)
        XCTAssertEqual(sentEvents(), expected.sorted())
        XCTAssertTrue(sent().allSatisfy { $0["slide_id"] as? String == "11" })
    }

    func test_the_widget_sets_the_reaction_and_the_favorite_of_a_campaign() throws {
        feed = Data(#"{"status":"success","payload":{"id":1,"stories":[{"id":5,"start_position":1,"reaction":"dislike","slides":[{"id":11,"type":"image","background":"https://cdn.test/1.jpg"},{"id":12,"type":"image","background":"https://cdn.test/2.jpg"}]}]}}"#.utf8)
        let widget = PersonalizationStories(code: "block", apiV3Domain: "app.test")
        let loaded = expectation(description: "loaded")
        widget.onLoaded = { _ in loaded.fulfill() }
        widget.attach(sdk)
        wait(for: [loaded], timeout: 5)
        XCTAssertEqual(widget.stories.first?.reaction, .dislike)

        widget.setReaction(.like, storyId: "5")
        widget.setFavorite(true, storyId: "5", slideId: "11")
        widget.setReaction(.like, storyId: "404")
        XCTAssertEqual(widget.stories.first?.reaction, .like)
        XCTAssertEqual(widget.stories.first?.favorite, true)

        // The events go out on the SDK's queue: their order on the wire is not fixed.
        let bodies = sent()
        XCTAssertEqual(bodies.compactMap { $0["event"] as? String }.sorted(), ["favorite", "like"], "an unknown campaign sends nothing")
        XCTAssertEqual(bodies.first { $0["event"] as? String == "like" }?["slide_id"] as? String, "12", "without a viewer: the start slide of the campaign")
        XCTAssertEqual(bodies.first { $0["event"] as? String == "favorite" }?["slide_id"] as? String, "11", "the given slide")
    }

    func test_the_viewer_keeps_the_new_state_of_the_campaign() {
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        let viewer = PersonalizationStoriesViewController(stories: [story])
        viewer.updateStory("5") { $0.reaction = .like; $0.favorite = true }
        XCTAssertEqual(viewer.stories.first?.reaction, .like)
        XCTAssertEqual(viewer.stories.first?.favorite, true)
        XCTAssertNil(viewer.currentSlide(ofStory: "5"), "nothing on screen")
    }
}
