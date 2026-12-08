//
//  SdkEventsTests.swift
//  REES46CoreTests
//
//  DEV-4950: the listener of SDK events for an external analytics — the format of `sdk-events.ts`
//  of the web SDK, the subscription by source, a repeated subscription, the main thread, and the
//  events of stories, poll answers and popups v3.
//

import XCTest
import UIKit
@testable import REES46

final class SdkEventsTests: XCTestCase {

    private var savedTransport: ((URLRequest, @escaping (Data?, URLResponse?, Error?) -> Void) -> Void)!
    /// Every test has its own shop: the listeners of a shop outlive the instance.
    private var shopId = ""
    private var sdk: StoriesFakeSDK!

    override func setUp() {
        super.setUp()
        savedTransport = StoriesApiV3.transport
        // No network: the v3 events are answered at once.
        StoriesApiV3.transport = { request, completion in
            completion(Data("{}".utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil), nil)
        }
        shopId = "events-\(UUID().uuidString)"
        sdk = StoriesFakeSDK(shopId: shopId)
    }

    override func tearDown() {
        // The events sent by the test reach the stub, not the network.
        _ = StoriesApiV3.eventsInFlight.wait(timeout: .now() + 2)
        StoriesApiV3.transport = savedTransport
        sdk = nil
        super.tearDown()
    }

    final class Recorder: PersonalizationEventListener {
        private(set) var events: [PersonalizationEvent] = []
        private(set) var onMain = true
        var onEvent: ((PersonalizationEvent) -> Void)?

        func personalizationSDK(didEmit event: PersonalizationEvent) {
            onMain = onMain && Thread.isMainThread
            events.append(event)
            onEvent?(event)
        }

        var types: [String] { events.map(\.type) }
    }

    // MARK: - Format

    func test_an_event_in_the_format_of_the_web() throws {
        let event = PersonalizationEvent(
            source: .stories, type: "slide_time", blockId: "a1b2c3", campaignId: "5", slideId: "39_0",
            params: ["duration": 1500, "progress": 42, "url": "", "product_id": NSNull(), "comment": String?.none as Any]
        )
        XCTAssertEqual(event.params.count, 2, "empty values are not passed")
        let json = event.json
        XCTAssertEqual(json["source"] as? String, "stories")
        XCTAssertEqual(json["type"] as? String, "slide_time")
        XCTAssertEqual(json["block_id"] as? String, "a1b2c3")
        XCTAssertEqual(json["campaign_id"] as? Int, 5, "a numeric id is a number, as in the feed")
        XCTAssertEqual(json["slide_id"] as? String, "39_0", "a virtual slide stays a string")
        XCTAssertEqual((json["params"] as? [String: Any])?["duration"] as? Int, 1500)
        XCTAssertTrue(JSONSerialization.isValidJSONObject(json))

        let popup = PersonalizationEvent(source: .popup, type: "show", campaignId: "512").json
        XCTAssertTrue(popup["block_id"] is NSNull)
        XCTAssertTrue(popup["slide_id"] is NSNull)
        XCTAssertEqual(popup["campaign_id"] as? Int, 512)
        XCTAssertEqual(PersonalizationEventSource.allCases.map(\.rawValue), ["stories", "popup", "game"])
    }

    func test_the_public_types_of_stories_events_are_the_ones_of_the_web() {
        XCTAssertEqual(SdkEvents.storiesType("preview_click"), "campaign_open")
        XCTAssertEqual(SdkEvents.storiesType("view"), "slide_view")
        XCTAssertEqual(SdkEvents.storiesType("view_time"), "slide_time")
        XCTAssertEqual(SdkEvents.storiesType("complete"), "campaign_complete")
        for same in ["click", "close", "like", "dislike", "unlike", "favorite", "unfavorite", "share", "shared_open", "widget_answer"] {
            XCTAssertEqual(SdkEvents.storiesType(same), same)
        }
    }

    func test_the_listener_gets_a_copy_of_the_arrays() {
        var ids = [1, 2]
        let event = PersonalizationEvent(source: .stories, type: "widget_answer", params: ["option_ids": ids])
        ids.append(3)
        XCTAssertEqual(event.params["option_ids"] as? [Int], [1, 2])
    }

