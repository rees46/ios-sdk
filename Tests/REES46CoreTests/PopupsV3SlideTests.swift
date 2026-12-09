//
//  PopupsV3SlideTests.swift
//  REES46CoreTests
//
//  DEV-4953: the carousel element `slide` of popups v3 — parsing and defaults, safe links and the
//  `buttonHref → linkHref` fallback, the swipe at the edges, arrows and autoplay in a circle, the
//  autoplay off after a manual switch, `click` only for links, `close` by its button.
//

import XCTest
import UIKit
@testable import REES46

/// What elements ask of a popup, recorded.
final class PopupsTestActions: PopupV3Actions {
    var sdk: PersonalizationSDK? { nil }
    private(set) var events: [String] = []
    private(set) var links: [String] = []
    private(set) var closes = 0

    func open(_ link: String) { links.append(link) }
    func product(_ product: PersonalizationProduct) {}
    func copy(_ text: String, toast: String?) {}
    func event(_ name: String, channel: String?) { events.append(name) }
    func close() {
        closes += 1
        events.append("close")
    }
    func subscribe(email: String, consents: [String], completion: @escaping (Bool) -> Void) { completion(true) }
    func saveProfile(_ profile: PopupV3Profile, completion: @escaping (Bool) -> Void) { completion(true) }
    func addToSegment(_ id: String, completion: @escaping (Bool) -> Void) { completion(true) }
    func review(kind: PersonalizationStoryPoll.Scale, body: [String: Any], completion: @escaping (Bool) -> Void) { completion(true) }
    func relayout() {}
}

final class PopupsV3SlideTests: XCTestCase {

    private var clock: PopupsTestClock!
    private var actions: PopupsTestActions!
    private var context: PopupV3RenderContext!

    override func setUp() {
        super.setUp()
        clock = PopupsTestClock()
        actions = PopupsTestActions()
        context = PopupV3RenderContext(runtime: [:], texts: .en, screenSize: CGSize(width: 390, height: 844), clock: clock, actions: actions)
    }

    private func element(_ style: [String: Any], statics: [String: String] = [:]) -> PopupV3Element {
        PopupV3Element(id: "s1", type: "slide", style: style, statics: statics)
    }

    private func three(_ extra: [String: Any] = [:]) -> [String: Any] {
        var style: [String: Any] = ["slides": [
            ["message": "One", "buttonText": "Next", "buttonAction": "next"],
            ["message": "Two", "linkHref": "https://example.com/two", "buttonText": "Buy", "buttonAction": "link"],
            ["message": "Three", "buttonText": "Done", "buttonAction": "close"]
        ]]
        extra.forEach { style[$0.key] = $0.value }
        return style
    }

    private func view(_ style: [String: Any]) throws -> PopupV3SlideView {
        let spec = PopupV3SlideSpec(element(style))
        let view = PopupV3SlideView(spec: spec, context: context)
        view.frame = CGRect(x: 0, y: 0, width: 320, height: spec.height + (spec.showsDots ? PopupV3SlideView.dotsHeight : 0))
        view.layoutIfNeeded()
        return view
    }

    /// The targets of `touchUpInside` directly: `sendActions` needs a window on the newer systems.
    private func press(_ control: UIControl) {
        control.allTargets.compactMap { $0 as? PopupV3ControlTarget }.forEach { $0.fire() }
    }

    // MARK: - Spec

    func test_the_defaults_of_the_carousel() {
        let spec = PopupV3SlideSpec(element(three()))
        XCTAssertEqual(spec.slides.count, 3)
        XCTAssertEqual(spec.height, 220)
        XCTAssertTrue(spec.autoplay)
        XCTAssertEqual(spec.interval, 4)
        XCTAssertTrue(spec.showsArrows)
        XCTAssertTrue(spec.showsDots)
        XCTAssertEqual(spec.fit, .cover)
        XCTAssertEqual(spec.background.hex, "#0f172aff")
        XCTAssertEqual(spec.textColor.hex, "#ffffffff")
        XCTAssertEqual(spec.radius, 12)
        XCTAssertEqual(spec.borderWidth, 0)
        XCTAssertEqual(spec.messageAlign, .center)
        XCTAssertEqual(spec.messageFontSize, 16)
        XCTAssertEqual(spec.messageFontWeight, 600)
        XCTAssertEqual(spec.buttonStyle.background.hex, "#ffffffff")
        XCTAssertEqual(spec.buttonStyle.textColor.hex, "#0f172aff")
        XCTAssertEqual(spec.buttonStyle.radius, 10)
        let box = element(three()).box
        XCTAssertTrue(box.background.isTransparent, "the carousel paints its own background")
        XCTAssertEqual(box.borderWidth, 0)
        XCTAssertEqual(box.paddingX, 0)
        XCTAssertTrue(element([:]).stretches)
    }

