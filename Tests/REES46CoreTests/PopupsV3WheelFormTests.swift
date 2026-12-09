//
//  PopupsV3WheelFormTests.swift
//  REES46CoreTests
//
//  DEV-4972: the "Form first" wheel (`wheelRequireForm`) — the spin goes after the answer to the
//  `submit` / `subscribe` event of the popup (at most 3 s, `FORM_WAIT_TIMEOUT` of the JS SDK; a
//  failed event does not hold it), and 409 `form_required` shows the error text with the button
//  active and the "form sent" mark kept.
//

import XCTest
import UIKit
@testable import REES46

final class PopupsV3WheelFormTests: XCTestCase {

    private var clock: PopupsTestClock!
    private var requests: [(elementId: String, answer: (PopupV3WheelAnswer) -> Void)] = []
    private var session: PopupV3WheelSession!
    private var defaults: UserDefaults!
    private var suite = ""
    private var engines: [PopupsV3Engine] = []
    private var savedReduceMotion: (() -> Bool)!

    override func setUp() {
        super.setUp()
        clock = PopupsTestClock()
        requests = []
        session = PopupV3WheelSession(clock: clock) { [unowned self] elementId, answer in self.requests.append((elementId, answer)) }
        suite = "popups-v3-wheel-form-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        savedReduceMotion = PopupV3WheelView.reduceMotion
        PopupV3WheelView.reduceMotion = { true }
    }

