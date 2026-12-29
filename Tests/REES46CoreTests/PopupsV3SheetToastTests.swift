//
//  PopupsV3SheetToastTests.swift
//  REES46CoreTests
//
//  DEV-4952: the layouts `bottom_sheet` and `toast` of popups v3 — parsing, the frame defaults and
//  `autoHideSeconds`, the geometry with the safe area, the slots (a sheet waits for a modal, one
//  toast over everything), the swipe threshold, the auto hide with its pause, `close` on every way.
//

import XCTest
import UIKit
@testable import REES46

/// Slots of the windows, as the window presenter has them, without windows.
final class PopupsSlotsPresenter: PopupsV3Presenting {
    let slots = PopupV3Slots()
    private(set) var open: [Int: PopupV3Presentation] = [:]
    private(set) var shown: [Int] = []

    init() { slots.legacyOpen = { false } }

    func isOpen(_ id: Int) -> Bool { slots.isOpen(id) }

    func canOpen(_ popup: PopupV3) -> (ok: Bool, reason: String?) { slots.canOpen(popup) }

    func present(_ presentation: PopupV3Presentation, completion: @escaping (Bool) -> Void) {
        slots.reserve(presentation.popup)
        open[presentation.popup.id] = presentation
        shown.append(presentation.popup.id)
        completion(true)
    }

    func close(_ id: Int) {
        guard let presentation = open.removeValue(forKey: id) else { return }
        slots.release(presentation.popup)
        presentation.onEvent("close", nil)
        presentation.onClose()
    }
}

final class PopupsV3SheetToastTests: XCTestCase {

    private var clock: PopupsTestClock!
    private var backend: PopupsTestBackend!
    private var defaults: UserDefaults!
    private var suite = ""
    private var engines: [PopupsV3Engine] = []
    private var reduceMotion: (() -> Bool)!
    private var announce: ((String) -> Void)!

    override func setUp() {
        super.setUp()
        clock = PopupsTestClock()
        backend = PopupsTestBackend()
        suite = "popups-v3-sheet-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        reduceMotion = PopupV3ViewController.reduceMotion
        announce = PopupV3ViewController.announce
        // Closing without an animation: the window goes at once.
        PopupV3ViewController.reduceMotion = { true }
    }

    override func tearDown() {
        PopupV3ViewController.reduceMotion = reduceMotion
        PopupV3ViewController.announce = announce
        engines = []
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func popup(_ id: Int, _ layout: String, placement: String = "bottom", frame: [String: Any]? = nil) -> PopupV3? {
        var design = PopupsTestDesigns.text("Popup \(id)")
        if let frame { design["frameStyle"] = frame }
        return PopupsTestDesigns.popup(id, ["layout": layout, "placement": placement, "design": design])
    }

    private func start(_ popups: [PopupV3?], presenter: PopupsV3Presenting) -> PopupsV3Engine {
        backend.list = .list(PopupsV3List(ttl: 300, popups: popups.compactMap { $0 }))
        let frequency = PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" }, testMode: { false })
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency, sid: { "SID-1" }, images: PopupsTestImages())
        engine.enabled = true
        engine.initFinished(flag: true)
        engines.append(engine)
        return engine
    }