    func test_the_bounds_and_the_flags() {
        let spec = PopupV3SlideSpec(element(three([
            "slideHeight": 40, "slideIntervalMs": 300, "slideAutoplay": false, "slideShowArrows": false,
            "imageObjectFit": "contain", "messageFontSize": 20, "fontWeight": 700, "messageAlign": "left", "borderRadius": 0
        ])))
        XCTAssertEqual(spec.height, 80, "not lower than 80")
        XCTAssertEqual(spec.interval, 1, "not faster than 1 s")
        XCTAssertFalse(spec.autoplay)
        XCTAssertFalse(spec.showsArrows)
        XCTAssertTrue(spec.showsDots)
        XCTAssertEqual(spec.fit, .contain)
        XCTAssertEqual(spec.messageFontSize, 20)
        XCTAssertEqual(spec.messageFontWeight, 700)
        XCTAssertEqual(spec.messageAlign, .left)
        XCTAssertEqual(spec.radius, 0)
        let single = PopupV3SlideSpec(element(["slides": [["message": "Only"]]]))
        XCTAssertFalse(single.showsArrows, "arrows and dots need two slides")
        XCTAssertFalse(single.showsDots)
        let many = PopupV3SlideSpec(element(["slides": (1...15).map { ["message": "S\($0)"] } + ["not a slide"]]))
        XCTAssertEqual(many.slides.count, 12)
    }

    func test_the_buttons_and_the_links_of_slides() {
        let spec = PopupV3SlideSpec(element(["slides": [
            ["linkHref": "https://shop.test/a", "buttonText": "Go"],
            ["linkHref": "https://shop.test/b", "buttonText": "Own", "buttonHref": "https://shop.test/own"],
            ["buttonText": "Nowhere", "buttonAction": "link"],
            ["buttonText": "  ", "buttonAction": "close"],
            ["buttonText": "Odd", "buttonAction": "jump", "buttonHref": "mailto:a@b.c"],
            ["linkHref": "javascript:alert(1)", "buttonText": "X", "buttonHref": "data:text/html,1"],
            ["linkHref": "vbscript:x", "imageUrl": "file:///etc/hosts"],
            ["linkHref": "file:///etc/hosts"],
            ["linkHref": "tel:+79990000000", "imageUrl": "https://cdn.test/1.png", "imageAlt": "Sale", "message": " Hi "],
            ["linkHref": "{{link}}", "buttonText": "App", "buttonAction": "next"]
        ]], statics: ["link": "https://shop.test/web", "link_ios": "shop://sale"]))
        let slides = spec.slides
        XCTAssertEqual(slides[0].buttonLink, "https://shop.test/a", "buttonHref → linkHref")
        XCTAssertEqual(slides[0].buttonAction, .link)
        XCTAssertEqual(slides[1].buttonLink, "https://shop.test/own")
        XCTAssertNil(slides[2].buttonText, "a link button without an address is not drawn")
        XCTAssertFalse(slides[3].hasButton, "an empty caption — no button")
        XCTAssertEqual(slides[4].buttonAction, .link, "an unknown action is a link")
        XCTAssertEqual(slides[4].buttonLink, "mailto:a@b.c")
        XCTAssertNil(slides[5].link)
        XCTAssertNil(slides[5].buttonText, "unsafe schemes are not opened")
        XCTAssertNil(slides[6].link)
        XCTAssertNil(slides[6].imageUrl)
        XCTAssertNil(slides[7].link, "file: is not opened")
        XCTAssertEqual(slides[8].link, "tel:+79990000000")
        XCTAssertEqual(slides[8].imageUrl, "https://cdn.test/1.png")
        XCTAssertEqual(slides[8].imageAlt, "Sale")
        XCTAssertEqual(slides[8].message, "Hi")
        XCTAssertFalse(slides[8].isTextOnly)
        XCTAssertEqual(slides[9].link, "shop://sale", "platform links come from the design variables")
        XCTAssertNil(slides[9].buttonLink)
        XCTAssertTrue(slides[9].hasButton)
    }

