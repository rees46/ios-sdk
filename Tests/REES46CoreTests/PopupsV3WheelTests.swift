//
//  PopupsV3WheelTests.swift
//  REES46CoreTests
//
//  DEV-4955: the fortune wheel `wheel` of popups v3 — the prize is drawn by the server
//  (`POST …/wheel_spins`), the app spins to `sector_index` (a slow spin while waiting, `repeat` and
//  `sector_index: null` without the animation, 10 s timeout, a late answer, a stale answer), the
//  result templates, the prize as text, `{{promo_code}}` in the whole popup, then `prize`.
//

import XCTest
import UIKit
@testable import REES46

/// A backend whose wheel spins are answered by the test.
final class PopupsWheelBackend: PopupsV3Backend {
    var list: PopupsV3ListResult = .list(PopupsV3List(ttl: 300, popups: []))
    private(set) var events: [(id: Int, event: String, channel: String?)] = []
    private(set) var spins: [(popupId: Int, elementId: String, testMode: Bool)] = []
    private var answers: [(PopupV3WheelAnswer) -> Void] = []
    /// Events whose request is still in flight (with a completion).
    private(set) var pendingEvents: [(event: String, done: () -> Void)] = []
    /// Events are answered at once unless this is off.
    var answersEvents = true

    func fetchList(testMode: Bool, debug: Bool, completion: @escaping (PopupsV3ListResult) -> Void) { completion(list) }
    func fetchPopup(id: Int, testMode: Bool, completion: @escaping (PopupV3?) -> Void) { completion(nil) }
    func sendEvent(popupId: Int, event: String, channel: String?) { events.append((popupId, event, channel)) }
    func sendEvent(popupId: Int, event: String, channel: String?, completion: @escaping () -> Void) {
        events.append((popupId, event, channel))
        if answersEvents { completion() } else { pendingEvents.append((event, completion)) }
    }
    func fetchPromoCode(listId: String, completion: @escaping (String?) -> Void) { completion(nil) }
    func spinWheel(popupId: Int, elementId: String, testMode: Bool, completion: @escaping (PopupV3WheelAnswer) -> Void) {
        spins.append((popupId, elementId, testMode))
        answers.append(completion)
    }

    /// Answers the oldest spin waiting.
    func answer(_ answer: PopupV3WheelAnswer) {
        guard !answers.isEmpty else { return XCTFail("no spin waits") }
        answers.removeFirst()(answer)
    }

    func finishEvents() {
        let pending = pendingEvents
        pendingEvents = []
        pending.forEach { $0.done() }
    }

    func names(_ id: Int) -> [String] { events.filter { $0.id == id }.map(\.event) }
}

final class PopupsV3WheelTests: XCTestCase {

    private var clock: PopupsTestClock!
    private var actions: PopupsTestActions!
    private var defaults: UserDefaults!
    private var suite = ""
    private var engines: [PopupsV3Engine] = []
    /// Spins asked by the session of the tests, answered by the test.
    private var requests: [(elementId: String, answer: (PopupV3WheelAnswer) -> Void)] = []
    private var session: PopupV3WheelSession!
    private var savedReduceMotion: (() -> Bool)!
    private var savedAnnounce: ((String) -> Void)!
    private var announced: [String] = []

    override func setUp() {
        super.setUp()
        clock = PopupsTestClock()
        actions = PopupsTestActions()
        suite = "popups-v3-wheel-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        requests = []
        session = PopupV3WheelSession(clock: clock) { [unowned self] elementId, answer in self.requests.append((elementId, answer)) }
        savedReduceMotion = PopupV3WheelView.reduceMotion
        savedAnnounce = PopupV3WheelView.announce
        PopupV3WheelView.reduceMotion = { false }
        announced = []
        PopupV3WheelView.announce = { [unowned self] in self.announced.append($0) }
    }