    private func controller(_ popup: PopupV3, events: @escaping (String) -> Void = { _ in }, onClosed: @escaping () -> Void = {}) -> PopupV3ViewController {
        let presentation = PopupV3Presentation(
            popup: popup, design: PopupV3Design(json: popup.design, layout: popup.layout), runtime: [:],
            onEvent: { event, _ in events(event) }, onClose: {}
        )
        let actions = PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: nil, popupId: popup.id, onEvent: presentation.onEvent)
        let controller = PopupV3ViewController(presentation: presentation, actions: actions, hostStatusBar: nil,
                                               screenSize: CGSize(width: 390, height: 844), clock: clock)
        controller.onClosed = onClosed
        controller.loadViewIfNeeded()
        return controller
    }

    // MARK: - Model

    func test_the_layouts_and_their_placements() throws {
        let sheet = try XCTUnwrap(popup(1, "bottom_sheet", placement: "top"))
        XCTAssertEqual(sheet.layout, .bottomSheet)
        XCTAssertEqual(sheet.placement, .bottom, "a bottom sheet is always at the bottom")
        XCTAssertTrue(sheet.isModal)
        XCTAssertFalse(sheet.isToast)
        let top = try XCTUnwrap(popup(2, "toast", placement: "top"))
        XCTAssertEqual(top.layout, .toast)
        XCTAssertEqual(top.placement, .top)
        XCTAssertTrue(top.isToast)
        XCTAssertFalse(top.isModal)
        XCTAssertEqual(try XCTUnwrap(popup(3, "toast", placement: "bottom")).placement, .bottom)
        XCTAssertNil(popup(4, "bar"), "a layout unknown for mobile is still skipped")
    }

    func test_the_frame_defaults_of_a_bottom_sheet() {
        let frame = PopupV3FrameStyle(json: [:], layout: .bottomSheet)
        XCTAssertEqual(frame.width, 100)
        XCTAssertEqual(frame.widthMode, .percent)
        XCTAssertEqual(frame.maxWidth, 640)
        XCTAssertEqual(frame.borderRadius, 16)
        XCTAssertEqual(frame.borderWidth, 0)
        XCTAssertEqual(frame.offsetY, 0)
        XCTAssertEqual(frame.autoHideSeconds, 0, "only a toast hides itself")
        XCTAssertNil(frame.overlayEnabled, "the overlay is the layout's default")
        let own = PopupV3FrameStyle(json: ["width": 320, "widthMode": "px", "borderRadius": 4, "borderWidth": NSNull(), "overlayEnabled": false], layout: .bottomSheet)
        XCTAssertEqual(own.frameWidth(screenWidth: 390), 320)
        XCTAssertEqual(own.borderRadius, 4)
        XCTAssertEqual(own.borderWidth, 0, "null takes the layout default")
        XCTAssertEqual(own.overlayEnabled, false)
    }

    func test_the_frame_defaults_of_a_toast_and_its_auto_hide() {
        let frame = PopupV3FrameStyle(json: [:], layout: .toast)
        XCTAssertEqual(frame.frameWidth(screenWidth: 1024), 360)
        XCTAssertNil(frame.maxWidth)
        XCTAssertEqual(frame.borderRadius, 12)
        XCTAssertEqual(frame.padding, 16)
        XCTAssertEqual(frame.autoHideSeconds, 5)
        func seconds(_ value: Any) -> TimeInterval { PopupV3FrameStyle(json: ["autoHideSeconds": value], layout: .toast).autoHideSeconds }
        XCTAssertEqual(seconds(NSNull()), 5, "null — 5")
        XCTAssertEqual(seconds(""), 5)
        XCTAssertEqual(seconds(0), 0, "0 — never")
        XCTAssertEqual(seconds(12), 12)
        XCTAssertEqual(seconds("7"), 7)
        XCTAssertEqual(seconds(3.7), 3, "whole seconds")
        XCTAssertEqual(seconds(75), 60)
        XCTAssertEqual(seconds(-3), 0)
        XCTAssertEqual(PopupV3FrameStyle(json: ["autoHideSeconds": 9], layout: .modal).autoHideSeconds, 0)
        // Other layouts keep their own defaults.
        let modal = PopupV3FrameStyle(json: [:])
        XCTAssertEqual(modal.frameWidth(screenWidth: 400), 368)
        XCTAssertEqual(modal.borderRadius, 16)
        XCTAssertEqual(PopupV3FrameStyle(json: [:], layout: .inline).borderRadius, 12)
    }

    func test_the_engine_draws_a_toast_with_its_layout_defaults() throws {
        let presenter = PopupsTestPresenter()
        _ = start([popup(1, "toast")], presenter: presenter)
        XCTAssertEqual(presenter.open[1]?.design.frame.autoHideSeconds, 5)
        XCTAssertEqual(presenter.open[1]?.design.frame.borderRadius, 12)
    }

    // MARK: - Geometry

    func test_a_bottom_sheet_stands_at_the_bottom_with_the_safe_area_inside() {
        let safe = UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        let style = PopupV3FrameStyle(json: [:], layout: .bottomSheet)
        let phone = PopupV3Geometry(layout: .bottomSheet, placement: .bottom, style: style, bounds: CGSize(width: 390, height: 844), safe: safe)
        XCTAssertEqual(phone.width, 390)
        XCTAssertEqual(phone.anchorY, 844, "the bottom of the frame is the bottom of the screen")
        XCTAssertEqual(phone.bottomExtra, 34, "the content stays above the home indicator")
        XCTAssertEqual(phone.maxHeight, 844 * 0.9, accuracy: 0.01)
        XCTAssertEqual(phone.radius, 16)
        let tablet = PopupV3Geometry(layout: .bottomSheet, placement: .bottom, style: style, bounds: CGSize(width: 1024, height: 1366), safe: .zero)
        XCTAssertEqual(tablet.width, 640)
        XCTAssertEqual(tablet.centerX, 512)
        let lifted = PopupV3Geometry(layout: .bottomSheet, placement: .bottom, style: PopupV3FrameStyle(json: ["offsetY": 10], layout: .bottomSheet),
                                     bounds: CGSize(width: 390, height: 844), safe: safe)
        XCTAssertEqual(lifted.anchorY, 834)
        let typing = PopupV3Geometry(layout: .bottomSheet, placement: .bottom, style: style, bounds: CGSize(width: 390, height: 844), safe: safe, keyboard: 300)
        XCTAssertEqual(typing.anchorY, 544, "above the keyboard")
        XCTAssertEqual(typing.bottomExtra, 0)
        XCTAssertEqual(typing.maxHeight, 844 - 47 - 300)
    }

    func test_a_toast_stands_at_its_edge() {
        let safe = UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        let style = PopupV3FrameStyle(json: [:], layout: .toast)
        let screen = CGSize(width: 390, height: 844)
        let top = PopupV3Geometry(layout: .toast, placement: .top, style: style, bounds: screen, safe: safe)
        XCTAssertEqual(top.width, 358, "without its own maxWidth — not wider than the screen without 32")
        XCTAssertEqual(top.anchorY, 47 + 20)
        XCTAssertEqual(top.centerX, 195)
        XCTAssertEqual(top.bottomExtra, 0)
        let bottom = PopupV3Geometry(layout: .toast, placement: .bottom, style: style, bounds: screen, safe: safe)
        XCTAssertEqual(bottom.anchorY, 844 - 34 - 20, "the offset from the bottom counts the safe area")
        let narrow = PopupV3Geometry(layout: .toast, placement: .top, style: PopupV3FrameStyle(json: ["maxWidth": 300, "maxWidthMode": "px", "offsetY": 0], layout: .toast),
                                     bounds: CGSize(width: 1024, height: 1366), safe: .zero)
        XCTAssertEqual(narrow.width, 300)
        XCTAssertEqual(narrow.anchorY, 0)
    }

    // MARK: - Slots

    func test_a_bottom_sheet_takes_the_slot_of_a_modal_and_a_toast_has_its_own() throws {
        let slots = PopupV3Slots()
        slots.legacyOpen = { false }
        let modal = try XCTUnwrap(PopupsTestDesigns.popup(1))
        let sheet = try XCTUnwrap(popup(2, "bottom_sheet"))
        let toast = try XCTUnwrap(popup(3, "toast", placement: "top"))
        let second = try XCTUnwrap(popup(4, "toast"))
        let banner = try XCTUnwrap(popup(5, "banner", placement: "top"))
        slots.reserve(modal)
        XCTAssertEqual(slots.canOpen(sheet).reason, "another modal is open")
        XCTAssertTrue(slots.canOpen(toast).ok, "a toast does not wait for a modal")
        slots.reserve(toast)
        XCTAssertEqual(slots.canOpen(second).reason, "another toast is open")
        XCTAssertTrue(slots.canOpen(banner).ok, "the top banner is not the toast's slot")
        slots.release(modal)
        XCTAssertTrue(slots.canOpen(sheet).ok)
        slots.reserve(sheet)
        XCTAssertEqual(slots.canOpen(modal).reason, "another modal is open", "a modal waits for a bottom sheet")
        slots.release(toast)
        XCTAssertTrue(slots.canOpen(second).ok)
        slots.reset()
    }

    func test_a_bottom_sheet_keeps_old_popups_waiting_and_a_toast_does_not() throws {
        let slots = PopupV3Slots()
        slots.legacyOpen = { true }
        let sheet = try XCTUnwrap(popup(1, "bottom_sheet"))
        let toast = try XCTUnwrap(popup(2, "toast"))
        XCTAssertEqual(slots.canOpen(sheet).reason, "an old popup is open")
        XCTAssertTrue(slots.canOpen(toast).ok)
        slots.legacyOpen = { false }
        slots.reserve(toast)
        XCTAssertFalse(PopupV3Slots.isModalOpen)
        slots.reserve(sheet)
        XCTAssertTrue(PopupV3Slots.isModalOpen, "old popups wait for a bottom sheet")
        slots.release(sheet)
        XCTAssertFalse(PopupV3Slots.isModalOpen)
        slots.reset()
    }

    func test_the_engine_queues_a_bottom_sheet_behind_a_modal_and_a_toast_behind_a_toast() {
        let presenter = PopupsSlotsPresenter()
        _ = start([PopupsTestDesigns.popup(1), popup(2, "bottom_sheet"), popup(3, "toast"), popup(4, "toast", placement: "top")], presenter: presenter)
        XCTAssertEqual(presenter.shown, [1, 3], "the toast comes with the modal, the sheet and the second toast wait")
        presenter.close(3)
        XCTAssertEqual(presenter.shown, [1, 3, 4])
        presenter.close(1)
        XCTAssertEqual(presenter.shown, [1, 3, 4, 2], "the bottom sheet comes once the modal is closed")
        XCTAssertEqual(backend.count(3, "close"), 1)
        presenter.slots.reset()
    }

    func test_a_toast_window_is_above_modals_and_banners() throws {
        let toast = PopupV3ViewController.windowLevel(try XCTUnwrap(popup(1, "toast")))
        let sheet = PopupV3ViewController.windowLevel(try XCTUnwrap(popup(2, "bottom_sheet")))
        let modal = PopupV3ViewController.windowLevel(try XCTUnwrap(PopupsTestDesigns.popup(3)))
        let banner = PopupV3ViewController.windowLevel(try XCTUnwrap(popup(4, "banner")))
        XCTAssertGreaterThan(toast, modal)
        XCTAssertEqual(sheet, modal)
        XCTAssertGreaterThan(modal, banner)
    }

    // MARK: - Overlay and blocking

    func test_the_overlay_and_the_blocking_by_default_and_explicit() throws {
        let sheet = controller(try XCTUnwrap(popup(1, "bottom_sheet")))
        XCTAssertTrue(sheet.hasOverlay)
        XCTAssertTrue(sheet.blocksOutside)
        XCTAssertTrue(sheet.view.accessibilityViewIsModal, "a sheet with an overlay is a modal dialog")
        let open = controller(try XCTUnwrap(popup(2, "bottom_sheet", frame: ["overlayEnabled": false])))
        XCTAssertFalse(open.hasOverlay)
        XCTAssertFalse(open.blocksOutside, "the lock follows the overlay without its key")
        let locked = controller(try XCTUnwrap(popup(3, "bottom_sheet", frame: ["overlayEnabled": false, "lockBackgroundScroll": true])))
        XCTAssertTrue(locked.blocksOutside)
        let toast = controller(try XCTUnwrap(popup(4, "toast")))
        XCTAssertFalse(toast.hasOverlay)
        XCTAssertFalse(toast.blocksOutside, "the app stays usable under a toast")
        XCTAssertFalse(toast.view.accessibilityViewIsModal)
        let dimmed = controller(try XCTUnwrap(popup(5, "toast", frame: ["overlayEnabled": true])))
        XCTAssertTrue(dimmed.hasOverlay)
        XCTAssertTrue(dimmed.blocksOutside)
    }

    func test_a_bottom_sheet_rounds_its_top_corners_only() throws {
        let sheet = controller(try XCTUnwrap(popup(1, "bottom_sheet")))
        XCTAssertEqual(sheet.frameView.layer.maskedCorners, [.layerMinXMinYCorner, .layerMaxXMinYCorner])
        XCTAssertFalse(sheet.frameView.scrollView.bounces)
        let modal = controller(try XCTUnwrap(PopupsTestDesigns.popup(2)))
        XCTAssertEqual(modal.frameView.layer.maskedCorners, [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner])
    }

    // MARK: - Swipe

    private final class TestPan: UIPanGestureRecognizer {
        var phase: UIGestureRecognizer.State = .possible
        var movement: CGPoint = .zero
        override var state: UIGestureRecognizer.State {
            get { phase }
            set { phase = newValue }
        }
        override func translation(in view: UIView?) -> CGPoint { movement }
    }

    func test_bottom_pan_drags_down_top_pan_drags_up_and_only_the_edge_closes_once() throws {
        for (layout, placement, direction) in [("toast", "bottom", CGFloat(1)), ("toast", "top", -1), ("bottom_sheet", "top", 1)] {
            var events: [String] = []
            var closed = 0
            let popup = try XCTUnwrap(popup(1, layout, placement: placement, frame: ["offsetY": 12, "autoHideSeconds": 5]))
            let vc = controller(popup, events: { events.append($0) }, onClosed: { closed += 1 })
            vc.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            vc.view.layoutIfNeeded()
            vc.appeared()
            let installed = try XCTUnwrap(vc.frameView.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            XCTAssertTrue(installed.delegate === vc)
            XCTAssertTrue(vc.gestureRecognizer(installed, shouldRecognizeSimultaneouslyWith: vc.frameView.scrollView.panGestureRecognizer))
            XCTAssertEqual(vc.geometry.anchorY, direction > 0 ? 832 : 12)
            let pan = TestPan()
            func drag(_ translation: CGPoint, ending: UIGestureRecognizer.State) {
                pan.phase = .began
                vc.swiped(pan)
                pan.movement = translation
                pan.phase = .changed
                vc.swiped(pan)
                XCTAssertEqual(vc.frameView.transform.ty, max(0, direction * translation.y) * direction)
                pan.phase = ending
                vc.swiped(pan)
            }
            drag(CGPoint(x: 0, y: -120 * direction), ending: .ended)
            drag(CGPoint(x: 200, y: 0), ending: .ended)
            drag(CGPoint(x: 0, y: 120 * direction), ending: .cancelled)
            XCTAssertTrue(events.isEmpty)
            XCTAssertEqual(vc.frameView.transform, .identity)
            drag(CGPoint(x: 0, y: 120 * direction), ending: .ended)
            XCTAssertEqual(events, ["close"], "the pan itself closes \(layout) at \(placement)")
            XCTAssertEqual(closed, 1)
            XCTAssertTrue(vc.isClosing)
            vc.close(sendingEvent: true)
            clock.advance(to: clock.now.timeIntervalSince(clock.start) + 10)
            XCTAssertEqual(events, ["close"])
            XCTAssertEqual(closed, 1)
        }
    }

    func test_bottom_toast_safe_area_keyboard_offset() {
        let style = PopupV3FrameStyle(json: ["offsetY": 7], layout: .toast)
        let safe = UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        let size = CGSize(width: 390, height: 844)
        let normal = PopupV3Geometry(layout: .toast, placement: .bottom, style: style, bounds: size, safe: safe)
        let typing = PopupV3Geometry(layout: .toast, placement: .bottom, style: style, bounds: size, safe: safe, keyboard: 300)
        XCTAssertEqual(normal.anchorY, 803)
        XCTAssertEqual(typing.anchorY, 537)
    }

    func test_toast_stays_paused_across_a_real_focus_transfer_until_both_fields_resign() throws {
        let host = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        host.rootViewController = UIViewController()
        host.makeKeyAndVisible()
        defer { host.isHidden = true }
        XCTAssertTrue(host.isKeyWindow)

        var events: [String] = []
        let vc = controller(try XCTUnwrap(popup(1, "toast", frame: ["autoHideSeconds": 5])), events: { events.append($0) })
        vc.show(over: host)
        defer { vc.close(sendingEvent: false) }
        func field(_ x: CGFloat) -> PopupV3TextField {
            let style = PopupV3InputStyle(background: .white, textColor: .black, borderColor: .black, radius: 4)
            let input = PopupV3TextField(style: style, fontSize: 14, paddingY: 4, placeholder: "")
            input.frame = CGRect(x: x, y: 0, width: 100, height: 40)
            vc.frameView.addSubview(input)
            return input
        }
        func finishEditingPass() {
            let settled = expectation(description: "editingEnded checks the new first responder on the next main turn")
            DispatchQueue.main.async { settled.fulfill() }
            wait(for: [settled], timeout: 2)
        }
        let first = field(10), second = field(120)
        clock.advance(to: 2)
        XCTAssertTrue(first.becomeFirstResponder())
        XCTAssertEqual(vc.autoHide?.focused, true)
        clock.advance(to: 10)
        XCTAssertTrue(second.becomeFirstResponder())
        finishEditingPass()
        XCTAssertTrue(second.isFirstResponder)
        XCTAssertEqual(vc.window?.isKeyWindow, true)
        XCTAssertEqual(vc.autoHide?.focused, true)
        clock.advance(to: 15)
        XCTAssertTrue(events.isEmpty)
        XCTAssertTrue(second.resignFirstResponder())
        finishEditingPass()
        XCTAssertTrue(host.isKeyWindow)
        XCTAssertEqual(vc.autoHide?.focused, false)
        clock.advance(to: 17.9)
        XCTAssertTrue(events.isEmpty)
        clock.advance(to: 18)
        XCTAssertEqual(events, ["close"])
    }

    func test_the_swipe_threshold() {
        XCTAssertTrue(PopupV3Swipe.closes(shift: 81, height: 400, elapsed: 1), "more than 80")
        XCTAssertFalse(PopupV3Swipe.closes(shift: 79, height: 400, elapsed: 1))
        XCTAssertTrue(PopupV3Swipe.closes(shift: 51, height: 200, elapsed: 1), "more than a quarter of the frame")
        XCTAssertFalse(PopupV3Swipe.closes(shift: 49, height: 200, elapsed: 1))
        XCTAssertTrue(PopupV3Swipe.closes(shift: 31, height: 400, elapsed: 0.05), "fast: 0.62 pt/ms")
        XCTAssertFalse(PopupV3Swipe.closes(shift: 31, height: 400, elapsed: 0.1), "0.31 pt/ms is slow")
        XCTAssertFalse(PopupV3Swipe.closes(shift: 30, height: 400, elapsed: 0.01), "a fast swipe needs more than 30")
        XCTAssertFalse(PopupV3Swipe.closes(shift: 0, height: 0, elapsed: 0))
    }

    func test_the_swipe_begins_vertically_towards_the_edge_at_the_end_of_the_scroll() {
        XCTAssertTrue(PopupV3ViewController.swipeBegins(velocity: CGPoint(x: 10, y: 300), towardsEdge: 1, atEdge: true))
        XCTAssertFalse(PopupV3ViewController.swipeBegins(velocity: CGPoint(x: 10, y: -300), towardsEdge: 1, atEdge: true), "a sheet goes down only")
        XCTAssertTrue(PopupV3ViewController.swipeBegins(velocity: CGPoint(x: 0, y: -300), towardsEdge: -1, atEdge: true), "a top toast goes up")
        XCTAssertFalse(PopupV3ViewController.swipeBegins(velocity: CGPoint(x: 400, y: 300), towardsEdge: 1, atEdge: true),
                       "a horizontal move is the carousel's")
        XCTAssertFalse(PopupV3ViewController.swipeBegins(velocity: CGPoint(x: 0, y: 300), towardsEdge: 1, atEdge: false),
                       "the content scrolls to its edge first")
    }

    func test_a_swipe_from_an_input_does_not_close() {
        let field = UITextField()
        let inner = UIView()
        field.addSubview(inner)
        XCTAssertTrue(PopupV3ViewController.isInput(field))
        XCTAssertTrue(PopupV3ViewController.isInput(inner))
        XCTAssertTrue(PopupV3ViewController.isInput(UITextView()))
        XCTAssertFalse(PopupV3ViewController.isInput(UIButton()))
        XCTAssertFalse(PopupV3ViewController.isInput(nil))
    }

    func test_the_edge_of_the_scroll() throws {
        let sheet = controller(try XCTUnwrap(popup(1, "bottom_sheet")))
        let frame = sheet.frameView
        XCTAssertTrue(frame.isScrolledToEdge(down: true), "content that does not scroll is at its edge")
        frame.scrollView.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        frame.scrollView.contentSize = CGSize(width: 300, height: 600)
        frame.scrollView.contentOffset = .zero
        XCTAssertTrue(frame.isScrolledToEdge(down: true))
        XCTAssertFalse(frame.isScrolledToEdge(down: false))
        frame.scrollView.contentOffset = CGPoint(x: 0, y: 150)
        XCTAssertFalse(frame.isScrolledToEdge(down: true))
        frame.scrollView.contentOffset = CGPoint(x: 0, y: 400)
        XCTAssertTrue(frame.isScrolledToEdge(down: false))
    }

    // MARK: - Auto hide

    func test_the_auto_hide_pauses_while_held_or_focused() {
        var fired = 0
        let timer = PopupV3AutoHide(seconds: 5, clock: clock) { fired += 1 }
        timer.start()
        XCTAssertTrue(timer.isRunning)
        clock.advance(to: 2)
        timer.held = true
        XCTAssertFalse(timer.isRunning)
        XCTAssertEqual(timer.remaining, 3, accuracy: 0.001)
        clock.advance(to: 20)
        XCTAssertEqual(fired, 0, "the finger holds the toast")
        timer.held = false
        clock.advance(to: 22.9)
        XCTAssertEqual(fired, 0)
        timer.focused = true
        clock.advance(to: 40)
        XCTAssertEqual(fired, 0, "the focus holds it too")
        timer.focused = false
        clock.advance(to: 40.2)
        XCTAssertEqual(fired, 1, "the time left goes on")
        clock.advance(to: 100)
        XCTAssertEqual(fired, 1)
    }

    func test_the_auto_hide_of_zero_and_a_stop() {
        var fired = 0
        let never = PopupV3AutoHide(seconds: 0, clock: clock) { fired += 1 }
        never.start()
        XCTAssertFalse(never.isRunning)
        let stopped = PopupV3AutoHide(seconds: 1, clock: clock) { fired += 1 }
        stopped.start()
        stopped.stop()
        stopped.held = false
        clock.advance(to: 10)
        XCTAssertEqual(fired, 0)
    }

    func test_a_toast_announces_itself_and_hides_with_close() throws {
        var spoken: [String] = []
        PopupV3ViewController.announce = { spoken.append($0) }
        var events: [String] = []
        var closed = 0
        let toast = controller(try XCTUnwrap(popup(1, "toast", frame: ["autoHideSeconds": 3])), events: { events.append($0) }, onClosed: { closed += 1 })
        toast.appeared()
        XCTAssertEqual(spoken, ["Popup 1"], "a toast is a live region")
        XCTAssertTrue(toast.autoHide?.isRunning == true)
        clock.advance(to: 2.9)
        XCTAssertTrue(events.isEmpty)
        clock.advance(to: 3)
        XCTAssertEqual(events, ["close"])
        XCTAssertTrue(toast.isClosing)
        XCTAssertEqual(closed, 1)
    }

    func test_a_toast_with_zero_seconds_stays_and_a_held_toast_waits() throws {
        let still = controller(try XCTUnwrap(popup(1, "toast", frame: ["autoHideSeconds": 0])))
        XCTAssertNil(still.autoHide)
        still.appeared()
        clock.advance(to: 120)
        XCTAssertFalse(still.isClosing)
        var events: [String] = []
        let held = controller(try XCTUnwrap(popup(2, "toast")), events: { events.append($0) })
        held.appeared()
        held.autoHide?.held = true
        clock.advance(to: 30)
        XCTAssertTrue(events.isEmpty)
        held.autoHide?.held = false
        clock.advance(to: 35)
        XCTAssertEqual(events, ["close"])
    }

    func test_a_sheet_does_not_hide_itself_nor_announce() throws {
        var spoken: [String] = []
        PopupV3ViewController.announce = { spoken.append($0) }
        let sheet = controller(try XCTUnwrap(popup(1, "bottom_sheet", frame: ["autoHideSeconds": 2])))
        XCTAssertNil(sheet.autoHide)
        sheet.appeared()
        clock.advance(to: 10)
        XCTAssertFalse(sheet.isClosing)
        XCTAssertTrue(spoken.isEmpty)
    }

    // MARK: - Close

    func test_close_is_sent_on_the_overlay_the_escape_and_a_button() throws {
        var events: [String] = []
        let sheet = controller(try XCTUnwrap(popup(1, "bottom_sheet")), events: { events.append($0) })
        sheet.tappedOutside()
        XCTAssertEqual(events, ["close"])
        sheet.tappedOutside()
        XCTAssertEqual(events, ["close"], "once")

        events = []
        let toast = controller(try XCTUnwrap(popup(2, "toast")), events: { events.append($0) })
        toast.tappedOutside()
        XCTAssertTrue(events.isEmpty, "a toast has no overlay")
        XCTAssertTrue(toast.frameView.accessibilityPerformEscape())
        XCTAssertEqual(events, ["close"], "the escape of VoiceOver closes, as Escape on the web")

        events = []
        let other = controller(try XCTUnwrap(popup(3, "toast")), events: { events.append($0) })
        other.actions.close()
        XCTAssertEqual(events, ["close"])
    }
}