    func test_the_swipe_does_not_wrap_at_the_edges() {
        XCTAssertEqual(PopupV3SlideSpec.swipeTarget(index: 0, count: 3, dx: -60, dy: 10), 1)
        XCTAssertEqual(PopupV3SlideSpec.swipeTarget(index: 1, count: 3, dx: 60, dy: 10), 0)
        XCTAssertNil(PopupV3SlideSpec.swipeTarget(index: 0, count: 3, dx: 60, dy: 0), "no wrap at the first slide")
        XCTAssertNil(PopupV3SlideSpec.swipeTarget(index: 2, count: 3, dx: -60, dy: 0), "no wrap at the last slide")
        XCTAssertNil(PopupV3SlideSpec.swipeTarget(index: 0, count: 3, dx: -39, dy: 0), "40 at least")
        XCTAssertNil(PopupV3SlideSpec.swipeTarget(index: 0, count: 3, dx: -50, dy: 80), "more than the vertical move")
    }

    // MARK: - View

    func test_a_carousel_without_slides_is_not_drawn_and_is_a_known_element() {
        XCTAssertTrue(PopupV3Elements.types.contains("slide"))
        XCTAssertNil(PopupV3Elements.make(element(["slides": []]), context: context))
        XCTAssertNotNil(PopupV3Elements.make(element(three()), context: context))
        let design = PopupV3Design(json: [
            "rows": [["id": "r1", "columns": [100]]],
            "elements": [["id": "s1", "type": "slide", "rowId": "r1", "partIndex": 0, "style": three()]]
        ])
        XCTAssertEqual(design.elements.map(\.type), ["slide"], "the design keeps the carousel")
    }

