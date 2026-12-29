//
//  PopupsV3CountdownTests.swift
//  REES46CoreTests
//
//  DEV-4954: the countdown element `countdown` of popups v3 — only `countdownEndsAt`, the formats
//  and labels of the site, the template with `{{campaign_end}}`, a tick a second on a fake clock,
//  the stop in the background and after the popup closes, `close` at the end, a popup whose
//  countdown is over before the show is not shown.
//

import XCTest
import UIKit
@testable import REES46

final class PopupsV3CountdownTests: XCTestCase {

    private var clock: PopupsTestClock!
    private var actions: PopupsTestActions!
    private var context: PopupV3RenderContext!
    private var defaults: UserDefaults!
    private var suite = ""
    private var engines: [PopupsV3Engine] = []

    override func setUp() {
        super.setUp()
        clock = PopupsTestClock()
        actions = PopupsTestActions()
        context = PopupV3RenderContext(runtime: [:], texts: .en, screenSize: CGSize(width: 390, height: 844), clock: clock, actions: actions)
        suite = "popups-v3-countdown-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        engines = []
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    /// ISO 8601 UTC of `seconds` after the start of the fake clock.
    private func iso(_ seconds: TimeInterval) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: clock.start.addingTimeInterval(seconds))
    }

    private func element(_ style: [String: Any], statics: [String: String] = [:]) -> PopupV3Element {
        PopupV3Element(id: "c1", type: "countdown", style: style, statics: statics)
    }

    private func spec(_ style: [String: Any], statics: [String: String] = [:], runtime: [String: String] = [:]) -> PopupV3CountdownSpec {
        PopupV3CountdownSpec(element(style, statics: statics), runtime: runtime)
    }

    private func design(_ style: [String: Any]) -> [String: Any] {
        ["rows": [["id": "r1", "columns": [100]]],
         "elements": [["id": "c1", "type": "countdown", "rowId": "r1", "partIndex": 0, "style": style]]]
    }

    // MARK: - Spec

    func test_the_end_is_only_countdown_ends_at() {
        let end = spec(["countdownEndsAt": "2026-12-31T20:59:00.000Z", "countdownEndAt": "2027-01-01T10:00"])
        XCTAssertEqual(end.endsAt, Date(timeIntervalSince1970: 1_798_750_740))
        XCTAssertEqual(spec(["countdownEndsAt": "2026-12-31T20:59:00Z"]).endsAt, end.endsAt, "without the fraction too")
        XCTAssertNil(spec(["countdownEndAt": "2026-12-31T23:59"]).endsAt, "the raw value of the editor is not read")
        XCTAssertNil(spec(["countdownEndsAt": NSNull()]).endsAt)
        XCTAssertNil(spec(["countdownEndsAt": "soon"]).endsAt)
    }

    func test_the_defaults() {
        let plain = spec([:])
        XCTAssertEqual(plain.format, .dhms)
        XCTAssertTrue(plain.closeOnEnd)
        XCTAssertFalse(plain.showLabels)
        XCTAssertEqual(plain.template, "{{campaign_end}}")
        XCTAssertEqual(plain.text.fontSize, 24)
        XCTAssertEqual(plain.text.align, .center)
        XCTAssertTrue(element([:]).box.background.isTransparent)
        XCTAssertEqual(spec(["countdownFormat": "weeks"]).format, .dhms)
        XCTAssertFalse(spec(["countdownCloseOnEnd": false]).closeOnEnd)
        XCTAssertEqual(spec(["fontSize": 32, "messageAlign": "left"]).text.fontSize, 32)
        XCTAssertTrue(PopupV3Elements.types.contains("countdown"))
        XCTAssertTrue(PopupV3Element.linkableTypes.contains("countdown"))
    }

    func test_the_formats_without_labels() {
        let total = 2 * 86400 + 5 * 3600 + 9 * 60 + 3
        let none = PopupV3CountdownSpec.Labels()
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .dhms, showLabels: false, labels: none), "02:05:09:03")
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .dhm, showLabels: false, labels: none), "02:05:09")
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .hms, showLabels: false, labels: none), "05:09:03", "hours within a day, as on the site")
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .ms, showLabels: false, labels: none), "09:03", "minutes within an hour")
        XCTAssertEqual(PopupV3CountdownSpec.format(0, .dhms, showLabels: false, labels: none), "00:00:00:00")
        XCTAssertEqual(PopupV3CountdownSpec.format(123 * 86400, .dhm, showLabels: false, labels: none), "123:00:00")
    }

    func test_the_formats_with_labels() {
        let total = 2 * 86400 + 5 * 3600 + 9 * 60 + 3
        let ru = PopupV3CountdownSpec.Labels(day: "дн", hour: "ч", minute: "мин", second: "с")
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .dhms, showLabels: true, labels: ru), "2 дн 5 ч 9 мин 3 с")
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .dhm, showLabels: true, labels: ru), "2 дн 5 ч 9 мин")
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .hms, showLabels: true, labels: ru), "5 ч 9 мин 3 с")
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .ms, showLabels: true, labels: ru), "9 мин 3 с")
        let partial = PopupV3CountdownSpec.Labels(day: "d", hour: nil, minute: "m", second: nil)
        XCTAssertEqual(PopupV3CountdownSpec.format(total, .dhms, showLabels: true, labels: partial), "2 d 5 9 m 3", "an empty label — the number only")
        let parsed = spec(["countdownShowLabels": true, "countdownLabelDay": "дн", "countdownLabelHour": "", "countdownEndsAt": iso(Double(total))])
        XCTAssertEqual(parsed.labels.hour, nil)
        XCTAssertEqual(parsed.time(at: clock.start), "2 дн 5 9 3")
    }

    func test_the_template() {
        let at = iso(65)
        XCTAssertEqual(spec(["countdownEndsAt": at, "countdownFormat": "ms"]).message(at: clock.start), "01:05", "an empty template — the time only")
        XCTAssertEqual(spec(["countdownEndsAt": at, "countdownFormat": "ms", "message": "Ends in {{ campaign_end }}!"]).message(at: clock.start), "Ends in 01:05!")
        XCTAssertEqual(spec(["countdownEndsAt": at, "countdownFormat": "ms", "message": "Hurry"]).message(at: clock.start), "Hurry 01:05",
                       "without the placeholder the time goes at the end")
        XCTAssertEqual(spec(["countdownEndsAt": at, "countdownFormat": "ms", "message": "{{name}}: {{campaign_end}}, {{promo_code}}"],
                            statics: ["name": "Sale"], runtime: ["promo_code": "SALE10"]).message(at: clock.start),
                       "Sale: 01:05, SALE10", "the other variables as in a text")
        XCTAssertEqual(spec(["message": "Left {{campaign_end}}"]).message(at: clock.start), "Left --:--:--", "no end")
        XCTAssertEqual(spec([:]).message(at: clock.start), "--:--:--")
        XCTAssertEqual(spec(["countdownEndsAt": at, "countdownFormat": "ms", "countdownLiquidHtml": true, "message": "<b>{{campaign_end}}</b>"]).message(at: clock.start),
                       "<b>01:05</b>", "HTML templates are not supported: always a text")
    }

    func test_the_remaining_time_is_whole_seconds_and_never_below_zero() {
        let countdown = spec(["countdownEndsAt": iso(10), "countdownFormat": "ms"])
        XCTAssertEqual(countdown.remaining(at: clock.start.addingTimeInterval(0.4)), 9)
        XCTAssertEqual(countdown.remaining(at: clock.start.addingTimeInterval(30)), 0)
        XCTAssertFalse(countdown.isOver(at: clock.start.addingTimeInterval(9.99)))
        XCTAssertTrue(countdown.isOver(at: clock.start.addingTimeInterval(10)))
        XCTAssertEqual(countdown.nextTick(at: clock.start.addingTimeInterval(0.25)), 0.75, accuracy: 0.0001)
        XCTAssertEqual(countdown.nextTick(at: clock.start), 1)
    }

    // MARK: - View

    func test_the_view_ticks_every_second_and_closes_with_close_at_the_end() throws {
        let view = PopupV3CountdownView(element: element(["countdownEndsAt": iso(3), "countdownFormat": "ms"]), context: context)
        XCTAssertEqual(view.label.text, "00:03")
        XCTAssertTrue(view.isTicking)
        clock.advance(to: 1)
        XCTAssertEqual(view.label.text, "00:02")
        clock.advance(to: 2.5)
        XCTAssertEqual(view.label.text, "00:01")
        XCTAssertTrue(actions.events.isEmpty)
        clock.advance(to: 3)
        XCTAssertEqual(actions.events, ["close"], "the popup closes at the end with close")
        XCTAssertTrue(view.finished)
        XCTAssertFalse(view.isTicking)
        clock.advance(to: 10)
        XCTAssertEqual(actions.events, ["close"], "once")
    }

    func test_without_close_on_end_the_zeros_stay() {
        let view = PopupV3CountdownView(element: element(["countdownEndsAt": iso(2), "countdownCloseOnEnd": false, "countdownFormat": "hms"]), context: context)
        clock.advance(to: 5)
        XCTAssertEqual(view.label.text, "00:00:00")
        XCTAssertTrue(actions.events.isEmpty)
        XCTAssertFalse(view.isTicking)
    }

    func test_without_an_end_there_is_no_timer() {
        let view = PopupV3CountdownView(element: element(["message": "Soon: {{campaign_end}}"]), context: context)
        XCTAssertEqual(view.label.text, "Soon: --:--:--")
        XCTAssertFalse(view.isTicking)
    }

    func test_the_timer_stops_in_the_background_and_counts_again_on_return() {
        let view = PopupV3CountdownView(element: element(["countdownEndsAt": iso(100), "countdownFormat": "ms"]), context: context)
        view.background()
        XCTAssertFalse(view.isTicking)
        clock.advance(to: 40)
        XCTAssertEqual(view.label.text, "01:40", "no ticks in the background")
        view.foreground()
        XCTAssertEqual(view.label.text, "01:00", "counted again from the clock")
        XCTAssertTrue(view.isTicking)
        view.background()
        clock.advance(to: 120)
        view.foreground()
        XCTAssertEqual(actions.events, ["close"], "it ended in the background — closes on return")
    }

    func test_end_in_background_observes_close_on_end_and_repeated_foreground_notifications() {
        let closing = PopupV3CountdownView(element: element(["countdownEndsAt": iso(3)]), context: context)
        let staying = PopupV3CountdownView(element: element([
            "countdownEndsAt": iso(3), "countdownCloseOnEnd": false, "countdownFormat": "ms",
            "countdownShowLabels": true, "countdownLabelMinute": "min", "countdownLabelSecond": "s"
        ]), context: context)
        let notifications = NotificationCenter.default
        notifications.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        clock.advance(to: 8)
        XCTAssertTrue(actions.events.isEmpty)
        XCTAssertFalse(staying.finished)
        for _ in 0..<2 { notifications.post(name: UIApplication.willEnterForegroundNotification, object: nil) }
        XCTAssertTrue(closing.finished)
        XCTAssertTrue(staying.finished)
        XCTAssertEqual(staying.label.text, "0 min 0 s")
        XCTAssertEqual(actions.events, ["close"])
    }

    func test_the_timer_stops_once_the_popup_is_closed() {
        let view = PopupV3CountdownView(element: element(["countdownEndsAt": iso(100)]), context: context)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.addSubview(view)
        window.isHidden = false
        XCTAssertTrue(view.isTicking)
        view.removeFromSuperview()
        window.isHidden = true
        XCTAssertFalse(view.isTicking)
        clock.advance(to: 200)
        XCTAssertTrue(actions.events.isEmpty)
    }

    func test_the_element_is_drawn_with_its_link() throws {
        let view = try XCTUnwrap(PopupV3Elements.make(element(["countdownEndsAt": iso(5), "linkHref": "https://shop.test"]), context: context))
        XCTAssertTrue(view is PopupV3CountdownView)
        XCTAssertTrue(view.accessibilityTraits.contains(.link))
        XCTAssertEqual(view.accessibilityIdentifier, "popupV3.c1")
    }

    // MARK: - Engine

    private func start(_ popups: [PopupV3?], presenter: PopupsV3Presenting) -> PopupsV3Engine {
        let backend = PopupsTestBackend()
        backend.list = .list(PopupsV3List(ttl: 300, popups: popups.compactMap { $0 }))
        let frequency = PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" }, testMode: { false })
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency, sid: { "SID-1" }, images: PopupsTestImages())
        engine.enabled = true
        engine.initFinished(flag: true)
        engines.append(engine)
        return engine
    }

    func test_a_popup_whose_countdown_is_over_is_not_shown() {
        let presenter = PopupsTestPresenter()
        clock.advance(to: 50)
        _ = start([
            PopupsTestDesigns.popup(1, ["design": design(["countdownEndsAt": iso(10)])]),
            PopupsTestDesigns.popup(2, ["layout": "toast", "design": design(["countdownEndsAt": iso(10), "countdownCloseOnEnd": false])]),
            PopupsTestDesigns.popup(3, ["layout": "banner", "design": design(["countdownEndsAt": iso(100)])]),
            PopupsTestDesigns.popup(4, ["layout": "banner", "placement": "bottom", "design": design([:])])
        ], presenter: presenter)
        XCTAssertEqual(presenter.shown, [2, 3, 4], "ended with close on end — not shown; zeros, the future and no end are")
    }

    func test_a_banner_whose_countdown_is_over_drops_out_of_its_group() {
        clock.advance(to: 50)
        let engine = start([
            PopupsTestDesigns.banner(1, priority: 10, ["design": design(["countdownEndsAt": iso(10)])]),
            PopupsTestDesigns.banner(2, priority: 1)
        ], presenter: PopupsTestPresenter())
        XCTAssertEqual(engine.bannerCandidates(group: "home_top").map(\.id), [2])
    }

    func test_a_popup_whose_countdown_ends_while_its_images_load_is_not_shown() throws {
        let presenter = PopupsTestPresenter()
        let images = PopupsTestImages()
        let backend = PopupsTestBackend()
        var style = design(["countdownEndsAt": iso(2)])
        var elements = style["elements"] as? [[String: Any]] ?? []
        elements.append(["id": "i1", "type": "image", "rowId": "r1", "partIndex": 0, "style": ["imageUrl": "https://cdn.test/slow.png"]])
        style["elements"] = elements
        backend.list = .list(PopupsV3List(ttl: 300, popups: [try XCTUnwrap(PopupsTestDesigns.popup(1, ["design": style]))]))
        let frequency = PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" }, testMode: { false })
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency, sid: { "SID-1" }, images: images)
        engines.append(engine)
        engine.enabled = true
        engine.initFinished(flag: true)
        clock.advance(to: 3)
        XCTAssertTrue(presenter.shown.isEmpty, "the 3 s wait for images outlived the countdown")
        XCTAssertEqual(backend.count(1, "show"), 0, "no show event")
    }
}
