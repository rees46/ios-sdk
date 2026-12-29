//
//  PopupsV3LimitsGroupsTests.swift
//  REES46CoreTests
//
//  DEV-4957: show limits on the device (`show_limits`: `user_day` by the local day, `user_total`),
//  the `ttl` of the list, inline banner groups (`banner_group`, `priority`, rotation `priority` /
//  `carousel`, `PersonalizationBannerGroupView`) and the image preload of popups (ahead with a low
//  priority, a show waits for its images at most 3 s).
//

import XCTest
import UIKit
@testable import REES46

// MARK: - Fakes

final class PopupsTestClock: PopupsV3Clock {
    private final class Item: PopupsV3Timer {
        let at: Date
        let order: Int
        let block: () -> Void
        var cancelled = false
        init(at: Date, order: Int, block: @escaping () -> Void) { self.at = at; self.order = order; self.block = block }
        func cancel() { cancelled = true }
    }

    let start = Date(timeIntervalSince1970: 1_800_000_000)
    private(set) var now: Date
    private var items: [Item] = []
    private var counter = 0

    init() { now = start }

    func schedule(after delay: TimeInterval, _ block: @escaping () -> Void) -> PopupsV3Timer {
        counter += 1
        let item = Item(at: now.addingTimeInterval(max(0, delay)), order: counter, block: block)
        items.append(item)
        return item
    }

    /// Seconds since the start; due timers fire in time order.
    func advance(to seconds: TimeInterval) {
        let target = start.addingTimeInterval(seconds)
        while let next = items.filter({ !$0.cancelled && $0.at <= target }).min(by: { ($0.at, $0.order) < ($1.at, $1.order) }) {
            items.removeAll { $0 === next }
            now = next.at
            next.block()
        }
        now = target
    }

    var pending: Int { items.filter { !$0.cancelled }.count }
}

final class PopupsTestBackend: PopupsV3Backend {
    var list: PopupsV3ListResult = .list(PopupsV3List(ttl: 300, popups: []))
    var popupsById: [Int: PopupV3] = [:]
    var promoCodes: [String: String] = [:]
    private(set) var listRequests = 0
    private(set) var events: [(id: Int, event: String, channel: String?)] = []

    func fetchList(testMode: Bool, debug: Bool, completion: @escaping (PopupsV3ListResult) -> Void) {
        listRequests += 1
        completion(list)
    }

    func fetchPopup(id: Int, testMode: Bool, completion: @escaping (PopupV3?) -> Void) { completion(popupsById[id]) }

    func sendEvent(popupId: Int, event: String, channel: String?) { events.append((popupId, event, channel)) }

    private(set) var promoRequests = 0

    func fetchPromoCode(listId: String, completion: @escaping (String?) -> Void) {
        promoRequests += 1
        completion(promoCodes[listId])
    }

    func count(_ id: Int, _ event: String) -> Int { events.filter { $0.id == id && $0.event == event }.count }
}

final class PopupsTestPresenter: PopupsV3Presenting {
    private(set) var open: [Int: PopupV3Presentation] = [:]
    private(set) var shown: [Int] = []

    func isOpen(_ id: Int) -> Bool { open[id] != nil }

    func canOpen(_ popup: PopupV3) -> (ok: Bool, reason: String?) {
        if open[popup.id] != nil { return (false, "already open") }
        if popup.isModal, open.values.contains(where: { $0.popup.isModal }) { return (false, "another modal is open") }
        return (true, nil)
    }

    func present(_ presentation: PopupV3Presentation, completion: @escaping (Bool) -> Void) {
        open[presentation.popup.id] = presentation
        shown.append(presentation.popup.id)
        completion(true)
    }

    func close(_ id: Int) {
        guard let presentation = open.removeValue(forKey: id) else { return }
        presentation.onEvent("close", nil)
        presentation.onClose()
    }
}

/// Images that load when the test says so.
final class PopupsTestImages: PopupsV3ImageLoading {
    private(set) var loaded = Set<String>()
    private(set) var requests: [(url: String, low: Bool)] = []
    private var waiting: [String: [() -> Void]] = [:]

    func isLoaded(_ url: String) -> Bool { loaded.contains(url) }

    func load(_ url: String, lowPriority: Bool, completion: @escaping () -> Void) {
        requests.append((url, lowPriority))
        waiting[url, default: []].append(completion)
    }

    /// The image came (or failed — the same for the popup).
    func finish(_ url: String) {
        loaded.insert(url)
        waiting.removeValue(forKey: url)?.forEach { $0() }
    }
}

// MARK: - Popups of the tests

enum PopupsTestDesigns {
    static func text(_ message: String = "Hello", image: String? = nil) -> [String: Any] {
        var elements: [[String: Any]] = [["id": "t1", "type": "text", "rowId": "r1", "partIndex": 0, "style": ["message": message]]]
        if let image {
            elements.append(["id": "i1", "type": "image", "rowId": "r1", "partIndex": 0, "style": ["imageUrl": image]])
        }
        return ["rows": [["id": "r1", "columns": [100]]], "elements": elements]
    }

    static func popup(_ id: Int, _ fields: [String: Any] = [:]) -> PopupV3? {
        var json: [String: Any] = [
            "id": id, "layout": "modal", "placement": "center", "trigger_type": "app_start", "frequency": "every_page",
            "cooldown_minutes": 0, "target_screens": [], "design": text("Popup \(id)")
        ]
        fields.forEach { json[$0.key] = $0.value }
        return PopupV3(json: json)
    }

    static func banner(_ id: Int, group: String = "home_top", rotation: String = "priority", priority: Int = 0,
                       interval: Double = 5, _ fields: [String: Any] = [:]) -> PopupV3? {
        var json: [String: Any] = [
            "id": id, "layout": "inline", "placement": "slot", "trigger_type": "app_start", "frequency": "every_page",
            "cooldown_minutes": 0, "target_screens": [], "design": text("Banner \(id)"),
            "banner_group": ["code": group, "rotation": rotation, "interval_seconds": interval], "priority": priority
        ]
        fields.forEach { json[$0.key] = $0.value }
        return PopupV3(json: json)
    }
}