    func test_the_layout_of_the_carousel() throws {
        let carousel = try view(three())
        XCTAssertEqual(carousel.pages.count, 3)
        XCTAssertEqual(carousel.arrows.count, 2)
        XCTAssertEqual(carousel.dots.count, 3)
        XCTAssertEqual(carousel.viewport.bounds.height, 220)
        XCTAssertEqual(carousel.systemLayoutSizeFitting(CGSize(width: 320, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height,
                       220 + PopupV3SlideView.dotsHeight, accuracy: 0.5)
        XCTAssertEqual(carousel.pages[1].frame.minX, 320)
        XCTAssertEqual(carousel.dots[0].bounds.width, 16, "the active dot is wider")
        XCTAssertEqual(carousel.dots[1].bounds.width, 8)
        XCTAssertEqual(carousel.dots[0].backgroundColor, CSSColor.white.uiColor, "of the text color")
        XCTAssertNotNil(carousel.pages[0].button)
        XCTAssertNotNil(carousel.pages[0].caption)
        let single = try view(["slides": [["message": "Only"]], "slideHeight": 120])
        XCTAssertTrue(single.arrows.isEmpty)
        XCTAssertTrue(single.dots.isEmpty)
        XCTAssertFalse(single.isAutoplaying, "one slide does not play")
    }

    func test_arrows_and_autoplay_go_in_a_circle_and_navigation_is_no_click() throws {
        let carousel = try view(three())
        XCTAssertTrue(carousel.isAutoplaying)
        clock.advance(to: 4)
        XCTAssertEqual(carousel.index, 1)
        clock.advance(to: 8)
        XCTAssertEqual(carousel.index, 2)
        clock.advance(to: 12)
        XCTAssertEqual(carousel.index, 0, "autoplay goes in a circle")
        carousel.previous()
        XCTAssertEqual(carousel.index, 2, "the arrows go in a circle")
        XCTAssertFalse(carousel.isAutoplaying, "a manual switch stops the autoplay")
        clock.advance(to: 60)
        XCTAssertEqual(carousel.index, 2)
        carousel.next()
        XCTAssertEqual(carousel.index, 0)
        carousel.select(1)
        XCTAssertEqual(carousel.index, 1)
        carousel.setNeedsLayout()
        carousel.layoutIfNeeded()
        XCTAssertEqual(carousel.dots[1].bounds.width, 16)
        XCTAssertTrue(actions.events.isEmpty, "arrows and dots are no clicks")
    }

    func test_a_dot_and_next_stop_the_autoplay() throws {
        let byDot = try view(three())
        press(byDot.dots[2])
        XCTAssertEqual(byDot.index, 2)
        XCTAssertTrue(byDot.autoplayStopped)
        let byNext = try view(three())
        press(try XCTUnwrap(byNext.pages[0].button))
        XCTAssertEqual(byNext.index, 1)
        XCTAssertTrue(byNext.autoplayStopped)
        XCTAssertTrue(actions.events.isEmpty, "next is no click")
        let off = try view(three(["slideAutoplay": false]))
        XCTAssertFalse(off.isAutoplaying)
        clock.advance(to: 30)
        XCTAssertEqual(off.index, 0)
    }

    func test_the_swipe_of_a_bottom_sheet_waits_for_the_carousel() throws {
        let carousel = try view(three())
        let sheet = UIView()
        sheet.addSubview(carousel)
        let dismiss = UIPanGestureRecognizer()
        sheet.addGestureRecognizer(dismiss)
        XCTAssertTrue(carousel.gestureRecognizer(carousel.pan, shouldBeRequiredToFailBy: dismiss),
                      "a horizontal swipe on the carousel does not start the swipe-close of the sheet")
        let elsewhere = UIPanGestureRecognizer()
        UIView().addGestureRecognizer(elsewhere)
        XCTAssertFalse(carousel.gestureRecognizer(carousel.pan, shouldBeRequiredToFailBy: elsewhere))
        XCTAssertFalse(carousel.gestureRecognizer(carousel.pan, shouldBeRequiredToFailBy: UITapGestureRecognizer()))
    }

    func test_next_on_the_last_slide_does_nothing() throws {
        let carousel = try view(["slides": [["message": "A"], ["message": "B", "buttonText": "Next", "buttonAction": "next"]]])
        carousel.select(1)
        press(try XCTUnwrap(carousel.pages[1].button))
        XCTAssertEqual(carousel.index, 1)
    }

    func test_links_send_click_and_close_sends_close() throws {
        let carousel = try view(three())
        carousel.select(1)
        carousel.pages[1].tapped()
        XCTAssertEqual(actions.events, ["click"])
        XCTAssertEqual(actions.links, ["https://example.com/two"])
        press(try XCTUnwrap(carousel.pages[1].button))
        XCTAssertEqual(actions.events, ["click", "click"])
        XCTAssertEqual(actions.links, ["https://example.com/two", "https://example.com/two"])
        carousel.select(2)
        press(try XCTUnwrap(carousel.pages[2].button))
        XCTAssertEqual(actions.events, ["click", "click", "close"])
        XCTAssertEqual(actions.closes, 1)
    }

    func test_the_autoplay_stops_once_the_popup_is_closed() throws {
        let carousel = try view(three())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.addSubview(carousel)
        window.isHidden = false
        carousel.removeFromSuperview()
        window.isHidden = true
        XCTAssertFalse(carousel.isAutoplaying)
        clock.advance(to: 20)
        XCTAssertEqual(carousel.index, 0)
    }

    func test_the_images_of_slides_are_loaded_ahead() {
        let design = PopupV3Design(json: [
            "rows": [["id": "r1", "columns": [100]]],
            "elements": [["id": "s1", "type": "slide", "rowId": "r1", "partIndex": 0, "style": ["slides": [
                ["imageUrl": "https://cdn.test/1.png"], ["imageUrl": "https://cdn.test/2.png"], ["message": "text"]
            ]]]]
        ])
        XCTAssertEqual(PopupsV3Preload.imageUrls(design), ["https://cdn.test/1.png", "https://cdn.test/2.png"])
    }
}