    // MARK: - Subscription

    func test_a_listener_gets_the_events_of_its_source_on_the_main_thread() {
        let stories = Recorder(), any = Recorder()
        sdk.addEventListener(stories, source: .stories)
        sdk.addEventListener(any)
        let delivered = expectation(description: "delivered")
        any.onEvent = { if $0.type == "show" { delivered.fulfill() } }
        DispatchQueue.global().async { [sdk] in
            sdk?.sdkEvents.emitStories("view", code: "b", storyId: "5", slideId: "1")
            sdk?.sdkEvents.emitPopup("show", popupId: 512, channel: nil)
        }
        wait(for: [delivered], timeout: 2)
        XCTAssertEqual(stories.types, ["slide_view"])
        XCTAssertEqual(any.types, ["slide_view", "show"])
        XCTAssertTrue(stories.onMain && any.onMain)
    }

    func test_the_same_listener_on_the_same_source_is_added_once() {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .popup)
        sdk.addEventListener(recorder, source: .popup)
        sdk.addEventListener(recorder, source: .stories)
        sdk.sdkEvents.emitPopup("click", popupId: 1, channel: nil)
        XCTAssertEqual(recorder.types, ["click"], "on the main thread at once, once")

        sdk.removeEventListener(recorder, source: .popup)
        sdk.sdkEvents.emitPopup("close", popupId: 1, channel: nil)
        sdk.sdkEvents.emitStories("share", code: "b", storyId: "5", slideId: "1")
        XCTAssertEqual(recorder.types, ["click", "share"], "the stories subscription stays")