    override func tearDown() {
        PopupV3WheelView.reduceMotion = savedReduceMotion
        engines = []
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private static let sectors: [[String: Any]] = [
        ["id": "a", "label": "10%", "prizeType": "text"],
        ["id": "b", "label": "Code", "prizeType": "promo"]
    ]

    private func spinNow() {
        session.spin("w1") { _ in }
    }

    // MARK: - Session

    func test_without_a_form_event_the_spin_goes_at_once() {
        XCTAssertNil(session.formEvent("click"))
        XCTAssertNil(session.formEvent("show"))
        XCTAssertFalse(session.formSubmitted)
        spinNow()
        XCTAssertEqual(requests.map(\.elementId), ["w1"])
    }

    func test_the_spin_waits_for_the_answer_to_the_form_event() throws {
        let answered = try XCTUnwrap(session.formEvent("submit"))
        XCTAssertTrue(session.formSubmitted)
        spinNow()
        clock.advance(to: 2.9)
        XCTAssertTrue(requests.isEmpty, "the form event is not answered yet")
        answered()
        XCTAssertEqual(requests.count, 1, "the spin goes right after the answer")
        clock.advance(to: 10)
        XCTAssertEqual(requests.count, 1, "once")
        answered()
        XCTAssertEqual(requests.count, 1)
    }

    func test_without_an_answer_in_3_s_the_spin_goes_anyway() throws {
        let answered = try XCTUnwrap(session.formEvent("subscribe"))
        spinNow()
        clock.advance(to: 2.999)
        XCTAssertTrue(requests.isEmpty)
        clock.advance(to: 3)
        XCTAssertEqual(requests.count, 1)
        answered()
        XCTAssertEqual(requests.count, 1, "the late answer does not spin again")
        spinNow()
        XCTAssertEqual(requests.count, 2, "the form event is answered: the next spin does not wait")
    }

    func test_the_spin_waits_for_the_last_form_event() throws {
        let subscribe = try XCTUnwrap(session.formEvent("subscribe"))
        let submit = try XCTUnwrap(session.formEvent("submit"))
        spinNow()
        subscribe()
        XCTAssertTrue(requests.isEmpty, "the email form sends subscribe and submit: the last one is waited")
        submit()
        XCTAssertEqual(requests.count, 1)
    }

    func test_a_closed_popup_does_not_spin_after_the_form_answer() throws {
        let answered = try XCTUnwrap(session.formEvent("submit"))
        spinNow()
        session.dispose()
        answered()
        clock.advance(to: 5)
        XCTAssertTrue(requests.isEmpty)
    }

    // MARK: - The form event on the wire

    /// The popup event goes through the transport answering `statuses` in turn.
    private func sendEvent(statuses: [Int], pausedFirst: Bool = false) -> (completions: Int, requests: Int) {
        let sdk = StoriesFakeSDK(shopId: "popups-wheel-form-\(UUID().uuidString)")
        let saved = StoriesApiV3.transport
        defer { StoriesApiV3.transport = saved }
        let lock = NSLock()
        var answers = statuses
        var sent = 0
        StoriesApiV3.transport = { request, completion in
            lock.lock()
            sent += 1
            let status = answers.isEmpty ? 200 : answers.removeFirst()
            lock.unlock()
            let url = request.url ?? URL(fileURLWithPath: "/")
            completion(Data("{}".utf8), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil), nil)
        }
        let api = PopupsV3API(sdk: sdk, appHost: { "app.test" }, apiHost: "https://api.test/")
        var completions = 0
        if pausedFirst {
            let paused = expectation(description: "429")
            api.sendEvent(popupId: 81, event: "show", channel: nil) { paused.fulfill() }
            wait(for: [paused], timeout: 5)
        }
        let done = expectation(description: "answered")
        api.sendEvent(popupId: 81, event: "submit", channel: nil) {
            XCTAssertTrue(Thread.isMainThread)
            completions += 1
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        lock.lock()
        defer { lock.unlock() }
        return (completions, sent)
    }

    func test_the_form_event_answers_on_success_and_on_failure() {
        XCTAssertEqual(sendEvent(statuses: [200]).completions, 1)
        let failed = sendEvent(statuses: [500, 503])
        XCTAssertEqual(failed.completions, 1, "after the retry")
        XCTAssertEqual(failed.requests, 2)
        XCTAssertEqual(sendEvent(statuses: [400]).completions, 1, "a failed event does not hold the spin")
        let paused = sendEvent(statuses: [429], pausedFirst: true)
        XCTAssertEqual(paused.completions, 1, "dropped while the events are paused, answered at once")
        XCTAssertEqual(paused.requests, 1)
    }

    // MARK: - 409 form_required

    func test_form_required_is_its_own_reason() {
        XCTAssertEqual(PopupsV3API.wheelResult(status: 409, json: ["status": "fail", "message": "form_required"], error: nil), .failure(.formRequired))
        XCTAssertEqual(PopupsV3API.wheelResult(status: 400, json: ["message": "form_required"], error: nil), .failure(.error))
    }

    func test_form_required_shows_the_error_and_keeps_the_button_and_the_mark() {
        var prizes: [String] = []
        session.formEvent("submit")?()
        let spec = PopupV3WheelSpec(PopupV3Element(id: "w1", type: "wheel", style: ["wheelSectors": Self.sectors, "wheelRequireForm": true]), texts: .en)
        let wheel = PopupV3WheelController(
            spec: spec, clock: clock,
            spin: { [unowned self] answer in self.session.spin("w1", completion: answer) },
            formSubmitted: { [unowned self] in self.session.formSubmitted },
            onPrize: { prize, _ in prizes.append(prize) }
        )
        XCTAssertEqual(wheel.press(), .spinning)
        requests.removeFirst().answer(.failure(.formRequired))
        XCTAssertEqual(wheel.state.phase, .idle, "the button is active")
        XCTAssertEqual(wheel.state.message, .init(kind: .error, text: PopupV3Texts.en.wheelError), "the common error text of the wheel")
        XCTAssertTrue(session.formSubmitted, "the form stays sent")
        XCTAssertEqual(wheel.press(), .spinning, "no form-first hint: the next press goes to the server")
        requests.removeFirst().answer(.spin(PopupV3WheelSpin(sectorIndex: 0, prize: "Gift", isRepeat: true)))
        XCTAssertEqual(wheel.state.phase, .done)
        XCTAssertEqual(prizes, ["Gift"], "one prize")
    }

    // MARK: - Engine

    private func design(requireForm: Bool) -> [String: Any] {
        ["rows": [["id": "r1", "columns": [100]]],
         "elements": [["id": "w1", "type": "wheel", "rowId": "r1", "partIndex": 0,
                       "style": ["wheelSectors": Self.sectors, "wheelRequireForm": requireForm]]]]
    }

    private func show(requireForm: Bool, backend: PopupsWheelBackend) throws -> (PopupV3Presentation, PopupV3WheelView, PopupV3SDKActions) {
        let presenter = PopupsTestPresenter()
        backend.list = .list(PopupsV3List(ttl: 300, popups: [try XCTUnwrap(PopupsTestDesigns.popup(81, ["design": design(requireForm: requireForm)]))]))
        let frequency = PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" }, testMode: { false })
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency, sid: { "SID-1" }, images: PopupsTestImages())
        engine.enabled = true
        engine.initFinished(flag: true)
        engines.append(engine)
        let shown = try XCTUnwrap(presenter.open[81])
        let actions = PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: nil, popupId: 81, onEvent: shown.onEvent)
        let context = PopupV3RenderContext(runtime: [:], texts: .en, screenSize: CGSize(width: 390, height: 844), clock: clock,
                                           wheels: shown.wheels, actions: actions)
        let view = try XCTUnwrap(PopupV3Elements.make(shown.design.rows[0].cells[0].elements[0], context: context) as? PopupV3WheelView)
        return (shown, view, actions)
    }

    func test_the_form_event_goes_before_the_spin() throws {
        let backend = PopupsWheelBackend()
        backend.answersEvents = false
        let (shown, view, actions) = try show(requireForm: true, backend: backend)
        view.tap()
        XCTAssertEqual(view.result.text, "Fill in the form first")
        XCTAssertTrue(backend.spins.isEmpty)
        shown.onEvent("subscribe", "email")
        shown.onEvent("submit", nil)
        view.tap()
        XCTAssertTrue(backend.spins.isEmpty, "the spin waits for the form event")
        XCTAssertFalse(view.button.isEnabled)
        backend.finishEvents()
        XCTAssertEqual(backend.spins.count, 1)
        XCTAssertEqual(backend.names(81), ["show", "subscribe", "submit"])
        withExtendedLifetime(actions) {}
    }

    func test_form_required_from_the_server_lets_spin_again() throws {
        let backend = PopupsWheelBackend()
        let (shown, view, actions) = try show(requireForm: true, backend: backend)
        shown.onEvent("submit", nil)
        view.tap()
        backend.answer(.failure(.formRequired))
        XCTAssertTrue(view.button.isEnabled, "the button is not locked")
        XCTAssertEqual(view.result.text, PopupV3Texts.en.wheelError)
        XCTAssertEqual(shown.wheels?.formSubmitted, true)
        view.tap()
        XCTAssertEqual(backend.spins.count, 2)
        backend.answer(.spin(PopupV3WheelSpin(sectorIndex: 1, prizeType: "promo", prize: "SALE-1")))
        XCTAssertEqual(backend.names(81).filter { $0 == "prize" }.count, 1)
        withExtendedLifetime(actions) {}
    }

    func test_a_wheel_without_form_first_does_not_wait() throws {
        let backend = PopupsWheelBackend()
        backend.answersEvents = false
        let (_, view, actions) = try show(requireForm: false, backend: backend)
        view.tap()
        XCTAssertEqual(backend.spins.count, 1, "no form event — no wait")
        withExtendedLifetime(actions) {}
    }

    func test_the_form_event_of_a_banner_is_waited_too() throws {
        let backend = PopupsWheelBackend()
        backend.answersEvents = false
        let frequency = PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" }, testMode: { false })
        let engine = PopupsV3Engine(backend: backend, presenter: PopupsTestPresenter(), clock: clock, frequency: frequency, sid: { "SID-1" },
                                    images: PopupsTestImages())
        engines.append(engine)
        let banner = try XCTUnwrap(PopupsTestDesigns.banner(82))
        let wheels = engine.wheelSession(popupId: 82)
        engine.bannerEvent(banner, "submit", channel: nil, sent: wheels.formEvent("submit"))
        wheels.spin("w1") { _ in }
        XCTAssertTrue(backend.spins.isEmpty)
        backend.finishEvents()
        XCTAssertEqual(backend.spins.map(\.popupId), [82])
    }
}