final class PopupsV3LimitsGroupsTests: XCTestCase {

    private var clock: PopupsTestClock!
    private var backend: PopupsTestBackend!
    private var presenter: PopupsTestPresenter!
    private var images: PopupsTestImages!
    private var defaults: UserDefaults!
    private var suite = ""
    private var testMode = false
    private var calendar = Calendar(identifier: .gregorian)
    private var engines: [PopupsV3Engine] = []
    private var window: UIWindow?

    override func setUp() {
        super.setUp()
        clock = PopupsTestClock()
        backend = PopupsTestBackend()
        presenter = PopupsTestPresenter()
        images = PopupsTestImages()
        suite = "popups-v3-limits-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        testMode = false
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow") ?? .current
        engines = []
    }

    override func tearDown() {
        window?.isHidden = true
        window = nil
        engines = []
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func frequency() -> PopupsV3Frequency {
        PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" },
                          testMode: { [unowned self] in self.testMode }, calendar: calendar)
    }

    @discardableResult
    private func start(_ popups: [PopupV3?], ttl: TimeInterval = 300) -> PopupsV3Engine {
        backend.list = .list(PopupsV3List(ttl: ttl, popups: popups.compactMap { $0 }))
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency(), sid: { "SID-1" }, images: images)
        engine.testMode = testMode
        engine.enabled = true
        engine.initFinished(flag: true)
        engines.append(engine)
        return engine
    }

    // MARK: - Model

    func test_show_limits_of_the_list() throws {
        let both = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_day": 2, "user_total": NSNull()]]))
        XCTAssertEqual(both.showLimits, PopupV3.ShowLimits(userDay: 2, userTotal: nil))
        let strings = try XCTUnwrap(PopupsTestDesigns.popup(2, ["show_limits": ["user_day": "1", "user_total": "3"]]))
        XCTAssertEqual(strings.showLimits, PopupV3.ShowLimits(userDay: 1, userTotal: 3))
        XCTAssertNil(try XCTUnwrap(PopupsTestDesigns.popup(3, ["show_limits": ["user_day": NSNull(), "user_total": NSNull()]])).showLimits)
        XCTAssertNil(try XCTUnwrap(PopupsTestDesigns.popup(4, ["show_limits": ["user_day": 0, "user_total": -1]])).showLimits)
        XCTAssertNil(try XCTUnwrap(PopupsTestDesigns.popup(5)).showLimits, "an old list without the field")
    }

    func test_a_limit_too_big_for_an_int_is_the_largest_one_and_no_crash() throws {
        let huge = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_day": 1e300, "user_total": 1e19]]))
        XCTAssertEqual(huge.showLimits, PopupV3.ShowLimits(userDay: .max, userTotal: .max))
        let strings = try XCTUnwrap(PopupsTestDesigns.popup(2, ["show_limits": ["user_day": "9223372036854775808", "user_total": "9223372036854774784"]]))
        XCTAssertEqual(strings.showLimits, PopupV3.ShowLimits(userDay: .max, userTotal: 9_223_372_036_854_774_784), "2^63 and the double below it")
        // A cached list with such a limit is read on every launch: its popup is counted and shown as any other.
        let engine = start([PopupsTestDesigns.popup(3, ["show_limits": ["user_total": 1e19]])])
        XCTAssertEqual(presenter.shown, [3])
        XCTAssertEqual(frequency().showCount(3).total, 1)
        _ = engine
    }

    func test_an_inline_banner_of_the_list() throws {
        let banner = try XCTUnwrap(PopupsTestDesigns.banner(520, rotation: "carousel", priority: 100))
        XCTAssertEqual(banner.layout, .inline)
        XCTAssertEqual(banner.placement, .slot)
        XCTAssertEqual(banner.bannerGroup, PopupV3.BannerGroup(code: "home_top", rotation: .carousel, intervalSeconds: 5))
        XCTAssertEqual(banner.priority, 100)
        XCTAssertTrue(banner.isInline)
        XCTAssertFalse(banner.isModal, "a banner of a group takes no window")
        let noTrigger = try XCTUnwrap(PopupsTestDesigns.banner(521, ["trigger_type": NSNull(), "priority": 5000]))
        XCTAssertEqual(noTrigger.priority, 1000, "0–1000")
        XCTAssertNil(PopupsTestDesigns.banner(522, ["banner_group": NSNull()]), "inline without a group is not shown")
        let interval = try XCTUnwrap(PopupsTestDesigns.banner(523, interval: 0.2))
        XCTAssertEqual(interval.bannerGroup?.intervalSeconds, 1, "at least a second")
        let modal = try XCTUnwrap(PopupsTestDesigns.popup(7, ["banner_group": ["code": "x"], "priority": 9]))
        XCTAssertNil(modal.bannerGroup, "other layouts have none")
        XCTAssertEqual(modal.priority, 0)
    }

    func test_an_inline_frame_has_its_defaults_and_the_width_of_the_group() {
        let design = PopupV3Design(json: PopupsTestDesigns.text(), layout: .inline)
        XCTAssertEqual(design.frame.borderRadius, 12)
        XCTAssertEqual(design.frame.padding, 16)
        let own = PopupV3Design(json: ["frameStyle": ["borderRadius": 4, "padding": 0, "width": 50]], layout: .inline)
        XCTAssertEqual(own.frame.borderRadius, 4)
        XCTAssertEqual(own.frame.padding, 0)
        let geometry = PopupV3Geometry(layout: .inline, placement: .slot, style: own.frame, bounds: CGSize(width: 343, height: 800), safe: .zero)
        XCTAssertEqual(geometry.width, 343, "the width of the group, not of the design")
        XCTAssertNil(geometry.fixedHeight)
        XCTAssertEqual(PopupV3Design(json: PopupsTestDesigns.text()).frame.borderRadius, 16, "other layouts keep theirs")
    }

    // MARK: - Limits on the device

    func test_user_total_stops_a_popup_after_its_shows_on_the_device() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_total": 1]]))
        let store = frequency()
        XCTAssertTrue(store.canShow(popup).ok)
        store.record(popup)
        store.newScreen()
        let check = store.canShow(popup)
        XCTAssertFalse(check.ok, "without a profile and before the list is refreshed")
        XCTAssertEqual(check.reason, "show limit: 1 in total")
        clock.advance(to: 3 * 24 * 3600)
        XCTAssertFalse(frequency().canShow(popup).ok, "for ever, also on a new store")
    }

    func test_user_day_lets_a_popup_again_the_next_local_day() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_day": 1]]))
        let store = frequency()
        // 1_800_000_000 is 2027-01-15 11:00 in Moscow.
        store.record(popup)
        store.newScreen()
        XCTAssertEqual(store.canShow(popup).reason, "show limit: 1 per day")
        clock.advance(to: 12 * 3600 + 59 * 60) // 23:59 of the same day
        XCTAssertFalse(store.canShow(popup).ok)
        clock.advance(to: 13 * 3600 + 60) // 00:01 of the next day
        XCTAssertTrue(store.canShow(popup).ok)
        XCTAssertEqual(store.showCount(1).total, 1)
        XCTAssertEqual(store.showCount(1).today, 0)
    }

    func test_every_show_is_counted_even_before_the_popup_has_a_limit() throws {
        let store = frequency()
        let plain = try XCTUnwrap(PopupsTestDesigns.popup(1))
        store.record(plain)
        store.record(plain)
        XCTAssertEqual(store.showCount(1).total, 2)
        store.newScreen()
        let limited = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_total": 2]]))
        XCTAssertFalse(store.canShow(limited).ok, "the limit came later, the shows were counted")
    }

    func test_the_test_mode_does_not_count_shows() throws {
        testMode = true
        let store = frequency()
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_total": 1]]))
        store.record(popup)
        store.countShow(popup)
        XCTAssertEqual(store.showCount(1).total, 0)
        store.newScreen()
        XCTAssertTrue(store.canShow(popup).ok)
    }

    func test_the_engine_shows_a_limited_popup_once_and_a_manual_show_skips_the_limits() throws {
        let limited = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_total": 1]]))
        start([limited])
        XCTAssertEqual(presenter.shown, [1])
        presenter.close(1)
        let engine = try XCTUnwrap(engines.first)
        engine.screenOpened("home")
        XCTAssertEqual(presenter.shown, [1], "the limit is reached")
        backend.popupsById[1] = limited
        engine.show(id: 1)
        XCTAssertEqual(presenter.shown, [1, 1], "a manual show does not check the limits")
        XCTAssertEqual(frequency().showCount(1).total, 1, "and is not counted, as on the web")
    }

    func test_a_manual_show_is_not_counted_in_the_limits_or_the_frequency() throws {
        let limited = try XCTUnwrap(PopupsTestDesigns.popup(1, ["show_limits": ["user_total": 1], "frequency": "once_life"]))
        start([])
        let engine = try XCTUnwrap(engines.first)
        backend.popupsById[1] = limited
        engine.show(id: 1)
        XCTAssertEqual(presenter.shown, [1])
        XCTAssertEqual(frequency().showCount(1).total, 0, "no limit counter")
        XCTAssertEqual(frequency().showCount(1).today, 0)
        let store = frequency()
        store.newScreen()
        XCTAssertTrue(store.canShow(limited).ok, "an automatic show is still allowed")
    }

    func test_a_manual_show_of_an_inline_banner_opens_no_window() throws {
        start([])
        let engine = try XCTUnwrap(engines.first)
        backend.popupsById[7] = try XCTUnwrap(PopupsTestDesigns.banner(7))
        backend.popupsById[8] = try XCTUnwrap(PopupsTestDesigns.popup(8))
        engine.show(id: 7)
        XCTAssertEqual(presenter.shown, [], "its transparent backdrop would take every touch of the app")
        XCTAssertEqual(backend.count(7, "show"), 0)
        engine.show(id: 8)
        XCTAssertEqual(presenter.shown, [8], "other popups are shown by id as before")
    }

    // MARK: - ttl

    func test_the_list_is_asked_again_when_its_ttl_is_over() {
        start([], ttl: 60)
        XCTAssertEqual(backend.listRequests, 1)
        clock.advance(to: 59)
        XCTAssertEqual(backend.listRequests, 1)
        clock.advance(to: 60)
        XCTAssertEqual(backend.listRequests, 2, "a list with a common limit lives 60 s")
        backend.list = .list(PopupsV3List(ttl: 300, popups: []))
        clock.advance(to: 120)
        XCTAssertEqual(backend.listRequests, 3)
        clock.advance(to: 419)
        XCTAssertEqual(backend.listRequests, 3)
        clock.advance(to: 420)
        XCTAssertEqual(backend.listRequests, 4, "the ttl of each answer")
    }

    func test_the_ttl_comes_from_the_answer() {
        XCTAssertEqual(PopupsV3List(payload: ["ttl": 60, "popups": []]).ttl, 60)
        XCTAssertEqual(PopupsV3List(payload: ["ttl": "60", "popups": []]).ttl, 60)
        XCTAssertEqual(PopupsV3List(payload: ["popups": []]).ttl, 300)
        XCTAssertEqual(PopupsV3List(payload: ["ttl": 0, "popups": []]).ttl, 300)
    }

    func test_no_refresh_in_the_background() {
        let engine = start([], ttl: 60)
        engine.enteredBackground()
        clock.advance(to: 200)
        XCTAssertEqual(backend.listRequests, 1)
        engine.enteredForeground()
        XCTAssertEqual(backend.listRequests, 2, "expired: at once on return")
        clock.advance(to: 259)
        XCTAssertEqual(backend.listRequests, 2)
        clock.advance(to: 260)
        XCTAssertEqual(backend.listRequests, 3)
    }

    func test_a_popup_gone_from_the_new_list_is_not_shown() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["trigger_type": "screen_open", "target_screens": ["cart"]]))
        let engine = start([popup], ttl: 60)
        backend.list = .list(PopupsV3List(ttl: 60, popups: []))
        clock.advance(to: 60)
        engine.screenOpened("cart")
        XCTAssertEqual(presenter.shown, [], "the common limit took it off the list")
    }

    // MARK: - Preload

    func test_the_images_of_a_design() {
        var json = PopupsTestDesigns.text(image: "https://cdn.test/a.png")
        var elements = json["elements"] as? [[String: Any]] ?? []
        elements.append(["id": "i2", "type": "image", "rowId": "r1", "partIndex": 0, "style": ["imageUrl": "https://cdn.test/hidden.png", "showImage": false]])
        elements.append(["id": "i3", "type": "image", "rowId": "r1", "partIndex": 0, "style": ["imageUrl": "https://cdn.test/{{name}}.png"]])
        elements.append(["id": "i4", "type": "image", "rowId": "r1", "partIndex": 0, "style": ["imageUrl": "https://cdn.test/a.png"]])
        elements.append(["id": "c1", "type": "close", "rowId": "r1", "partIndex": 0, "style": ["closeIconMode": "image", "imageUrl": "https://cdn.test/x.png"]])
        elements.append(["id": "c2", "type": "close", "rowId": "r1", "partIndex": 0, "style": ["imageUrl": "https://cdn.test/text-mode.png"]])
        json["elements"] = elements
        json["rows"] = [["id": "r1", "columns": [100], "bgImageUrl": "https://cdn.test/bg.jpg"]]
        XCTAssertEqual(PopupsV3Preload.imageUrls(PopupV3Design(json: json)), ["https://cdn.test/bg.jpg", "https://cdn.test/a.png", "https://cdn.test/x.png"])
    }

    func test_the_images_of_the_popups_that_may_show_load_ahead_with_a_low_priority() throws {
        let visible = try XCTUnwrap(PopupsTestDesigns.popup(1, ["trigger_type": "screen_open", "target_screens": ["cart"],
                                                                 "design": PopupsTestDesigns.text(image: "https://cdn.test/1.png")]))
        let exhausted = try XCTUnwrap(PopupsTestDesigns.popup(2, ["trigger_type": "screen_open", "show_limits": ["user_total": 1],
                                                                   "design": PopupsTestDesigns.text(image: "https://cdn.test/2.png")]))
        let banner = try XCTUnwrap(PopupsTestDesigns.banner(3, ["design": PopupsTestDesigns.text(image: "https://cdn.test/3.png")]))
        frequency().record(exhausted)
        start([visible, exhausted, banner])
        XCTAssertEqual(images.requests.map(\.url), ["https://cdn.test/1.png", "https://cdn.test/3.png"], "before the trigger, not of a popup over its limit")
        XCTAssertTrue(images.requests.allSatisfy(\.low))
        XCTAssertEqual(presenter.shown, [])
    }

    func test_a_popup_is_shown_once_its_images_are_loaded() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["design": PopupsTestDesigns.text(image: "https://cdn.test/big.jpg")]))
        start([popup])
        XCTAssertEqual(presenter.shown, [], "waits for the image")
        XCTAssertEqual(images.requests.last?.low, false, "the show asks it with the normal priority")
        clock.advance(to: 1)
        images.finish("https://cdn.test/big.jpg")
        XCTAssertEqual(presenter.shown, [1])
        XCTAssertEqual(backend.count(1, "show"), 1)
    }

    func test_a_popup_prepared_while_the_app_left_its_screen_is_not_shown_on_another_one() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, [
            "trigger_type": "screen_open", "target_screens": ["home"], "design": PopupsTestDesigns.text(image: "https://cdn.test/big.jpg")
        ]))
        let engine = start([popup])
        engine.screenOpened("home")
        engine.screenOpened("cart")
        images.finish("https://cdn.test/big.jpg")
        XCTAssertEqual(presenter.shown, [], "not on the cart")
        XCTAssertEqual(backend.count(1, "show"), 0)
        XCTAssertEqual(frequency().showCount(1).total, 0, "nothing is counted")
        engine.screenOpened("home")
        XCTAssertEqual(presenter.shown, [1], "its own screen shows it, the image is there")
    }

    func test_a_popup_prepared_while_the_app_went_to_the_background_is_not_shown() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, [
            "trigger_type": "time_on_screen", "trigger_value": 1, "design": PopupsTestDesigns.text(image: "https://cdn.test/big.jpg")
        ]))
        let engine = start([popup])
        engine.screenOpened("home")
        clock.advance(to: 1)
        engine.enteredBackground()
        images.finish("https://cdn.test/big.jpg")
        XCTAssertEqual(presenter.shown, [])
        engine.enteredForeground()
        clock.advance(to: 2)
        XCTAssertEqual(presenter.shown, [1], "back in the foreground its timer runs again")
    }

    /// The app switches the automatic presentation off — for a screen of its own over everything,
    /// say — while a popup by a trigger waits for its images: the popup does not come, no `show`.
    func test_a_popup_prepared_while_the_automatic_presentation_was_switched_off_is_not_shown() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, [
            "trigger_type": "time_on_screen", "trigger_value": 1, "design": PopupsTestDesigns.text(image: "https://cdn.test/big.jpg")
        ]))
        var automatic = true
        let engine = start([popup])
        engine.autoPresentation = { automatic }
        engine.screenOpened("home")
        clock.advance(to: 1)
        XCTAssertEqual(presenter.shown, [], "its image is loading")

        automatic = false
        images.finish("https://cdn.test/big.jpg")
        XCTAssertEqual(presenter.shown, [])
        XCTAssertEqual(backend.count(1, "show"), 0)
        XCTAssertEqual(frequency().showCount(1).total, 0, "nothing is counted")
        XCTAssertTrue(engine.queue.isEmpty)
        XCTAssertTrue(engine.heldForGame.isEmpty)

        automatic = true
        engine.screenOpened("home")
        clock.advance(to: 3)
        XCTAssertEqual(presenter.shown, [1], "its trigger fires again once the presentation is back on")
        XCTAssertEqual(backend.count(1, "show"), 1)
    }

    func test_a_manual_show_prepared_while_the_automatic_presentation_was_switched_off_is_shown() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["design": PopupsTestDesigns.text(image: "https://cdn.test/big.jpg")]))
        var automatic = true
        let engine = start([])
        engine.autoPresentation = { automatic }
        backend.popupsById[1] = popup
        engine.show(id: 1)
        automatic = false
        images.finish("https://cdn.test/big.jpg")
        XCTAssertEqual(presenter.shown, [1], "a manual show does not depend on the automatic presentation")
        XCTAssertEqual(backend.count(1, "show"), 1)
    }

    func test_a_manual_show_waits_for_its_images_on_any_screen() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["target_screens": ["home"], "design": PopupsTestDesigns.text(image: "https://cdn.test/big.jpg")]))
        let engine = start([])
        backend.popupsById[1] = popup
        engine.show(id: 1)
        engine.screenOpened("cart")
        images.finish("https://cdn.test/big.jpg")
        XCTAssertEqual(presenter.shown, [1], "a manual show has no screens")
    }

    func test_a_popup_with_slow_images_is_shown_in_3_seconds_as_is() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["design": PopupsTestDesigns.text(image: "https://cdn.test/slow.jpg")]))
        start([popup])
        clock.advance(to: 2.9)
        XCTAssertEqual(presenter.shown, [])
        clock.advance(to: 3)
        XCTAssertEqual(presenter.shown, [1])
        images.finish("https://cdn.test/slow.jpg")
        XCTAssertEqual(presenter.shown, [1], "shown once")
    }

    func test_a_popup_with_loaded_images_or_without_them_is_shown_at_once() throws {
        images.finish("https://cdn.test/ready.jpg")
        let ready = try XCTUnwrap(PopupsTestDesigns.popup(1, ["design": PopupsTestDesigns.text(image: "https://cdn.test/ready.jpg")]))
        let plain = try XCTUnwrap(PopupsTestDesigns.popup(2, ["layout": "banner", "placement": "top"]))
        start([ready, plain])
        XCTAssertEqual(presenter.shown, [1, 2])
    }

    func test_images_and_the_promo_code_are_waited_for_together() throws {
        var design = PopupsTestDesigns.text("Code {{promo_code}}", image: "https://cdn.test/promo.jpg")
        design["variables"] = [:]
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["design": design, "promo_code_list_id": 7]))
        backend.promoCodes["7"] = "ABC"
        start([popup])
        XCTAssertEqual(presenter.shown, [])
        images.finish("https://cdn.test/promo.jpg")
        XCTAssertEqual(presenter.shown, [1])
        XCTAssertEqual(presenter.open[1]?.runtime, ["promo_code": "ABC"])
    }

    // MARK: - Groups in the engine

    func test_priority_shows_the_banner_of_the_highest_priority() throws {
        let engine = start([
            PopupsTestDesigns.banner(1, priority: 10), PopupsTestDesigns.banner(2, priority: 100),
            PopupsTestDesigns.banner(3, group: "other", priority: 500), PopupsTestDesigns.popup(4)
        ])
        XCTAssertEqual(engine.banners(group: "home_top").map(\.id), [2])
        XCTAssertEqual(engine.banners(group: "home_top").map(\.id), [2])
        XCTAssertEqual(engine.banners(group: "other").map(\.id), [3])
        XCTAssertEqual(engine.banners(group: "none").map(\.id), [])
        XCTAssertEqual(presenter.shown, [4], "inline banners are not shown by triggers")
    }

    func test_banners_of_equal_priority_take_turns_by_each_drawing() {
        let engine = start([PopupsTestDesigns.banner(1, priority: 50), PopupsTestDesigns.banner(2, priority: 50), PopupsTestDesigns.banner(3, priority: 1)])
        XCTAssertEqual((0..<5).flatMap { _ in engine.banners(group: "home_top").map(\.id) }, [1, 2, 1, 2, 1])
    }

    func test_a_carousel_shows_every_banner_by_priority() {
        let engine = start([
            PopupsTestDesigns.banner(1, rotation: "carousel", priority: 10), PopupsTestDesigns.banner(2, rotation: "carousel", priority: 100),
            PopupsTestDesigns.banner(3, rotation: "carousel", priority: 10)
        ])
        XCTAssertEqual(engine.banners(group: "home_top").map(\.id), [2, 1, 3])
    }

    func test_a_banner_over_its_limit_or_closed_drops_out_of_the_group() throws {
        let limited = try XCTUnwrap(PopupsTestDesigns.banner(1, rotation: "carousel", priority: 10, ["show_limits": ["user_total": 1]]))
        let engine = start([limited, PopupsTestDesigns.banner(2, rotation: "carousel"), PopupsTestDesigns.banner(3, rotation: "carousel")])
        engine.bannerShown(limited)
        XCTAssertEqual(backend.count(1, "show"), 1)
        XCTAssertEqual(engine.banners(group: "home_top").map(\.id), [2, 3])
        let closed = try XCTUnwrap(PopupsTestDesigns.banner(2, rotation: "carousel"))
        engine.bannerEvent(closed, "close", channel: nil)
        XCTAssertEqual(backend.count(2, "close"), 1)
        XCTAssertEqual(engine.banners(group: "home_top").map(\.id), [3])
    }

    func test_no_banners_while_the_engine_does_not_work() throws {
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency(), sid: { "S" }, images: images)
        engines.append(engine)
        backend.list = .list(PopupsV3List(ttl: 300, popups: [try XCTUnwrap(PopupsTestDesigns.banner(1))]))
        XCTAssertEqual(engine.banners(group: "home_top").map(\.id), [])
    }

    // MARK: - The group view

    private func mount(_ engine: PopupsV3Engine, code: String = "home_top", width: CGFloat = 375) -> (PersonalizationBannerGroupView, PopupsTestClock) {
        let timers = PopupsTestClock()
        let group = PersonalizationBannerGroupView(code: code)
        group.schedule = { timers.schedule(after: $0, $1) }
        group.animates = false
        attach(group, to: engine)
        place(group, width: width)
        return (group, timers)
    }

    private func attach(_ group: PersonalizationBannerGroupView, to engine: PopupsV3Engine) {
        group.attach(engine: engine) { popup, onEvent in
            PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: { _ in true }, popupId: popup.id, onEvent: onEvent)
        }
    }

    /// The group on a screen of `width`, laid out.
    private func place(_ group: PersonalizationBannerGroupView, width: CGFloat = 375) {
        let screen = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 800))
        let root = UIViewController()
        screen.rootViewController = root
        screen.isHidden = false
        window = screen
        group.translatesAutoresizingMaskIntoConstraints = false
        root.view.addSubview(group)
        NSLayoutConstraint.activate([
            group.topAnchor.constraint(equalTo: root.view.topAnchor, constant: 100),
            group.leadingAnchor.constraint(equalTo: root.view.leadingAnchor),
            group.trailingAnchor.constraint(equalTo: root.view.trailingAnchor)
        ])
        settle(group)
    }

    /// The host lays the screen out (twice: the frames of the banners get the width of the group).
    private func settle(_ group: UIView) {
        group.superview?.layoutIfNeeded()
        group.superview?.layoutIfNeeded()
        (group as? PersonalizationBannerGroupView)?.checkVisibility()
    }

    func test_inline_carousel_scrolls_only_when_auto_height_overflows_the_frame() throws {
        let url = try cachedSlidePicture(400)
        images.finish(url)
        for (automatic, fixed) in [(true, true), (true, false), (false, true)] {
            let slides = [
                ["imageUrl": url, "message": "Caption", "linkHref": "https://shop.test/item",
                 "buttonAction": "next", "buttonText": "Next"],
                ["message": "Short"]
            ]
            let frame: [String: Any] = ["heightMode": fixed ? "px" : "auto", "height": 300, "padding": 0, "borderWidth": 0]
            let style: [String: Any] = ["slides": slides, "slideAutoHeight": automatic, "slideAutoplay": false]
            let design: [String: Any] = ["frameStyle": frame, "elements": [["id": "s", "type": "slide", "style": style]]]
            let engine = start([PopupsTestDesigns.banner(1, ["design": design])])
            let (group, _) = mount(engine, width: 320)
            defer { window?.isHidden = true }
            func layout() {
                let ready = expectation(description: "banner relayout")
                DispatchQueue.main.async { ready.fulfill() }
                wait(for: [ready], timeout: 2)
                settle(group)
            }
            layout()
            let page = try XCTUnwrap(group.pages.first)
            let scroll = page.frameView.scrollView
            let box = try XCTUnwrap(page.frameView.grid.rowViews.first?.cellViews.first?.elementViews.first as? PopupV3BoxView)
            let carousel = try XCTUnwrap(box.content.subviews.first as? PopupV3SlideView)
            let button = try XCTUnwrap(carousel.pages[0].button)
            let caption = try XCTUnwrap(carousel.pages[0].caption)
            let dot = carousel.dots[1]
            func center(_ view: UIView) -> CGPoint {
                view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: group)
            }
            func checkReachable() {
                if automatic && fixed {
                    XCTAssertTrue(scroll.isScrollEnabled)
                    XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
                    scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height), animated: false)
                }
                XCTAssertTrue(group.bounds.contains(center(caption)))
                if automatic {
                    let footer = carousel.pages[0].footer
                    XCTAssertTrue(group.hitTest(center(caption), with: nil) === footer)
                    XCTAssertTrue(footer?.gestureRecognizers?.contains { $0 is UITapGestureRecognizer } == true)
                } else {
                    XCTAssertNil(carousel.pages[0].footer, "fixed slides keep the caption and button over the image")
                }
                XCTAssertTrue(group.hitTest(center(button), with: nil) === button)
                XCTAssertTrue(group.hitTest(center(dot), with: nil) === dot)
            }
            XCTAssertEqual(carousel.viewport.bounds.height, automatic ? 400 : 220, accuracy: 0.5)
            XCTAssertEqual(scroll.isScrollEnabled, automatic && fixed)
            if fixed { XCTAssertEqual(group.bounds.height, 300, accuracy: 0.5) }
            checkReachable()
            let clicks = backend.events.filter { $0.event == "click" }.count
            carousel.pages[0].tapped()
            XCTAssertEqual(backend.events.filter { $0.event == "click" }.count, clicks + 1)
            pressSlideControl(button)
            layout()
            XCTAssertEqual(carousel.index, 1)
            XCTAssertFalse(scroll.isScrollEnabled)
            XCTAssertEqual(scroll.contentOffset.y, 0, accuracy: 0.5)
            XCTAssertTrue(group.hitTest(center(carousel.dots[0]), with: nil) === carousel.dots[0])
            pressSlideControl(carousel.dots[0])
            layout()
            XCTAssertEqual(carousel.index, 0)
            checkReachable()
        }
    }

    func test_an_empty_group_takes_no_space() {
        let engine = start([PopupsTestDesigns.banner(1, group: "other")])
        let (group, _) = mount(engine)
        XCTAssertTrue(group.isEmpty)
        XCTAssertTrue(group.isHidden)
        XCTAssertEqual(group.bounds.height, 0)
        XCTAssertEqual(backend.events.count, 0)
    }

    func test_a_priority_group_draws_one_banner_of_its_width_and_sends_show_when_visible() throws {
        let engine = start([PopupsTestDesigns.banner(1, priority: 1), PopupsTestDesigns.banner(2, priority: 9)])
        let (group, _) = mount(engine)
        XCTAssertEqual(group.bannerIds, [2])
        XCTAssertFalse(group.isHidden)
        XCTAssertGreaterThan(group.bounds.height, 0, "the height of the design")
        let page = try XCTUnwrap(group.pages.first)
        XCTAssertEqual(page.frameView.bounds.width, 375, accuracy: 0.5, "the width of the group")
        XCTAssertEqual(page.frameView.layer.cornerRadius, 12)
        XCTAssertEqual(backend.count(2, "show"), 1)
        settle(group)
        XCTAssertEqual(backend.count(2, "show"), 1, "once per drawing")
        XCTAssertEqual(frequency().showCount(2).total, 1, "the show is counted")
    }

    func test_a_hidden_group_sends_no_show_until_it_is_visible() {
        let engine = start([PopupsTestDesigns.banner(1)])
        let (group, _) = mount(engine)
        group.reload()
        settle(group)
        XCTAssertEqual(backend.count(1, "show"), 2, "a new drawing — a new show")
        group.alpha = 0
        group.reload()
        settle(group)
        XCTAssertEqual(backend.count(1, "show"), 2)
        group.alpha = 1
        group.checkVisibility()
        XCTAssertEqual(backend.count(1, "show"), 3)
    }

    func test_a_new_drawing_of_a_priority_group_takes_the_next_banner_of_equal_priority() {
        let engine = start([PopupsTestDesigns.banner(1, priority: 5), PopupsTestDesigns.banner(2, priority: 5)])
        let (group, _) = mount(engine)
        XCTAssertEqual(group.bannerIds, [1])
        group.reload()
        XCTAssertEqual(group.bannerIds, [2])
        group.reload()
        XCTAssertEqual(group.bannerIds, [1])
    }

    func test_a_carousel_changes_banners_by_its_interval_and_shows_each_one() {
        let engine = start([
            PopupsTestDesigns.banner(1, rotation: "carousel", priority: 1, interval: 4),
            PopupsTestDesigns.banner(2, rotation: "carousel", priority: 2, interval: 4)
        ])
        let (group, timers) = mount(engine)
        XCTAssertEqual(group.bannerIds, [2, 1])
        XCTAssertEqual(group.pageControl.numberOfPages, 2, "an indicator")
        XCTAssertEqual(group.currentIndex, 0)
        XCTAssertEqual(backend.count(2, "show"), 1)
        XCTAssertEqual(backend.count(1, "show"), 0, "not seen yet")
        timers.advance(to: 3.9)
        XCTAssertEqual(group.currentIndex, 0)
        timers.advance(to: 4)
        XCTAssertEqual(group.currentIndex, 1)
        XCTAssertEqual(backend.count(1, "show"), 1)
        timers.advance(to: 8)
        XCTAssertEqual(group.currentIndex, 0, "round")
        XCTAssertEqual(backend.count(2, "show"), 1, "once per drawing")
    }

    func test_a_swipe_of_the_carousel_shows_the_next_banner_and_restarts_the_interval() {
        let engine = start([
            PopupsTestDesigns.banner(1, rotation: "carousel", interval: 5), PopupsTestDesigns.banner(2, rotation: "carousel", interval: 5)
        ])
        let (group, timers) = mount(engine)
        timers.advance(to: 3)
        group.scrollViewWillBeginDragging(group.scrollView)
        group.scrollView.contentOffset = CGPoint(x: 375, y: 0)
        group.settle()
        XCTAssertEqual(group.currentIndex, 1)
        XCTAssertEqual(backend.count(2, "show"), 1)
        timers.advance(to: 7.9)
        XCTAssertEqual(group.currentIndex, 1, "the interval starts again after the swipe")
        timers.advance(to: 8)
        XCTAssertEqual(group.currentIndex, 0)
    }

    func test_the_close_button_removes_the_banner_from_the_group() throws {
        let engine = start([PopupsTestDesigns.banner(1, rotation: "carousel"), PopupsTestDesigns.banner(2, rotation: "carousel")])
        var changes = 0
        let (group, _) = mount(engine)
        group.onChange = { _ in changes += 1 }
        try XCTUnwrap(group.pages.first).actions.close()
        XCTAssertEqual(backend.count(1, "close"), 1)
        XCTAssertEqual(group.bannerIds, [2])
        XCTAssertEqual(backend.count(2, "show"), 1, "the next banner is on the screen now")
        XCTAssertEqual(changes, 1)
        try XCTUnwrap(group.pages.first).actions.close()
        XCTAssertTrue(group.isEmpty)
        XCTAssertTrue(group.isHidden)
        group.reload()
        XCTAssertTrue(group.isEmpty, "closed till the end of the session")
    }

    func test_a_link_of_a_banner_keeps_it_in_the_group() throws {
        let engine = start([PopupsTestDesigns.banner(1)])
        let (group, _) = mount(engine)
        let actions = try XCTUnwrap(group.pages.first).actions
        actions.event("click", channel: nil)
        actions.open("https://shop.test/sale")
        XCTAssertEqual(group.bannerIds, [1])
        XCTAssertEqual(backend.count(1, "click"), 1)
        XCTAssertEqual(backend.count(1, "close"), 0)
    }

    func test_a_new_list_rebuilds_the_group_only_when_its_banners_change() {
        let engine = start([PopupsTestDesigns.banner(1, rotation: "carousel"), PopupsTestDesigns.banner(2, rotation: "carousel")], ttl: 60)
        let (group, _) = mount(engine)
        XCTAssertEqual(backend.count(1, "show"), 1)
        clock.advance(to: 60)
        XCTAssertEqual(backend.listRequests, 2)
        XCTAssertEqual(group.bannerIds, [1, 2])
        XCTAssertEqual(backend.count(1, "show"), 1, "the same banners: the drawing stays")
        backend.list = .list(PopupsV3List(ttl: 60, popups: [PopupsTestDesigns.banner(2, rotation: "carousel")].compactMap { $0 }))
        clock.advance(to: 120)
        settle(group)
        XCTAssertEqual(group.bannerIds, [2], "a banner left by a limit or a segment")
        XCTAssertEqual(backend.count(2, "show"), 1)
        backend.list = .list(PopupsV3List(ttl: 60, popups: []))
        clock.advance(to: 180)
        XCTAssertTrue(group.isHidden)
    }

    func test_a_banner_shown_once_per_session_stays_on_the_screen_when_the_list_comes_again() {
        let once = ["frequency": "once_session"]
        let banners = [PopupsTestDesigns.banner(1, rotation: "carousel", priority: 2, once), PopupsTestDesigns.banner(2, rotation: "carousel", priority: 1, once)]
        let engine = start(banners, ttl: 60)
        let (group, timers) = mount(engine)
        timers.advance(to: 5)
        XCTAssertEqual(backend.count(1, "show"), 1)
        XCTAssertEqual(backend.count(2, "show"), 1, "both are shown and written to the frequency")
        XCTAssertEqual(engine.bannerCandidates(group: "home_top").map(\.id), [], "a new drawing would take neither")
        clock.advance(to: 60)
        XCTAssertEqual(backend.listRequests, 2)
        XCTAssertEqual(group.bannerIds, [1, 2], "the same banners: the drawing stays")
        XCTAssertEqual(group.currentIndex, 1)
        // A banner that left the list does go.
        backend.list = .list(PopupsV3List(ttl: 60, popups: [banners[0]].compactMap { $0 }))
        clock.advance(to: 120)
        XCTAssertTrue(group.isHidden, "the rest is over its frequency: nothing to draw")
    }

    func test_a_priority_banner_over_its_limit_after_its_show_stays_on_the_screen_when_the_list_comes_again() {
        let engine = start([PopupsTestDesigns.banner(1, ["show_limits": ["user_total": 1]])], ttl: 60)
        let (group, _) = mount(engine)
        XCTAssertEqual(backend.count(1, "show"), 1)
        clock.advance(to: 60)
        XCTAssertEqual(backend.listRequests, 2)
        XCTAssertEqual(group.bannerIds, [1])
        XCTAssertFalse(group.isHidden)
        XCTAssertEqual(backend.count(1, "show"), 1)
        group.reload()
        XCTAssertTrue(group.isEmpty, "a new drawing keeps to the limit")
    }

    func test_a_group_of_a_shop_draws_once_when_it_first_appears() throws {
        var design = PopupsTestDesigns.text("Code {{promo_code}}")
        design["variables"] = [:]
        let engine = start([
            PopupsTestDesigns.banner(1, priority: 5, ["design": design, "promo_code_list_id": 7]),
            PopupsTestDesigns.banner(2, priority: 5, ["design": design, "promo_code_list_id": 7])
        ])
        backend.promoCodes["7"] = "ABC"
        let group = PersonalizationBannerGroupView(code: "home_top", shopId: "shop")
        group.animates = false
        var connects = 0
        group.connect = { [unowned self] group in
            connects += 1
            self.attach(group, to: engine)
            return nil
        }
        place(group)
        XCTAssertEqual(connects, 1)
        XCTAssertEqual(group.bannerIds, [1], "the first of equal priority: one drawing, not two")
        XCTAssertEqual(backend.promoRequests, 1, "one personal promo code")
        XCTAssertEqual(backend.count(1, "show"), 1)
        group.reload()
        XCTAssertEqual(group.bannerIds, [2], "the next drawing takes the next one")
        XCTAssertEqual(backend.promoRequests, 2)
    }

    func test_a_group_of_a_shop_that_is_not_there_yet_draws_once_it_comes() throws {
        let engine = start([PopupsTestDesigns.banner(1, priority: 5), PopupsTestDesigns.banner(2, priority: 5)])
        let group = PersonalizationBannerGroupView(code: "home_top", shopId: "shop")
        group.animates = false
        var connect: (() -> Void)?
        group.connect = { [unowned self] group in
            connect = { self.attach(group, to: engine) }
            return Cancellable {}
        }
        place(group)
        XCTAssertTrue(group.isEmpty, "no instance yet")
        try XCTUnwrap(connect)()
        settle(group)
        XCTAssertEqual(group.bannerIds, [1])
        XCTAssertEqual(backend.count(1, "show"), 1)
    }

    func test_the_group_appears_after_its_images() {
        let engine = start([PopupsTestDesigns.banner(1, ["design": PopupsTestDesigns.text(image: "https://cdn.test/banner.jpg")])])
        let (group, _) = mount(engine)
        XCTAssertTrue(group.isEmpty, "the image is loading")
        images.finish("https://cdn.test/banner.jpg")
        settle(group)
        XCTAssertEqual(group.bannerIds, [1])
        XCTAssertEqual(backend.count(1, "show"), 1)
    }

    func test_the_group_appears_in_3_seconds_with_slow_images() {
        let engine = start([PopupsTestDesigns.banner(1, ["design": PopupsTestDesigns.text(image: "https://cdn.test/slow.jpg")])])
        let (group, _) = mount(engine)
        clock.advance(to: 3)
        XCTAssertEqual(group.bannerIds, [1])
    }

    func test_two_segments_see_their_own_banners_in_the_same_group() {
        // The server gives each visitor the banners of his segments: the group draws what the list has.
        let first = start([PopupsTestDesigns.banner(1)])
        let (groupA, _) = mount(first)
        XCTAssertEqual(groupA.bannerIds, [1])
        let second = start([PopupsTestDesigns.banner(2)])
        let (groupB, _) = mount(second)
        XCTAssertEqual(groupB.bannerIds, [2])
    }

    func test_a_banner_does_not_take_the_slot_of_a_modal() throws {
        let engine = start([PopupsTestDesigns.banner(1), PopupsTestDesigns.popup(2)])
        let (group, _) = mount(engine)
        XCTAssertEqual(group.bannerIds, [1])
        XCTAssertEqual(presenter.shown, [2])
        _ = engine
    }

    func test_the_public_names_of_the_group() {
        let group: BannerGroupView = PersonalizationBannerGroupView(code: "home_top")
        XCTAssertEqual(group.code, "home_top")
        XCTAssertTrue(group.isEmpty)
        XCTAssertEqual(group.accessibilityIdentifier, "bannerGroup.home_top")
    }

    func test_a_group_from_a_storyboard_takes_its_code_from_the_inspector() throws {
        let engine = start([PopupsTestDesigns.banner(1), PopupsTestDesigns.banner(2, group: "footer")])
        // A storyboard makes the view with init(coder:), then sets its inspectable attributes by key.
        let archive = try NSKeyedArchiver.archivedData(withRootObject: UIView(), requiringSecureCoding: false)
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archive)
        unarchiver.requiresSecureCoding = false
        unarchiver.setClass(PersonalizationBannerGroupView.self, forClassName: "UIView")
        let group = try XCTUnwrap(unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? PersonalizationBannerGroupView)
        XCTAssertEqual(group.code, "")
        group.setValue("home_top", forKey: "code")
        XCTAssertEqual(group.code, "home_top")
        XCTAssertEqual(group.accessibilityIdentifier, "bannerGroup.home_top")
        group.animates = false
        attach(group, to: engine)
        place(group)
        XCTAssertEqual(group.bannerIds, [1])
        group.code = "footer"
        settle(group)
        XCTAssertEqual(group.bannerIds, [2], "a new code draws the group again")
    }
}