        sdk.removeEventListener(recorder)
        sdk.sdkEvents.emitStories("share", code: "b", storyId: "5", slideId: "1")
        XCTAssertEqual(recorder.types, ["click", "share"], "without a source every subscription goes")
        XCTAssertTrue(sdk.sdkEvents.isEmpty)
    }

    func test_setEventListener_keeps_one_closure_per_source() {
        var first: [String] = [], second: [String] = []
        sdk.setEventListener(source: .popup) { first.append($0.type) }
        let subscription = sdk.setEventListener(source: .popup) { second.append($0.type) }
        sdk.sdkEvents.emitPopup("show", popupId: 1, channel: nil)
        XCTAssertEqual(first, [], "replaced")
        XCTAssertEqual(second, ["show"])

        subscription.cancel()
        sdk.sdkEvents.emitPopup("close", popupId: 1, channel: nil)
        XCTAssertEqual(second, ["show"])

        let stale = sdk.setEventListener { first.append($0.type) }
        sdk.setEventListener { second.append($0.type) }
        stale.cancel()
        sdk.sdkEvents.emitPopup("click", popupId: 1, channel: nil)
        XCTAssertEqual(second, ["show", "click"], "a stale subscription does not remove its replacement")
        sdk.setEventListener(nil)
        XCTAssertTrue(sdk.sdkEvents.isEmpty)
    }

    func test_a_listener_removed_by_another_one_in_its_callback_is_not_called() {
        let first = Recorder(), second = Recorder()
        first.onEvent = { [sdk] _ in
            sdk?.removeEventListener(second)
            sdk?.removeEventListener(first)
        }
        sdk.addEventListener(first)
        sdk.addEventListener(second)
        sdk.sdkEvents.emitPopup("show", popupId: 1, channel: nil)
        sdk.sdkEvents.emitPopup("close", popupId: 1, channel: nil)
        XCTAssertEqual(first.types, ["show"])
        XCTAssertEqual(second.types, [])
    }

    func test_listeners_are_of_the_shop_and_wait_for_no_init() {
        let recorder = Recorder()
        let early = StoriesFakeSDK(shopId: shopId)
        early.deviceId = ""
        early.addEventListener(recorder, source: .stories)
        sdk.sdkEvents.emitStories("view", code: "b", storyId: "5", slideId: "1")
        XCTAssertEqual(recorder.types, ["slide_view"], "an instance of the same shop, not initialized yet")
        StoriesFakeSDK(shopId: "other-\(UUID().uuidString)").sdkEvents.emitStories("view", code: "b", storyId: "5", slideId: "1")
        XCTAssertEqual(recorder.types, ["slide_view"], "another shop's events are not passed")
    }

    // MARK: - Stories

    private let story = PersonalizationStory(id: "5", name: "S", slides: [PersonalizationStorySlide(id: "11", kind: .image)])

    func test_stories_events_go_to_the_listener_with_the_block_and_the_slide() {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .stories)
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        session.openURL = { _ in }
        let slide = story.slides[0]
        session.slideShown(story, slide)
        session.track(.share, story, slide)
        session.sharedOpened(story, slide)
        let offer = PersonalizationStorySlide.Offer(id: "p1", name: "Pool", price: "10", link: "https://shop.test/p1")
        session.productTapped(story, slide, offer, in: nil)
        session.buttonTapped(story, slide, PersonalizationStorySlide.Button(title: "Go", link: "https://shop.test/go"), in: nil)
        session.headerTapped(story, slide, PersonalizationStorySlide.Header(title: "H"), in: nil)

        XCTAssertEqual(recorder.types, ["campaign_open", "slide_view", "share", "shared_open", "click", "click", "click"])
        let view = recorder.events[1]
        XCTAssertEqual(view.source, .stories)
        XCTAssertEqual(view.blockId, "block")
        XCTAssertEqual(view.campaignId, "5")
        XCTAssertEqual(view.slideId, "11")
        XCTAssertTrue(view.params.isEmpty)
        XCTAssertEqual(recorder.events[4].params["url"] as? String, "https://shop.test/p1")
        XCTAssertEqual(recorder.events[4].params["product_id"] as? String, "p1")
        XCTAssertEqual(recorder.events[5].params["url"] as? String, "https://shop.test/go")
        XCTAssertNil(recorder.events[5].params["product_id"])
        XCTAssertTrue(recorder.events[6].params.isEmpty, "a header without a link")
    }

    func test_the_old_api_passes_its_events_to_the_listener_too() {
        let recorder = Recorder()
        sdk.addEventListener(recorder)
        let session = StoriesSession(sdk: sdk, code: "block")
        session.slideShown(story, story.slides[0])
        XCTAssertEqual(recorder.types, ["campaign_open", "slide_view"], "the events are about the visitor, not the server")
    }

    // MARK: - Poll answers

    private struct Transport: PersonalizationStoryPollTransport {
        let fails: Bool
        func answerMiniPoll(code: String, body: [String: Any], completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void) {
            completion(fails ? .failure(SdkError.decodeError) : .success(PersonalizationStoryPoll.Reply()))
        }
        func review(kind: PersonalizationStoryPoll.Scale, body: [String: Any], completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void) {
            completion(fails ? .failure(SdkError.decodeError) : .success(PersonalizationStoryPoll.Reply()))
        }
    }

    func test_an_answer_accepted_by_the_server_is_a_widget_answer() throws {
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .stories)
        let viewer = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test").makeViewer(stories: [story], startIndex: 0)
        let transport = try XCTUnwrap(viewer.pollTransport as? StoriesPollAnswerEvents)
        let wrapped = StoriesPollAnswerEvents(base: Transport(fails: false), onAnswer: transport.onAnswer)
        let source: [String: Any] = ["source_type": "stories", "source_id": "5", "source_item_id": "11"]

        wrapped.answerMiniPoll(code: "mp1", body: source.merging(["option_ids": [3, 4]]) { $1 }) { _ in }
        wrapped.review(kind: .csat, body: source.merging(["campaign": "c1", "rate": 4, "comment": "ok", "channel": "stories"]) { $1 }) { _ in }
        wrapped.review(kind: .nps, body: source.merging(["category": "n1", "rate": 9]) { $1 }) { _ in }
        StoriesPollAnswerEvents(base: Transport(fails: true), onAnswer: transport.onAnswer)
            .answerMiniPoll(code: "mp1", body: source.merging(["text": "hi"]) { $1 }) { _ in }

        XCTAssertEqual(recorder.types, ["widget_answer", "widget_answer", "widget_answer"], "a failed answer is not passed")
        let mini = recorder.events[0]
        XCTAssertEqual(mini.blockId, "block")
        XCTAssertEqual(mini.campaignId, "5")
        XCTAssertEqual(mini.slideId, "11")
        XCTAssertEqual(mini.params["widget_type"] as? String, "mini_poll")
        XCTAssertEqual(mini.params["widget_code"] as? String, "mp1")
        XCTAssertEqual(mini.params["option_ids"] as? [Int], [3, 4])
        XCTAssertNil(mini.params["text"])
        let csat = recorder.events[1].params
        XCTAssertEqual(csat["widget_type"] as? String, "csat")
        XCTAssertEqual(csat["widget_code"] as? String, "c1")
        XCTAssertEqual(csat["rate"] as? Int, 4)
        XCTAssertEqual(csat["comment"] as? String, "ok")
        XCTAssertNil(csat["channel"])
        XCTAssertEqual(recorder.events[2].params["widget_code"] as? String, "n1", "NPS answers by its category")
    }

    // MARK: - Popups v3

    private final class Backend: PopupsV3Backend {
        var popup: PopupV3?
        private(set) var events: [String] = []
        func fetchList(testMode: Bool, debug: Bool, completion: @escaping (PopupsV3ListResult) -> Void) { completion(.failure) }
        func fetchPopup(id: Int, testMode: Bool, completion: @escaping (PopupV3?) -> Void) { completion(popup) }
        func sendEvent(popupId: Int, event: String, channel: String?) { events.append(event) }
        func fetchPromoCode(listId: String, completion: @escaping (String?) -> Void) { completion(nil) }
    }

    private final class Presenter: PopupsV3Presenting {
        var presentation: PopupV3Presentation?
        func isOpen(_ id: Int) -> Bool { presentation?.popup.id == id }
        func canOpen(_ popup: PopupV3) -> (ok: Bool, reason: String?) { (true, nil) }
        func present(_ presentation: PopupV3Presentation, completion: @escaping (Bool) -> Void) {
            self.presentation = presentation
            completion(true)
        }
    }

    private final class Clock: PopupsV3Clock {
        private struct Timer: PopupsV3Timer { func cancel() {} }
        var now = Date()
        func schedule(after delay: TimeInterval, _ block: @escaping () -> Void) -> PopupsV3Timer { Timer() }
    }

    func test_every_event_of_a_popup_goes_to_the_server_and_to_the_listener() throws {
        let backend = Backend(), presenter = Presenter()
        backend.popup = PopupV3(json: ["id": 512, "layout": "modal", "trigger_type": "manual", "design": ["elements": [["id": "t", "type": "text"]]]])
        let suite = "sdk-events-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let frequency = PopupsV3Frequency(defaults: UserDefaults(suiteName: suite) ?? .standard, now: Date.init, sid: { "S" }, testMode: { false })
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: Clock(), frequency: frequency, sid: { "S" })
        let events = sdk.sdkEvents
        engine.onEvent = { id, event, channel in events.emitPopup(event, popupId: id, channel: channel) }
        let recorder = Recorder()
        sdk.addEventListener(recorder, source: .popup)

        engine.enabled = true
        engine.show(id: 512)
        let presentation = try XCTUnwrap(presenter.presentation)
        presentation.onEvent("click", nil)
        presentation.onEvent("subscribe", "email")
        presentation.onEvent("submit", nil)
        presentation.onEvent("close", nil)

        XCTAssertEqual(backend.events, ["show", "click", "subscribe", "submit", "close"])
        XCTAssertEqual(recorder.types, backend.events)
        XCTAssertTrue(recorder.events.allSatisfy { $0.source == .popup && $0.campaignId == "512" && $0.blockId == nil && $0.slideId == nil })
        XCTAssertEqual(recorder.events[2].params["channel"] as? String, "email")
        XCTAssertTrue(recorder.events[1].params.isEmpty, "the channel only at subscribe")
    }
}