    override func tearDown() {
        PopupV3WheelView.reduceMotion = savedReduceMotion
        PopupV3WheelView.announce = savedAnnounce
        engines = []
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    // MARK: - Helpers

    private static let sectors: [[String: Any]] = [
        ["id": "a", "label": "10%", "color": "#f97316", "prizeType": "text"],
        ["id": "b", "label": "Code", "color": "#60a5fa", "prizeType": "promo"],
        ["id": "c", "label": "-", "color": "#e5e7eb", "prizeType": "none"],
        ["id": "d", "label": "Gift", "color": "#34d399", "prizeType": "text"]
    ]

    private func element(_ style: [String: Any] = [:], id: String = "w1") -> PopupV3Element {
        var full: [String: Any] = ["wheelSectors": Self.sectors, "wheelResultTemplate": "Prize: {{wheel_prize}}", "wheelLoseTemplate": "No luck"]
        style.forEach { full[$0.key] = $0.value }
        return PopupV3Element(id: id, type: "wheel", style: full)
    }

    private func spec(_ style: [String: Any] = [:]) -> PopupV3WheelSpec {
        PopupV3WheelSpec(element(style), texts: .en)
    }

    private func controller(_ style: [String: Any] = [:], formSubmitted: @escaping () -> Bool = { true },
                            prizes: ((String, PopupV3WheelSpin) -> Void)? = nil) -> PopupV3WheelController {
        PopupV3WheelController(
            spec: spec(style), clock: clock,
            spin: { [unowned self] answer in self.requests.append(("w1", answer)) },
            formSubmitted: formSubmitted,
            onPrize: prizes ?? { _, _ in }
        )
    }

    private func answer(_ value: PopupV3WheelAnswer, file: StaticString = #filePath, line: UInt = #line) {
        guard !requests.isEmpty else { return XCTFail("no spin waits", file: file, line: line) }
        requests.removeFirst().answer(value)
    }

    private func spin(_ index: Int?, prize: String = "Gift", type: String = "text", repeated: Bool = false) -> PopupV3WheelAnswer {
        .spin(PopupV3WheelSpin(sectorId: "x", sectorIndex: index, prizeType: type, prize: prize, isRepeat: repeated))
    }

    private func context(runtime: [String: String] = [:], wheels: PopupV3WheelSession? = nil) -> PopupV3RenderContext {
        PopupV3RenderContext(runtime: runtime, texts: .en, screenSize: CGSize(width: 390, height: 844), clock: clock,
                             wheels: wheels ?? session, actions: actions)
    }

    private func labels(in view: UIView) -> [String] {
        view.subviews.flatMap { sub -> [String] in
            let own = (sub as? UILabel).flatMap { $0.isHidden ? nil : $0.text }.map { [$0] } ?? []
            return own + labels(in: sub)
        }
    }

    // MARK: - Spec

    func test_the_defaults_and_the_limits() {
        let plain = PopupV3WheelSpec(PopupV3Element(id: "w1", type: "wheel", style: [:]), texts: .en)
        XCTAssertEqual(plain.size, 280)
        XCTAssertEqual(plain.duration, 4)
        XCTAssertEqual(plain.buttonText, "Spin")
        XCTAssertEqual(PopupV3WheelSpec(PopupV3Element(id: "w1", type: "wheel", style: [:]), texts: .ru).buttonText, "Крутить")
        XCTAssertEqual(plain.resultTemplate, "{{wheel_prize}}")
        XCTAssertEqual(plain.loseTemplate, "")
        XCTAssertFalse(plain.requireForm)
        XCTAssertEqual(plain.borderColor, .white)
        XCTAssertEqual(plain.pointerColor.hex, "#111827ff")
        XCTAssertEqual(plain.button, PopupV3ButtonStyle(background: CSSColor.parse("#111827") ?? .black, textColor: .white,
                                                        fontSize: 14, radius: 10, paddingX: 18, paddingY: 10))
        XCTAssertEqual(plain.sectors.count, 2, "padded to two empty sectors")
        XCTAssertEqual(plain.sectors.map(\.prizeType), [.none, .none])
        XCTAssertTrue(PopupV3Element(id: "w1", type: "wheel", style: [:]).stretches)
        XCTAssertTrue(PopupV3Element(id: "w1", type: "wheel", style: [:]).box.background == .white)

        XCTAssertEqual(spec(["wheelSize": 50]).size, 120)
        XCTAssertEqual(spec(["wheelSize": "900"]).size, 560)
        XCTAssertEqual(spec(["wheelSpinDurationMs": 200]).duration, 1, "not less than 1000 ms")
        XCTAssertEqual(spec(["wheelSpinDurationMs": 2500]).duration, 2.5)
        XCTAssertEqual(spec(["wheelButtonText": "Go!"]).buttonText, "Go!")
        XCTAssertTrue(spec(["wheelRequireForm": true]).requireForm)
        XCTAssertEqual(spec(["buttonBgColor": "#ff0000"]).button.background.hex, "#ff0000ff")
    }

    func test_the_sectors() {
        var many: [Any] = (0..<14).map { ["id": "s\($0)", "label": "L\($0)"] }
        many.insert("not a sector", at: 1)
        let sectors = PopupV3WheelSpec.sectors(many)
        XCTAssertEqual(sectors.count, 12, "more than 12 are dropped")
        XCTAssertEqual(sectors.first?.id, "s0")
        XCTAssertEqual(sectors[1].id, "s1", "a non-object is skipped")
        let odd = PopupV3WheelSpec.sectors([["label": "A", "prizeType": "jackpot", "color": "nope"], ["id": " ", "prizeType": "promo"]])
        XCTAssertEqual(odd.map(\.id), ["sector-0", "sector-1"])
        XCTAssertEqual(odd.map(\.prizeType), [.text, .promo], "an unknown prize type is a text")
        XCTAssertEqual(odd[0].color.hex, "#f97316ff")
        let one = PopupV3WheelSpec.sectors([["id": "only", "label": "A"]])
        XCTAssertEqual(one.map(\.id), ["only", "empty-0"])
        XCTAssertEqual(one[1].color.hex, "#e5e7ebff")
        XCTAssertEqual(spec().sectors.map(\.label), ["10%", "Code", "-", "Gift"])
    }

    func test_the_angles() {
        XCTAssertEqual(PopupV3WheelSpec.angle(index: 0, count: 4), 315, "the centre of sector 0 under the pointer")
        XCTAssertEqual(PopupV3WheelSpec.angle(index: 2, count: 4), 135)
        XCTAssertEqual(PopupV3WheelSpec.target(from: 0, index: 2, count: 4), 2160 + 135, "six turns and the sector")
        XCTAssertEqual(PopupV3WheelSpec.target(from: 400, index: 0, count: 4), 360 + 2160 + 315, "from the current turn")
    }

    func test_the_answer_of_the_server() {
        let full = PopupV3WheelSpin(payload: ["sector_id": "sector-2", "sector_index": 2, "prize_type": "promo", "prize": "SALE-7F3K", "repeat": false])
        XCTAssertEqual(full, PopupV3WheelSpin(sectorId: "sector-2", sectorIndex: 2, prizeType: "promo", prize: "SALE-7F3K", isRepeat: false))
        XCTAssertTrue(full.isPromo)
        XCTAssertNil(PopupV3WheelSpin(payload: ["sector_index": NSNull(), "prize": "Gift", "repeat": true]).sectorIndex)
        XCTAssertTrue(PopupV3WheelSpin(payload: ["sector_index": NSNull(), "prize": "Gift", "repeat": true]).isRepeat)
        XCTAssertEqual(PopupV3WheelSpin(payload: ["sector_index": "3"]).sectorIndex, 3)
        XCTAssertNil(PopupV3WheelSpin(payload: ["sector_index": ""]).sectorIndex)
        XCTAssertNil(PopupV3WheelSpin(payload: ["sector_index": 1.5]).sectorIndex)
        XCTAssertEqual(PopupV3WheelSpin(payload: ["prize": 100]).prize, "100")
        XCTAssertEqual(PopupV3WheelSpin(payload: ["prize": NSNull()]).prize, "")
    }

    // MARK: - API

    func test_the_address_and_the_body_of_a_spin() {
        XCTAssertEqual(PopupsV3API.wheelSpinsURL(host: "app.test", id: 81)?.absoluteString, "https://app.test/api/v3/storefront/popups/81/wheel_spins")
        let body = PopupsV3API.wheelSpinBody(shopId: "shop", did: "D", sid: "S", elementId: "w1", testMode: false)
        XCTAssertEqual(body as NSDictionary, ["shop_id": "shop", "did": "D", "sid": "S", "element_id": "w1"] as NSDictionary)
        XCTAssertEqual(PopupsV3API.wheelSpinBody(shopId: "shop", did: "D", sid: "S", elementId: "w1", testMode: true)["testmode"] as? Bool, true,
                       "a popup in the test status answers 404 without it")
    }

    func test_the_codes_of_a_spin() throws {
        let success = try json(#"{"status":"success","payload":{"sector_id":"a","sector_index":0,"prize_type":"text","prize":"Gift","repeat":false}}"#)
        XCTAssertEqual(PopupsV3API.wheelResult(status: 200, json: success, error: nil), .spin(PopupV3WheelSpin(sectorId: "a", sectorIndex: 0, prize: "Gift")))
        XCTAssertEqual(PopupsV3API.wheelResult(status: 409, json: ["status": "fail", "message": "no_prizes"], error: nil), .failure(.noPrizes))
        XCTAssertEqual(PopupsV3API.wheelResult(status: 409, json: ["status": "fail", "message": "something"], error: nil), .failure(.error))
        XCTAssertEqual(PopupsV3API.wheelResult(status: 429, json: ["message": "no_prizes"], error: nil), .failure(.error), "429 by the device or the IP")
        XCTAssertEqual(PopupsV3API.wheelResult(status: 404, json: nil, error: nil), .failure(.error))
        XCTAssertEqual(PopupsV3API.wheelResult(status: 0, json: nil, error: URLError(.timedOut)), .failure(.error))
        XCTAssertEqual(PopupsV3API.wheelResult(status: 200, json: ["status": "success"], error: nil), .failure(.error), "no payload")
    }

    func test_a_spin_goes_to_the_server_with_the_element_and_the_test_mode() throws {
        let sdk = StoriesFakeSDK(shopId: "popups-wheel-\(UUID().uuidString)")
        let saved = StoriesApiV3.transport
        defer { StoriesApiV3.transport = saved }
        let lock = NSLock()
        var sent: [(URL?, [String: Any])] = []
        StoriesApiV3.transport = { request, completion in
            lock.lock()
            sent.append((request.url, request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]))
            lock.unlock()
            let answer = #"{"status":"success","payload":{"sector_id":"b","sector_index":1,"prize_type":"promo","prize":"SALE-1","repeat":true}}"#
            let url = request.url ?? URL(fileURLWithPath: "/")
            completion(Data(answer.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil), nil)
        }
        let api = PopupsV3API(sdk: sdk, appHost: { "app.test" }, apiHost: "https://api.test/")
        let done = expectation(description: "answered")
        var result: PopupV3WheelAnswer?
        api.spinWheel(popupId: 81, elementId: "w1", testMode: true) {
            XCTAssertTrue(Thread.isMainThread)
            result = $0
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(result, .spin(PopupV3WheelSpin(sectorId: "b", sectorIndex: 1, prizeType: "promo", prize: "SALE-1", isRepeat: true)))
        lock.lock()
        defer { lock.unlock() }
        XCTAssertEqual(sent.count, 1, "no retries: the server records the spin")
        XCTAssertEqual(sent.first?.0?.absoluteString, "https://app.test/api/v3/storefront/popups/81/wheel_spins")
        let body = try XCTUnwrap(sent.first?.1)
        XCTAssertEqual(body["element_id"] as? String, "w1")
        XCTAssertEqual(body["shop_id"] as? String, sdk.shopId)
        XCTAssertEqual(body["did"] as? String, sdk.deviceId)
        XCTAssertNotNil(body["sid"] as? String)
        XCTAssertEqual(body["testmode"] as? Bool, true)
        XCTAssertNil(body["stream"])
    }

    // MARK: - Controller

    func test_a_press_spins_slowly_then_to_the_sector_and_shows_the_prize() {
        var prizes: [String] = []
        let wheel = controller { prize, _ in prizes.append(prize) }
        XCTAssertEqual(wheel.press(), .spinning)
        XCTAssertEqual(wheel.state.phase, .waiting, "the button is locked, the wheel spins slowly")
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(wheel.press(), .busy, "no second spin while waiting")
        XCTAssertEqual(requests.count, 1)
        clock.advance(to: 1)
        answer(spin(3))
        XCTAssertEqual(wheel.state.phase, .spinning)
        XCTAssertEqual(wheel.state.landing, .init(index: 3, animate: true))
        XCTAssertNil(wheel.state.message)
        clock.advance(to: 1 + 4)
        XCTAssertEqual(wheel.state.phase, .spinning, "the spin takes wheelSpinDurationMs")
        XCTAssertTrue(prizes.isEmpty)
        clock.advance(to: 1 + 4.05)
        XCTAssertEqual(wheel.state.phase, .done)
        XCTAssertEqual(wheel.state.message, .init(kind: .result, text: "Prize: {{wheel_prize}}"))
        XCTAssertEqual(wheel.state.prize, "Gift")
        XCTAssertEqual(prizes, ["Gift"])
        XCTAssertEqual(wheel.press(), .busy, "the button stays locked after the result")
        clock.advance(to: 30)
        XCTAssertEqual(wheel.state.phase, .done, "the timeout was cancelled by the answer")
    }

    func test_the_duration_of_the_design() {
        let wheel = controller(["wheelSpinDurationMs": 1500])
        wheel.press()
        answer(spin(0))
        clock.advance(to: 1.5)
        XCTAssertEqual(wheel.state.phase, .spinning)
        clock.advance(to: 1.55)
        XCTAssertEqual(wheel.state.phase, .done)
    }

    func test_a_repeat_stands_on_the_sector_at_once() {
        var prizes: [String] = []
        let wheel = controller { prize, _ in prizes.append(prize) }
        wheel.press()
        answer(spin(1, prize: "SALE-1", type: "promo", repeated: true))
        XCTAssertEqual(wheel.state.landing, .init(index: 1, animate: false))
        XCTAssertEqual(wheel.state.phase, .done)
        XCTAssertEqual(prizes, ["SALE-1"])
    }

    func test_no_sector_index_shows_the_result_without_a_spin() {
        let wheel = controller()
        wheel.press()
        answer(spin(nil, repeated: true))
        XCTAssertEqual(wheel.state.landing, .init(index: nil, animate: false), "the sector is not in the wheel any more")
        XCTAssertEqual(wheel.state.phase, .done)
        let outside = controller()
        outside.press()
        answer(spin(7))
        XCTAssertEqual(outside.state.landing, .init(index: nil, animate: false), "an index outside the wheel")
        XCTAssertEqual(outside.state.phase, .done)
    }

    func test_reduce_motion_stands_on_the_sector() {
        let wheel = controller()
        wheel.press(animate: false)
        answer(spin(2))
        XCTAssertEqual(wheel.state.landing, .init(index: 2, animate: false))
        XCTAssertEqual(wheel.state.phase, .done)
    }

    func test_an_empty_prize_shows_the_lose_template() {
        var prizes: [String] = []
        let wheel = controller { prize, _ in prizes.append(prize) }
        wheel.press()
        answer(spin(2, prize: "", type: "none"))
        clock.advance(to: 5)
        XCTAssertEqual(wheel.state.message, .init(kind: .result, text: "No luck"))
        XCTAssertEqual(prizes, [""], "prize goes on a loss too")
    }

    func test_a_promo_code_is_cleaned_and_a_text_prize_is_kept() {
        var got: [(String, Bool)] = []
        let promo = controller { prize, answer in got.append((prize, answer.isPromo)) }
        promo.press()
        answer(spin(1, prize: "<b>SALE-1</b>", type: "promo", repeated: true))
        let text = controller { prize, answer in got.append((prize, answer.isPromo)) }
        text.press()
        answer(spin(0, prize: "Kid's gift & \"more\"", repeated: true))
        XCTAssertEqual(got.map(\.0), ["bSALE-1/b", "Kid's gift & \"more\""])
        XCTAssertEqual(got.map(\.1), [true, false])
    }

    func test_the_prize_is_a_text_in_the_result() {
        let wheelSpec = spec(["wheelResultTemplate": "**You won:** {{wheel_prize}} — {{promo_code}}"])
        let spans = wheelSpec.spans(wheelSpec.resultTemplate, prize: "*Kid's* gift & <more>", runtime: ["promo_code": "SALE-1", "wheel_prize": "old"])
        XCTAssertEqual(spans.map(\.text).joined(), "You won: *Kid's* gift & <more> — SALE-1", "nothing is cut, the markup of the prize is text")
        XCTAssertEqual(spans.first, PopupV3Span(text: "You won:", bold: true))
        XCTAssertEqual(spans.count, 2)
    }

    func test_promo_fallback_renders_once_as_plain_text_below_the_result() throws {
        let ctx = context()
        let wheel = try XCTUnwrap(PopupV3Elements.make(element(["wheelResultTemplate": "**Congratulations**"]), context: ctx) as? PopupV3WheelView)
        wheel.tap()
        answer(spin(1, prize: "<*SALE*&>", type: "promo", repeated: true))
        XCTAssertEqual(wheel.result.text, "Congratulations\n*SALE*")
        XCTAssertEqual(wheel.result.accessibilityLabel, wheel.result.text)
        XCTAssertEqual(ctx.runtime["promo_code"], "*SALE*")
        XCTAssertEqual(actions.events, ["prize"])
        let formatted = spec().spans("**Congratulations**", prize: "*SALE*", runtime: [:], isPromo: true)
        XCTAssertEqual(formatted, [PopupV3Span(text: "Congratulations", bold: true), PopupV3Span(text: "\n*SALE*")])
    }

    func test_promo_fallback_respects_tokens_blank_templates_and_other_prizes() {
        func render(_ template: String, _ value: String = "ABC", promo: Bool = true) -> String {
            spec().spans(template, prize: value, runtime: ["promo_code": value], isPromo: promo).map(\.text).joined()
        }
        XCTAssertEqual(render(""), "ABC")
        XCTAssertEqual(render("  "), "ABC")
        XCTAssertEqual(render("Code\n"), "Code\nABC")
        XCTAssertEqual(render("Code {{  wheel_prize  }}"), "Code ABC")
        XCTAssertEqual(render("Code **{{ promo_code }}**", "*A*"), "Code *A*")
        XCTAssertEqual(render("Code ABC"), "Code ABC")
        XCTAssertEqual(render("ABCDEF"), "ABCDEF\nABC")
        XCTAssertEqual(render("Try again", ""), "Try again")
        XCTAssertEqual(render("No luck", "  "), "No luck")
        XCTAssertEqual(render("Gift", "Text", promo: false), "Gift")
        XCTAssertEqual(render("No luck", "", promo: false), "No luck")
    }

    func test_only_a_whole_static_promo_suppresses_the_fallback() {
        func render(_ template: String, code: String = "SAVE") -> String {
            spec().spans(template, prize: code, runtime: ["promo_code": code], isPromo: true).map(\.text).joined()
        }
        XCTAssertEqual(render("Код (SAVE)"), "Код (SAVE)")
        XCTAssertEqual(render("**SAVE**."), "SAVE.")
        for longer in ["SAVE-20", "SAVE20", "SAVE_20", "20-SAVE", "20_SAVE", "SAVE-20-SAVE", "SAVE+20", "SAVE.20"] {
            XCTAssertEqual(render("Код (\(longer))"), "Код (\(longer))\nSAVE")
        }
        XCTAssertEqual(render("Код (**SAVE-20**)", code: "SAVE-20"), "Код (SAVE-20)")
        XCTAssertEqual(render("SAVE-200", code: "SAVE-20"), "SAVE-200\nSAVE-20")
        XCTAssertEqual(render("Код (**A+B.2**)", code: "A+B.2"), "Код (A+B.2)")
        XCTAssertEqual(render("**{{ wheel_prize }}**", code: "SAVE-20"), "SAVE-20")
        XCTAssertEqual(render("{{ promo_code }} / {{wheel_prize}}"), "SAVE / SAVE")
    }

    func test_the_errors_unlock_the_button() {
        let wheel = controller()
        wheel.press()
        answer(.failure(.noPrizes))
        XCTAssertEqual(wheel.state.phase, .idle)
        XCTAssertEqual(wheel.state.message, .init(kind: .error, text: "The prizes are over"))
        XCTAssertEqual(wheel.press(), .spinning, "the button is active again")
        XCTAssertNil(wheel.state.message)
        answer(.failure(.error))
        XCTAssertEqual(wheel.state.message, .init(kind: .error, text: PopupV3Texts.en.wheelError))
        XCTAssertEqual(wheel.state.phase, .idle)
    }

    func test_no_answer_in_10_s_is_an_error_and_a_late_answer_is_taken_without_a_spin() {
        var prizes: [String] = []
        let wheel = controller { prize, _ in prizes.append(prize) }
        wheel.press()
        clock.advance(to: 9.9)
        XCTAssertEqual(wheel.state.phase, .waiting)
        clock.advance(to: 10)
        XCTAssertEqual(wheel.state.phase, .late)
        XCTAssertEqual(wheel.state.message, .init(kind: .error, text: PopupV3Texts.en.wheelError))
        clock.advance(to: 15)
        answer(spin(3))
        XCTAssertEqual(wheel.state.landing, .init(index: 3, animate: false), "the spin is recorded on the server: stand on the sector")
        XCTAssertEqual(wheel.state.phase, .done)
        XCTAssertEqual(prizes, ["Gift"])
    }

    func test_a_late_error_changes_nothing() {
        let wheel = controller()
        wheel.press()
        clock.advance(to: 10)
        answer(.failure(.noPrizes))
        XCTAssertEqual(wheel.state.phase, .late)
        XCTAssertEqual(wheel.state.message?.text, PopupV3Texts.en.wheelError)
    }

    func test_the_answer_to_an_earlier_press_is_dropped() {
        var prizes: [String] = []
        let wheel = controller { prize, _ in prizes.append(prize) }
        wheel.press()
        clock.advance(to: 10)
        XCTAssertEqual(wheel.press(), .spinning, "pressed again after the timeout")
        XCTAssertEqual(requests.count, 2)
        answer(spin(0, prize: "First"))
        XCTAssertEqual(wheel.state.phase, .waiting, "the answer to the first press is dropped")
        XCTAssertNil(wheel.state.landing)
        answer(spin(1, prize: "Second"))
        XCTAssertEqual(wheel.state.landing, .init(index: 1, animate: true))
        clock.advance(to: 15)
        XCTAssertEqual(prizes, ["Second"])
    }

    func test_require_form_asks_for_the_form_first() {
        var submitted = false
        let wheel = controller(["wheelRequireForm": true], formSubmitted: { submitted })
        XCTAssertEqual(wheel.press(), .locked)
        XCTAssertEqual(wheel.state.message, .init(kind: .locked, text: "Fill in the form first"))
        XCTAssertEqual(wheel.state.phase, .idle)
        XCTAssertTrue(requests.isEmpty, "no spin before the form")
        submitted = true
        XCTAssertEqual(wheel.press(), .spinning)
        XCTAssertEqual(requests.count, 1)
        let free = controller(formSubmitted: { false })
        XCTAssertEqual(free.press(), .spinning, "without the flag the form is not needed")
    }

    func test_a_closed_popup_ignores_the_answer() {
        var prizes: [String] = []
        let wheel = controller { prize, _ in prizes.append(prize) }
        wheel.press()
        wheel.dispose()
        answer(spin(1))
        clock.advance(to: 20)
        XCTAssertTrue(prizes.isEmpty)
        XCTAssertEqual(wheel.press(), .busy)
        XCTAssertEqual(clock.pending, 0, "no timers left")
    }

    // MARK: - View

    func test_the_element_is_registered_and_needs_the_spin_of_the_popup() throws {
        XCTAssertTrue(PopupV3Elements.types.contains("wheel"))
        let noSpin = PopupV3RenderContext(runtime: [:], texts: .en, screenSize: CGSize(width: 390, height: 844), clock: clock, actions: actions)
        XCTAssertNil(PopupV3Elements.make(element(), context: noSpin), "a context without the wheels of a show does not draw it")
        let view = try XCTUnwrap(PopupV3Elements.make(element(), context: context()) as? PopupV3WheelView)
        XCTAssertEqual(view.accessibilityIdentifier, "popupV3.w1")
        XCTAssertEqual(view.disc.accessibilityLabel, "Wheel of fortune")
        XCTAssertTrue(view.result.isHidden)
        XCTAssertTrue(view.button.isEnabled)
        XCTAssertEqual(view.button.label.text, "Spin")
    }

    func test_the_view_spins_shows_the_prize_and_sends_prize() throws {
        let ctx = context()
        let view = try XCTUnwrap(PopupV3Elements.make(element(), context: ctx) as? PopupV3WheelView)
        view.tap()
        XCTAssertFalse(view.button.isEnabled)
        XCTAssertTrue(view.disc.isIdle, "a slow spin while waiting")
        XCTAssertEqual(requests.map(\.elementId), ["w1"])
        answer(spin(2, prize: "Kid's gift & more"))
        XCTAssertFalse(view.disc.isIdle)
        XCTAssertEqual(view.disc.rotation, 2160 + 135, accuracy: 0.001, "six turns and the centre of the sector")
        clock.advance(to: 4.05)
        XCTAssertFalse(view.result.isHidden)
        XCTAssertEqual(view.result.text, "Prize: Kid's gift & more")
        XCTAssertEqual(announced, ["Prize: Kid's gift & more"])
        XCTAssertFalse(view.button.isEnabled, "the button stays locked")
        XCTAssertEqual(actions.events, ["prize"])
        XCTAssertEqual(ctx.runtime["wheel_prize"], "Kid's gift & more")
        XCTAssertNil(ctx.runtime["promo_code"], "only a promo prize is the promo code")
    }

    func test_the_view_with_reduce_motion_does_not_spin() throws {
        PopupV3WheelView.reduceMotion = { true }
        let view = try XCTUnwrap(PopupV3Elements.make(element(), context: context()) as? PopupV3WheelView)
        view.tap()
        XCTAssertFalse(view.disc.isIdle)
        answer(spin(1))
        XCTAssertEqual(view.disc.rotation, PopupV3WheelSpec.angle(index: 1, count: 4))
        XCTAssertEqual(view.result.text, "Prize: Gift", "the result at once")
    }

    func test_the_view_shows_an_error_and_unlocks_the_button() throws {
        let view = try XCTUnwrap(PopupV3Elements.make(element(), context: context()) as? PopupV3WheelView)
        view.tap()
        clock.advance(to: 10)
        XCTAssertTrue(view.button.isEnabled)
        XCTAssertFalse(view.disc.isIdle)
        XCTAssertEqual(view.result.text, PopupV3Texts.en.wheelError)
        view.tap()
        XCTAssertTrue(view.result.isHidden, "a new press hides the text")
        requests.removeFirst()
        answer(.failure(.noPrizes))
        XCTAssertEqual(view.result.text, "The prizes are over")
        XCTAssertTrue(view.button.isEnabled)
    }

    func test_the_view_asks_for_the_form_first() throws {
        let view = try XCTUnwrap(PopupV3Elements.make(element(["wheelRequireForm": true]), context: context()) as? PopupV3WheelView)
        view.tap()
        XCTAssertEqual(view.result.text, "Fill in the form first")
        XCTAssertTrue(view.button.isEnabled)
        XCTAssertTrue(requests.isEmpty)
        session.formEvent("submit")?()
        view.tap()
        XCTAssertEqual(requests.count, 1, "the form of this show is sent")
    }

    func test_one_wheel_per_element_of_a_show() throws {
        let ctx = context()
        let first = try XCTUnwrap(PopupV3Elements.make(element(), context: ctx) as? PopupV3WheelView)
        let again = try XCTUnwrap(PopupV3Elements.make(element(), context: ctx) as? PopupV3WheelView)
        let other = try XCTUnwrap(PopupV3Elements.make(element(id: "w2"), context: ctx) as? PopupV3WheelView)
        XCTAssertTrue(first.controller === again.controller)
        XCTAssertFalse(first.controller === other.controller)
    }

    func test_a_promo_prize_is_the_promo_code_of_the_whole_popup() throws {
        let design = PopupV3Design(json: [
            "rows": [["id": "r1", "columns": [100]]],
            "elements": [
                ["id": "t1", "type": "text", "rowId": "r1", "partIndex": 0, "style": ["message": "Your code: {{promo_code}}"]],
                ["id": "t2", "type": "text", "rowId": "r1", "partIndex": 0, "style": ["message": "Plain"]],
                ["id": "p1", "type": "promoCode", "rowId": "r1", "partIndex": 0, "style": ["promoSource": "personal", "promoShowCopy": false]],
                ["id": "w1", "type": "wheel", "rowId": "r1", "partIndex": 0, "style": ["wheelSectors": Self.sectors, "wheelResultTemplate": "Code {{promo_code}}"]]
            ]
        ])
        let ctx = context()
        let grid = PopupV3GridView(design: design, context: ctx)
        let cell = try XCTUnwrap(grid.rowViews.first?.cellViews.first)
        XCTAssertEqual(cell.elementViews.count, 4)
        let plain = cell.elementViews[1]
        let wheel = try XCTUnwrap(cell.elementViews[3] as? PopupV3WheelView)
        XCTAssertFalse(labels(in: grid).contains("SALE-7F3K"))
        wheel.tap()
        answer(spin(1, prize: "SALE-7F3K", type: "promo", repeated: true))
        XCTAssertEqual(ctx.runtime["promo_code"], "SALE-7F3K")
        XCTAssertEqual(ctx.runtime["wheel_prize"], "SALE-7F3K")
        let texts = labels(in: grid)
        XCTAssertTrue(texts.contains("Your code: SALE-7F3K"), "a text with {{promo_code}} is drawn again: \(texts)")
        XCTAssertTrue(texts.contains("SALE-7F3K"), "the personal promo code element shows the prize")
        XCTAssertTrue(texts.contains("Code SALE-7F3K"), "the result template sees the promo code")
        XCTAssertEqual(cell.elementViews.count, 4)
        XCTAssertTrue(cell.elementViews[1] === plain, "an element without the variables is kept")
        XCTAssertTrue(cell.elementViews[3] === wheel, "the wheel is kept")
        XCTAssertEqual(actions.events, ["prize"])
    }

    func test_what_is_drawn_again_after_a_prize() {
        let promo: Set<String> = ["promo_code", "wheel_prize"]
        XCTAssertTrue(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "t", type: "text", style: ["message": "{{ promo_code }}"]), changed: promo))
        XCTAssertTrue(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "b", type: "button", style: ["copyText": "{{wheel_prize}}"]), changed: promo))
        XCTAssertTrue(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "p", type: "promoCode", style: [:]), changed: promo), "personal by default")
        XCTAssertFalse(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "p", type: "promoCode", style: ["promoSource": "static"]), changed: promo))
        XCTAssertFalse(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "p", type: "promoCode", style: [:]), changed: ["wheel_prize"]))
        XCTAssertFalse(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "t", type: "text", style: ["message": "{{promo_code}}"]), changed: ["wheel_prize"]))
        XCTAssertFalse(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "f", type: "form", style: ["formSuccessMessage": "{{promo_code}}"]), changed: promo),
                       "a form keeps what was typed and its success screen")
        XCTAssertFalse(PopupV3Elements.dependsOnRuntime(PopupV3Element(id: "w", type: "wheel", style: ["wheelResultTemplate": "{{promo_code}}"]), changed: promo))
    }

    // MARK: - Engine

    private func start(_ popups: [PopupV3?], backend: PopupsWheelBackend, presenter: PopupsTestPresenter, testMode: Bool = false) -> PopupsV3Engine {
        backend.list = .list(PopupsV3List(ttl: 300, popups: popups.compactMap { $0 }))
        let frequency = PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" }, testMode: { testMode })
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency, sid: { "SID-1" }, images: PopupsTestImages())
        engine.testMode = testMode
        engine.enabled = true
        engine.initFinished(flag: true)
        engines.append(engine)
        return engine
    }

    private func wheelDesign() -> [String: Any] {
        ["rows": [["id": "r1", "columns": [100]]],
         "elements": [["id": "w1", "type": "wheel", "rowId": "r1", "partIndex": 0, "style": ["wheelSectors": Self.sectors]]]]
    }

    func test_the_engine_spins_on_the_server_and_sends_prize() throws {
        let backend = PopupsWheelBackend()
        let presenter = PopupsTestPresenter()
        _ = start([PopupsTestDesigns.popup(81, ["design": wheelDesign()])], backend: backend, presenter: presenter, testMode: true)
        let shown = try XCTUnwrap(presenter.open[81])
        let wheels = try XCTUnwrap(shown.wheels, "every show has its wheels")
        let sdkActions = PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: nil, popupId: 81, onEvent: shown.onEvent)
        let ctx = PopupV3RenderContext(runtime: shown.runtime, texts: .en, screenSize: CGSize(width: 390, height: 844), clock: clock, wheels: wheels,
                                       actions: sdkActions)
        let view = try XCTUnwrap(PopupV3Elements.make(shown.design.rows[0].cells[0].elements[0], context: ctx) as? PopupV3WheelView)
        view.tap()
        XCTAssertEqual(backend.spins.map(\.popupId), [81])
        XCTAssertEqual(backend.spins.map(\.elementId), ["w1"])
        XCTAssertEqual(backend.spins.map(\.testMode), [true])
        backend.answer(.spin(PopupV3WheelSpin(sectorId: "b", sectorIndex: 1, prizeType: "promo", prize: "SALE-1", isRepeat: true)))
        XCTAssertEqual(backend.names(81), ["show", "prize"])
        withExtendedLifetime(sdkActions) {}
    }

    func test_closing_the_popup_drops_the_wheel() throws {
        let backend = PopupsWheelBackend()
        let presenter = PopupsTestPresenter()
        _ = start([PopupsTestDesigns.popup(81, ["design": wheelDesign()])], backend: backend, presenter: presenter)
        let shown = try XCTUnwrap(presenter.open[81])
        let wheels = try XCTUnwrap(shown.wheels)
        let sdkActions = PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: nil, popupId: 81, onEvent: shown.onEvent)
        let ctx = PopupV3RenderContext(runtime: [:], texts: .en, screenSize: CGSize(width: 390, height: 844), clock: clock, wheels: wheels,
                                       actions: sdkActions)
        let view = try XCTUnwrap(PopupV3Elements.make(shown.design.rows[0].cells[0].elements[0], context: ctx) as? PopupV3WheelView)
        view.tap()
        presenter.close(81)
        XCTAssertTrue(wheels.isDisposed)
        backend.answer(.spin(PopupV3WheelSpin(sectorIndex: 1, prize: "Gift")))
        clock.advance(to: 20)
        XCTAssertEqual(backend.names(81), ["show", "close"], "no prize after the close")
        XCTAssertTrue(view.result.isHidden)
        withExtendedLifetime(sdkActions) {}
    }

    func test_the_window_and_the_banner_draw_the_wheel() throws {
        let popup = try XCTUnwrap(PopupsTestDesigns.popup(81, ["design": wheelDesign()]))
        let wheels = PopupV3WheelSession(clock: clock) { _, _ in }
        let presentation = PopupV3Presentation(popup: popup, design: PopupV3Design(json: popup.design, layout: popup.layout), runtime: [:],
                                               onEvent: { _, _ in }, onClose: {}, wheels: wheels)
        let actions = PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: nil, popupId: 81) { _, _ in }
        let controller = PopupV3ViewController(presentation: presentation, actions: actions, hostStatusBar: nil, clock: clock)
        let cell = try XCTUnwrap(controller.frameView.grid.rowViews.first?.cellViews.first)
        XCTAssertTrue(cell.elementViews.first is PopupV3WheelView)

        let banner = try XCTUnwrap(PopupsTestDesigns.banner(82, ["design": wheelDesign()]))
        let page = PopupV3BannerPage(popup: banner, design: PopupV3Design(json: banner.design, layout: .inline), runtime: [:], actions: actions,
                                     screenSize: CGSize(width: 390, height: 844), wheels: wheels)
        XCTAssertTrue(page.frameView.grid.rowViews.first?.cellViews.first?.elementViews.first is PopupV3WheelView)
    }
}
