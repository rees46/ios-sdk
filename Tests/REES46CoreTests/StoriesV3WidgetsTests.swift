//
//  StoriesV3WidgetsTests.swift
//  REES46CoreTests
//
//  DEV-4962: the interactive widgets of a slide (`widget`, `widgets.md`): the element of the feed,
//  the registry of renderers by `widget_type` and the vote, the answer API (`widget_answers`, `409`
//  with the previous answer), the pause of the slide, the answers kept until the feed is reloaded,
//  `goToSlide` of the player (delays, empty jumped slides, "back" to the widget) and `widget_answer`.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3WidgetsTests: XCTestCase {

    /// Answers by hand: the requests are kept until the test completes them.
    private final class Transport: StoryWidgetTransport {
        private(set) var requests: [(storyId: String, slideId: String, widgetId: String, body: [String: Any])] = []
        private var completions: [(Result<PersonalizationStoryWidget.Reply, Error>) -> Void] = []

        func answer(storyId: String, slideId: String, widgetId: String, body: [String: Any],
                    completion: @escaping (Result<PersonalizationStoryWidget.Reply, Error>) -> Void) {
            requests.append((storyId, slideId, widgetId, body))
            completions.append(completion)
        }

        func complete(_ result: Result<PersonalizationStoryWidget.Reply, Error>) {
            guard !completions.isEmpty else { return XCTFail("no request") }
            completions.removeFirst()(result)
        }
    }

    /// Delayed actions under the control of the test.
    private final class FakeClock {
        private(set) var delays: [TimeInterval] = []
        private var pending: [(action: () -> Void, cancelled: Bool)] = []

        var schedule: StoriesVideoStartWatch.Schedule {
            { [unowned self] delay, action in
                self.delays.append(delay)
                self.pending.append((action, false))
                let index = self.pending.count - 1
                return { [weak self] in self?.pending[index].cancelled = true }
            }
        }

        func fire() {
            for index in pending.indices where !pending[index].cancelled {
                pending[index].cancelled = true
                pending[index].action()
            }
        }
    }

    private var sdk: StoriesFakeSDK!
    private var window: UIWindow?
    private var transport: Transport!
    private var clock: FakeClock!

    override func setUp() {
        super.setUp()
        sdk = StoriesFakeSDK(shopId: "stories-widgets-\(UUID().uuidString)")
        transport = Transport()
        clock = FakeClock()
    }

    override func tearDown() {
        window?.isHidden = true
        window = nil
        sdk = nil
        super.tearDown()
    }

    private static let vote: [String: Any] = [
        "type": "widget", "widget_type": "vote", "uniqid": "w1", "frame": ["x": 4, "y": 40, "w": 92],
        "question": "Coffee or tea?", "allow_reanswer": false, "show_results": true,
        "options": [["id": "a", "label": "Coffee", "goto_slide_id": 13], ["id": "b", "label": "Tea"]],
        "range": NSNull(), "labels": ["reanswer": "Again"], "settings": [:], "answer": NSNull(), "results": NSNull()
    ]

    private func slideJSON(_ id: Int, widget: [String: Any]? = vote, layout: Any = 2) -> [String: Any] {
        var json: [String: Any] = ["id": id, "type": "image", "background": "https://cdn.test/\(id).jpg", "layout": layout]
        json["elements"] = widget.map { [$0] } ?? []
        return json
    }

    private func story(_ widget: [String: Any] = vote) throws -> PersonalizationStory {
        try XCTUnwrap(PersonalizationStory(json: [
            "id": 5, "slides": [slideJSON(11, widget: nil), slideJSON(12, widget: widget), slideJSON(13, widget: nil), slideJSON(14, widget: nil)]
        ], v3: true))
    }

    private func widget(_ fields: [String: Any] = [:]) throws -> PersonalizationStoryWidget {
        try XCTUnwrap(try story(Self.vote.merging(fields) { $1 }).slides[1].widgets.first)
    }

    private func controller(_ widget: PersonalizationStoryWidget, store: StoryWidgetAnswers = StoryWidgetAnswers()) -> StoryWidgetController {
        StoryWidgetController(
            widget: widget, storyId: "5", slideId: "12", texts: StoryPollTexts(host: .init(), labels: .init(reanswer: widget.labels["reanswer"])),
            transport: transport, store: store
        )
    }

    private func card(_ widget: PersonalizationStoryWidget, store: StoryWidgetAnswers = StoryWidgetAnswers()) throws -> PersonalizationStoryWidgetView {
        PersonalizationStoryWidgetView(controller: controller(widget, store: store), renderer: try XCTUnwrap(StoryWidgetRenderers.renderer(for: widget)))
    }

    private func reply(_ ids: [String], results: Bool = false, goto: String? = nil, widgetScore: Double? = nil) -> PersonalizationStoryWidget.Reply {
        PersonalizationStoryWidget.Reply(
            answer: .init(optionIds: ids, score: 1),
            score: 1,
            widgetScore: widgetScore,
            results: results ? .init(total: 4, options: [.init(id: "a", count: 3, percent: 75), .init(id: "b", count: 1, percent: 25)]) : nil,
            gotoSlideId: goto
        )
    }

    // MARK: - The feed

    func test_the_widget_element_of_the_feed() throws {
        let widget = try widget(["answer": ["option_ids": ["b"], "score": 2], "results": ["total": 10, "options": [["id": "b", "count": 7, "percent": 70]]],
                                 "range": ["min": 1, "max": 5, "step": 1], "animation": "fade"])
        XCTAssertEqual(widget.type, "vote")
        XCTAssertEqual(widget.id, "w1")
        XCTAssertEqual(widget.frame, .init(x: 4, y: 40, w: 92), "the height follows the content")
        XCTAssertEqual(widget.question, "Coffee or tea?")
        XCTAssertFalse(widget.allowReanswer)
        XCTAssertTrue(widget.showResults)
        XCTAssertEqual(widget.options, [.init(id: "a", label: "Coffee", gotoSlideId: "13"), .init(id: "b", label: "Tea")])
        XCTAssertEqual(widget.range, .init(min: 1, max: 5, step: 1))
        XCTAssertEqual(widget.labels, ["reanswer": "Again"])
        XCTAssertEqual(widget.answer, .init(optionIds: ["b"], score: 2))
        XCTAssertEqual(widget.results?.percent(of: "b"), 70)
        XCTAssertEqual(widget.results?.options.first?.count, 7)
        XCTAssertEqual(widget.animation?.kind, .fade)
        XCTAssertEqual(try story().slides[1].layers, [.widget(0)])
    }

    func test_a_widget_exists_only_in_the_free_layout_of_the_v3_feed() throws {
        let vertical = try XCTUnwrap(PersonalizationStorySlide(json: slideJSON(1, layout: NSNull()), v3: true))
        XCTAssertTrue(vertical.widgets.isEmpty)
        XCTAssertTrue(try XCTUnwrap(PersonalizationStorySlide(json: slideJSON(1), v3: false)).widgets.isEmpty)
        var frameless = Self.vote
        frameless["frame"] = nil
        XCTAssertTrue(try XCTUnwrap(PersonalizationStorySlide(json: slideJSON(1, widget: frameless), v3: true)).widgets.isEmpty)
        var anonymous = Self.vote
        anonymous["uniqid"] = nil
        XCTAssertTrue(try XCTUnwrap(PersonalizationStorySlide(json: slideJSON(1, widget: anonymous), v3: true)).widgets.isEmpty)
    }

    func test_the_score_of_the_campaign() throws {
        XCTAssertEqual(PersonalizationStory(json: ["id": 5, "widget_score": 7, "slides": [slideJSON(11)]], v3: true)?.widgetScore, 7)
        XCTAssertNil(try story().widgetScore)
    }

    // MARK: - Registry and vote

    func test_an_unknown_widget_type_is_not_drawn() throws {
        XCTAssertNil(StoryWidgetRenderers.renderer(for: try widget(["widget_type": "quiz"])))
        XCTAssertNil(StoryWidgetRenderers.renderer(for: try widget(["options": [["id": "a", "label": "One"]]])), "a vote needs two options")
        XCTAssertNotNil(StoryWidgetRenderers.renderer(for: try widget()))

        var quiz = Self.vote
        quiz["widget_type"] = "quiz"
        let viewer = PersonalizationStoriesViewController(stories: [try story(quiz)])
        viewer.widgetTransport = transport
        XCTAssertTrue(viewer.makeWidgetViews(story: viewer.stories[0], slide: viewer.stories[0].slides[1]).isEmpty)
        let known = PersonalizationStoriesViewController(stories: [try story()])
        XCTAssertTrue(known.makeWidgetViews(story: known.stories[0], slide: known.stories[0].slides[1]).isEmpty, "no transport — no widgets")
        known.widgetTransport = transport
        XCTAssertEqual(known.makeWidgetViews(story: known.stories[0], slide: known.stories[0].slides[1]).map(\.index), [0])
    }

    func test_the_vote_answers_by_a_tap_and_shows_the_choice_and_the_shares() throws {
        let card = try card(try widget())
        XCTAssertEqual(card.questionLabel?.text, "Coffee or tea?")
        XCTAssertEqual(card.optionRows.map(\.title.text), ["Coffee", "Tea"])
        XCTAssertTrue(card.optionRows.allSatisfy { $0.isUserInteractionEnabled && !$0.isSelected })

        tap(card.optionRows[1])
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(transport.requests[0].widgetId, "w1")
        XCTAssertEqual(transport.requests[0].storyId, "5")
        XCTAssertEqual(transport.requests[0].slideId, "12")
        XCTAssertEqual(transport.requests[0].body["option_ids"] as? [String], ["b"])
        XCTAssertTrue(card.optionRows[1].isSelected, "highlighted at once")
        XCTAssertFalse(card.optionRows[0].isEnabled, "one answer at a time")
        tap(card.optionRows[0])
        XCTAssertEqual(transport.requests.count, 1)

        transport.complete(.success(reply(["b"], results: true)))
        XCTAssertEqual(card.controller.mode, .answered)
        XCTAssertEqual(card.optionRows.map(\.isSelected), [false, true], "the chosen option is highlighted")
        XCTAssertEqual(card.optionRows.map(\.percent), [75, 25], "the shares with show_results")
        XCTAssertFalse(card.optionRows[0].isUserInteractionEnabled)
        XCTAssertNil(card.reanswerLink, "no reanswer without allow_reanswer")
    }

    func test_without_show_results_there_are_no_shares() throws {
        let card = try card(try widget(["show_results": false]))
        tap(card.optionRows[0])
        transport.complete(.success(reply(["a"], results: true)))
        XCTAssertEqual(card.optionRows.map(\.percent), [nil, nil])
        XCTAssertEqual(card.optionRows.map(\.isSelected), [true, false])
    }

    func test_answer_again_shows_the_form_with_the_previous_choice() throws {
        let card = try card(try widget(["allow_reanswer": true, "answer": ["option_ids": ["a"]]]))
        XCTAssertEqual(card.controller.mode, .answered, "the answer of the feed")
        let link = try XCTUnwrap(card.reanswerLink)
        XCTAssertEqual(link.title.text, "Again", "the label of the element")
        tap(link)
        XCTAssertEqual(card.controller.mode, .form)
        XCTAssertEqual(card.optionRows.map(\.isSelected), [true, false])
        tap(card.optionRows[1])
        XCTAssertEqual(transport.requests.last?.body["option_ids"] as? [String], ["b"])
    }

    func test_a_failed_answer_shows_the_error_and_the_previous_choice() throws {
        let card = try card(try widget())
        tap(card.optionRows[0])
        transport.complete(.failure(SdkError.decodeError))
        XCTAssertEqual(card.controller.mode, .form)
        XCTAssertFalse(card.errorLabel?.isHidden ?? true)
        XCTAssertEqual(card.optionRows.map(\.isSelected), [false, false])
        XCTAssertTrue(card.optionRows[0].isEnabled, "it may be sent again")
    }

    func test_the_previous_answer_of_409_is_shown_without_an_event() throws {
        let controller = controller(try widget())
        var answers: [(PersonalizationStoryWidget.Reply, Bool)] = []
        controller.onAnswer = { answers.append(($0, $1)) }
        controller.answer(optionIds: ["b"])
        transport.complete(.failure(StoryWidgetAnswerError.alreadyAnswered(reply(["a"]))))
        XCTAssertEqual(controller.mode, .answered)
        XCTAssertEqual(controller.answer?.optionIds, ["a"], "the answer the server keeps")
        XCTAssertEqual(answers.map(\.1), [false], "not a new answer")

        let blocked = self.controller(try widget())
        blocked.answer(optionIds: ["b"])
        transport.complete(.failure(StoryWidgetAnswerError.alreadyAnswered(PersonalizationStoryWidget.Reply())))
        XCTAssertEqual(blocked.mode, .form, "409 without an answer (a paused block) is an error")
        XCTAssertTrue(blocked.showsError)
    }

    func test_the_card_holds_the_slide_while_touched_and_sending() throws {
        let controller = controller(try widget())
        var holds: [Bool] = []
        controller.onHold = { holds.append($0) }
        controller.isPressed = true
        controller.answer(optionIds: ["a"])
        controller.isPressed = false
        XCTAssertEqual(holds, [true], "still held while the answer is sent")
        transport.complete(.success(reply(["a"])))
        XCTAssertEqual(holds, [true, false])
    }

    func test_the_answer_is_kept_until_the_feed_is_reloaded() throws {
        let progress = StoriesFeedProgress()
        let widget = try widget()
        let first = controller(widget, store: progress.widgetAnswers)
        first.answer(optionIds: ["a"])
        transport.complete(.success(reply(["a"], results: true, widgetScore: 3)))
        let again = controller(widget, store: progress.widgetAnswers)
        XCTAssertEqual(again.mode, .answered, "the slide shown again keeps the answer")
        XCTAssertEqual(again.results?.percent(of: "a"), 75)
        XCTAssertEqual(progress.widgetAnswers.scores["5"], 3)
        XCTAssertEqual(controller(widget, store: StoriesFeedProgress().widgetAnswers).mode, .form, "a reloaded feed has its own answers")
    }

    // MARK: - API

    func test_the_request_and_the_responses_of_the_api() throws {
        let saved = StoriesApiV3.transport
        defer { StoriesApiV3.transport = saved }
        var request: URLRequest?
        var status = 200
        var body = #"{"status":"success","payload":{"answer":{"option_ids":["a"],"score":1},"score":1,"widget_score":5,"results":{"total":2,"options":[{"id":"a","count":1,"percent":50}]},"goto_slide_id":13}}"#
        StoriesApiV3.transport = { sent, completion in
            request = sent
            completion(Data(body.utf8), HTTPURLResponse(url: sent.url!, statusCode: status, httpVersion: nil, headerFields: nil), nil)
        }
        let api = StoriesWidgetsApi(api: StoriesApiV3(domain: "app.test"), sdk: sdk, code: "block 1")
        func send() -> Result<PersonalizationStoryWidget.Reply, Error> {
            let done = expectation(description: "answer")
            var result: Result<PersonalizationStoryWidget.Reply, Error>?
            api.answer(storyId: "5", slideId: "12", widgetId: "w1", body: ["option_ids": ["a"]]) {
                result = $0
                done.fulfill()
            }
            wait(for: [done], timeout: 5)
            return result!
        }

        let success = try send().get()
        XCTAssertEqual(request?.url?.absoluteString, "https://app.test/api/v3/storefront/stories/block%201/widget_answers")
        XCTAssertEqual(request?.httpMethod, "POST")
        let fields = try XCTUnwrap(request?.httpBody.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(fields["shop_id"] as? String, sdk.shopId)
        XCTAssertEqual(fields["did"] as? String, sdk.deviceId)
        XCTAssertNotNil(fields["sid"])
        XCTAssertNotNil(fields["segment"])
        XCTAssertNotNil(fields["stream"])
        XCTAssertEqual(fields["story_id"] as? String, "5")
        XCTAssertEqual(fields["slide_id"] as? String, "12")
        XCTAssertEqual(fields["widget_id"] as? String, "w1")
        XCTAssertEqual(fields["option_ids"] as? [String], ["a"])
        XCTAssertEqual(success, PersonalizationStoryWidget.Reply(
            answer: .init(optionIds: ["a"], score: 1), score: 1, widgetScore: 5,
            results: .init(total: 2, options: [.init(id: "a", count: 1, percent: 50)]), gotoSlideId: "13"
        ))

        status = 409
        body = #"{"status":"fail","message":"Already answered","payload":{"answer":{"option_ids":["b"]},"score":0}}"#
        guard case .failure(StoryWidgetAnswerError.alreadyAnswered(let previous)) = send() else { return XCTFail("the previous answer") }
        XCTAssertEqual(previous.answer?.optionIds, ["b"])

        body = #"{"status":"fail","message":"Stories block is paused"}"#
        if case .failure(StoryWidgetAnswerError.alreadyAnswered) = send() { XCTFail("a paused block is an error") }
        status = 500
        XCTAssertThrowsError(try send().get())
    }

    // MARK: - Player

    private func viewer(_ story: PersonalizationStory) throws -> (PersonalizationStoriesViewController, PersonalizationStoryPageViewController) {
        let viewer = PersonalizationStoriesViewController(stories: [story])
        viewer.widgetTransport = transport
        viewer.schedule = clock.schedule
        viewer.startSlide = { _ in 1 }
        let page = try showViewer(viewer, keep: &window)
        return (viewer, page)
    }

    func test_go_to_slide_leaves_the_jumped_slides_empty_and_back_returns_to_the_widget() throws {
        let (viewer, page) = try viewer(try story())
        XCTAssertEqual(page.slideIndex, 1)
        XCTAssertFalse(viewer.goToSlide("99"), "no such slide")
        XCTAssertFalse(viewer.goToSlide("12"), "the shown slide")
        XCTAssertTrue(viewer.goToSlide("14"))
        XCTAssertEqual(page.slideIndex, 3)
        let progress = page.navigation.progress
        XCTAssertEqual((0..<4).map(progress.fraction(of:)), [1, 1, 0, 0], "the slide 13 is jumped over: empty")

        viewer.apply(viewer.state.previous())
        XCTAssertEqual(page.slideIndex, 1, "back to the slide of the widget, not to 13")
        XCTAssertEqual(viewer.state.jumps[0] ?? [], [])
        viewer.apply(viewer.state.previous())
        XCTAssertEqual(page.slideIndex, 0)
    }

    func test_an_answer_with_a_transition_opens_the_slide_after_the_delay() throws {
        let (viewer, page) = try viewer(try story())
        let card = try XCTUnwrap(page.slideView?.widgetViews.first)
        XCTAssertTrue(card.superview is PersonalizationStoryCanvasView)
        card.controller.answer(optionIds: ["a"])
        XCTAssertFalse(viewer.state.isRunning, "the slide waits for the answer")
        XCTAssertTrue(viewer.state.pauses.contains(.widget))
        transport.complete(.success(reply(["a"], results: true, goto: "13")))
        XCTAssertFalse(viewer.state.pauses.contains(.widget))
        XCTAssertEqual(clock.delays, [1.5], "the shares are shown longer")
        XCTAssertEqual(page.slideIndex, 1)
        clock.fire()
        XCTAssertEqual(page.slideIndex, 2)
    }

    func test_the_option_transition_without_the_shares_and_the_left_slide() throws {
        var noShares = Self.vote
        noShares["show_results"] = false
        let (viewer, page) = try viewer(try story(noShares))
        let card = try XCTUnwrap(page.slideView?.widgetViews.first)
        card.controller.answer(optionIds: ["a"])
        transport.complete(.success(reply(["a"])))
        XCTAssertEqual(clock.delays, [0.4], "the option's goto_slide_id without one from the server")
        viewer.apply(.showSlide(3))
        clock.fire()
        XCTAssertEqual(page.slideIndex, 3, "the visitor has left the slide: no transition")
    }

    func test_the_player_sends_widget_answer_only_for_a_new_answer() throws {
        let recorder = StoriesEventRecorder()
        sdk.addEventListener(recorder, source: .stories)
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        session.widgetTransport = transport
        let viewer = session.makeViewer(stories: [try story()], startIndex: 0)
        XCTAssertTrue(viewer.widgetAnswers === session.progress.widgetAnswers, "kept with the feed")
        viewer.startSlide = { _ in 1 }
        viewer.schedule = clock.schedule
        let page = try showViewer(viewer, keep: &window)
        let card = try XCTUnwrap(page.slideView?.widgetViews.first)

        card.controller.answer(optionIds: ["b"])
        transport.complete(.success(reply(["b"], widgetScore: 4)))
        let events = recorder.events.filter { $0.type == "widget_answer" }
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].campaignId, "5")
        XCTAssertEqual(events[0].slideId, "12")
        XCTAssertEqual(events[0].params["widget_type"] as? String, "vote")
        XCTAssertEqual(events[0].params["widget_id"] as? String, "w1")
        XCTAssertEqual(events[0].params["option_ids"] as? [String], ["b"])
        XCTAssertEqual(events[0].params["score"] as? Double, 1)
        XCTAssertEqual(viewer.stories[0].widgetScore, 4, "the score of the campaign")

        let other = session.makeViewer(stories: [try story()], startIndex: 0)
        other.widgetTransport = transport
        let controller = try XCTUnwrap(other.makeWidgetViews(story: other.stories[0], slide: other.stories[0].slides[1]).first?.view.controller)
        XCTAssertEqual(controller.mode, .answered, "the answer is kept for the feed")
    }

    func test_the_callbacks_of_a_slide_get_the_campaign_as_it_is_now() throws {
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        session.widgetTransport = transport
        let viewer = session.makeViewer(stories: [try story()], startIndex: 0)
        viewer.startSlide = { _ in 1 }
        viewer.schedule = clock.schedule
        let page = try showViewer(viewer, keep: &window)
        var answered: [PersonalizationStory] = []
        var copied: [PersonalizationStory] = []
        viewer.onWidgetAnswer = { story, _, _, _ in answered.append(story) }
        viewer.onPromoCopied = { story, _, _ in copied.append(story) }
        // Liked and saved after the slide was shown.
        viewer.updateStory("5") { story in
            story.reaction = .like
            story.favorite = true
        }
        try XCTUnwrap(page.slideView?.widgetViews.first).controller.answer(optionIds: ["b"])
        transport.complete(.success(reply(["b"], widgetScore: 4)))
        XCTAssertEqual(answered.map(\.reaction), [.like])
        XCTAssertEqual(answered.map(\.favorite), [true])
        XCTAssertEqual(answered.map(\.widgetScore), [4], "with the score of this answer")
        page.slideView?.onPromoCopied?("SALE")
        XCTAssertEqual(copied.map(\.reaction), [.like])
        XCTAssertEqual(copied.map(\.favorite), [true])
        XCTAssertEqual(copied.map(\.widgetScore), [4])
    }
}
