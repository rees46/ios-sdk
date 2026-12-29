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
    private(set) var relayouts = 0
    func relayout() { relayouts += 1 }
}

extension XCTestCase {
    /// Dispatch through UIKit in an application host. The standalone xctest agent
    /// has no UIApplication to dispatch target actions, even for a view in a window.
    func pressSlideControl(_ control: UIControl) {
        if control.window != nil, Bundle.main.bundleURL.pathExtension == "app" {
            control.sendActions(for: .touchUpInside)
        } else {
            control.allTargets.compactMap { $0 as? PopupV3ControlTarget }.forEach { $0.fire() }
        }
    }

    /// Prime the real synchronous cache path without making a network request.
    func cachedSlidePicture(_ height: CGFloat) throws -> String {
        let url = "https://cdn.test/\(UUID().uuidString).png"
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 320, height: height))
        let data = renderer.pngData { $0.fill(CGRect(x: 0, y: 0, width: 320, height: height)) }
        let cache = PersonalizationStoryMediaCache.shared
        cache.store(data, for: url)
        defer { try? FileManager.default.removeItem(at: cache.fileURL(for: url)) }
        let ready = expectation(description: "image cached")
        PersonalizationStoryImages.shared.load(url) { image in
            XCTAssertNotNil(image)
            ready.fulfill()
        }
        wait(for: [ready], timeout: 5)
        return url
    }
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
        pressSlideControl(byDot.dots[2])
        XCTAssertEqual(byDot.index, 2)
        XCTAssertTrue(byDot.autoplayStopped)
        let byNext = try view(three())
        pressSlideControl(try XCTUnwrap(byNext.pages[0].button))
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
        pressSlideControl(try XCTUnwrap(carousel.pages[1].button))
        XCTAssertEqual(carousel.index, 1)
    }

    func test_links_send_click_and_close_sends_close() throws {
        let carousel = try view(three())
        carousel.select(1)
        carousel.pages[1].tapped()
        XCTAssertEqual(actions.events, ["click"])
        XCTAssertEqual(actions.links, ["https://example.com/two"])
        pressSlideControl(try XCTUnwrap(carousel.pages[1].button))
        XCTAssertEqual(actions.events, ["click", "click"])
        XCTAssertEqual(actions.links, ["https://example.com/two", "https://example.com/two"])
        carousel.select(2)
        pressSlideControl(try XCTUnwrap(carousel.pages[2].button))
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

    func test_only_a_boolean_true_enables_the_active_image_ratio() {
        let image = CGSize(width: 320, height: 400)
        for flag: Any in [false, NSNull(), 1, "true"] {
            let spec = PopupV3SlideSpec(element(["slideAutoHeight": flag, "slideHeight": 123]))
            XCTAssertEqual(spec.viewportHeight(width: 320, image: image), 123)
        }
        XCTAssertEqual(PopupV3SlideSpec(element([:])).viewportHeight(width: 320, image: image), 220)
        let spec = PopupV3SlideSpec(element(["slideAutoHeight": true, "slideHeight": 150]))
        XCTAssertEqual(spec.viewportHeight(width: 0, image: image), 150)
        XCTAssertEqual(spec.viewportHeight(width: 320, image: nil), 150)
        XCTAssertEqual(spec.viewportHeight(width: 320, image: .zero), 150)
        XCTAssertEqual(spec.viewportHeight(width: 320, image: CGSize(width: 320, height: 0)), 150)
        XCTAssertEqual(spec.viewportHeight(width: 320, image: CGSize(width: 0, height: 400)), 150)
        XCTAssertEqual(spec.viewportHeight(width: 320, image: CGSize(width: 320, height: 40)), 80)
        XCTAssertEqual(spec.viewportHeight(width: 240, image: image), 300)
    }

    private func settleLayout() {
        let ready = expectation(description: "deferred layout")
        DispatchQueue.main.async { ready.fulfill() }
        wait(for: [ready], timeout: 2)
    }

    func test_auto_height_tracks_load_failure_autoplay_navigation_and_width() throws {
        let slides = [["imageUrl": try cachedSlidePicture(400)], ["imageUrl": try cachedSlidePicture(160)],
                      ["message": "Text"], ["imageUrl": try cachedSlidePicture(40)]]
        let carousel = try view(["slideAutoHeight": true, "slides": slides])
        func height(_ expected: CGFloat) {
            let size = carousel.systemLayoutSizeFitting(CGSize(width: carousel.bounds.width, height: 0),
                withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
            XCTAssertEqual(size.height, expected + PopupV3SlideView.dotsHeight, accuracy: 0.5)
            carousel.frame.size = size
            carousel.layoutIfNeeded()
        }
        height(400)
        let first = try XCTUnwrap(carousel.pages[0].imageView.image)
        carousel.pages[0].display(nil)
        height(220)
        clock.advance(to: 4)
        height(160)
        carousel.pages[0].display(.image(first))
        height(160)
        clock.advance(to: 8)
        height(220)
        carousel.next()
        height(80)
        pressSlideControl(carousel.dots[0])
        height(400)
        carousel.frame.size.width = 240
        carousel.layoutIfNeeded()
        height(300)
        XCTAssertTrue(carousel.autoplayStopped)
        settleLayout()
        XCTAssertEqual(actions.relayouts, 1)
        for _ in 0..<4 {
            carousel.setNeedsLayout()
            carousel.layoutIfNeeded()
        }
        settleLayout()
        XCTAssertEqual(actions.relayouts, 1, "stable layout does not call the presenter again")
    }

    func test_slide_resizes_the_whole_popup_and_scrolls_inside_a_fixed_sheet() throws {
        let slides = [
            ["imageUrl": try cachedSlidePicture(400), "message": "Caption\nsecond line", "buttonText": "Next", "buttonAction": "next"],
            ["imageUrl": try cachedSlidePicture(160)], ["message": "Text"]
        ]
        for (layout, fixed) in [("modal", false), ("bottom_sheet", false), ("bottom_sheet", true)] {
            let frame: [String: Any] = ["widthMode": "px", "width": 320, "heightMode": fixed ? "px" : "auto",
                                        "height": 300, "padding": 0, "borderWidth": 0]
            let elements: [[String: Any]] = [
                ["id": "a", "type": "text", "rowId": "r", "partIndex": 0, "style": ["message": "Before"]],
                ["id": "s", "type": "slide", "rowId": "r", "partIndex": 0, "style": ["slideAutoHeight": true, "slides": slides]],
                ["id": "b", "type": "text", "rowId": "r", "partIndex": 0, "style": ["message": "After"]]
            ]
            let design: [String: Any] = ["rows": [["id": "r", "columns": [100]]], "elements": elements, "frameStyle": frame]
            let popup = try XCTUnwrap(PopupsTestDesigns.popup(1, ["layout": layout, "design": design]))
            let presentation = PopupV3Presentation(popup: popup, design: PopupV3Design(json: design, layout: popup.layout),
                                                    runtime: [:], onEvent: { _, _ in }, onClose: {})
            let sdk = PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: nil, popupId: 1, onEvent: presentation.onEvent)
            let vc = PopupV3ViewController(presentation: presentation, actions: sdk, hostStatusBar: nil, clock: clock)
            vc.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            vc.view.layoutIfNeeded()
            settleLayout()
            let container = vc.frameView
            let cell = try XCTUnwrap(container.grid.rowViews.first?.cellViews.first)
            let box = try XCTUnwrap(cell.elementViews[1] as? PopupV3BoxView)
            let carousel = try XCTUnwrap(box.content.subviews.first as? PopupV3SlideView)
            let caption = try XCTUnwrap(carousel.pages[0].caption)
            let next = try XCTUnwrap(carousel.pages[0].button)
            let ordered = [cell.elementViews[0], carousel.viewport, caption, next, carousel.dots[0], cell.elementViews[2]]
            let rects = ordered.map { $0.convert($0.bounds, to: container.grid) }
            for (a, b) in zip(rects, rects.dropFirst()) { XCTAssertLessThanOrEqual(a.maxY, b.minY + 0.5) }
            XCTAssertTrue(rects.allSatisfy { $0.height > 0 && $0.maxY <= container.grid.bounds.height + 0.5 })
            XCTAssertEqual(carousel.viewport.bounds.height, 400, accuracy: 0.5)
            XCTAssertEqual(container.isScrollable, fixed)
            let tall = container.bounds.height
            if fixed { XCTAssertEqual(tall, 300) }
            if layout == "bottom_sheet" { XCTAssertEqual(container.frame.maxY, 844, accuracy: 0.5) }
            pressSlideControl(next)
            settleLayout()
            XCTAssertEqual(carousel.viewport.bounds.height, 160, accuracy: 0.5)
            XCTAssertNil(next.window)
            XCTAssertFalse(next.isDescendant(of: carousel))
            XCTAssertFalse(container.isScrollable)
            if fixed { XCTAssertEqual(container.bounds.height, 300) } else { XCTAssertLessThan(container.bounds.height, tall - 240) }
            if layout == "bottom_sheet" { XCTAssertEqual(container.frame.maxY, 844, accuracy: 0.5) }
            carousel.previous()
            settleLayout()
            XCTAssertEqual(container.bounds.height, tall, accuracy: 0.5)
            XCTAssertTrue(next.isDescendant(of: carousel))
        }
    }

    func test_short_image_does_not_squeeze_the_text_page_or_its_button() throws {
        let url = try cachedSlidePicture(40)
        for height in [220, 80] {
            let slides = [["imageUrl": url], ["message": "Details", "buttonText": "Back", "buttonAction": "close"]]
            let carousel = try view(["slideAutoHeight": true, "slideHeight": height, "slides": slides])
            func layout() {
                carousel.frame.size = carousel.systemLayoutSizeFitting(CGSize(width: 320, height: 0),
                    withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
                carousel.layoutIfNeeded()
            }
            layout()
            let text = carousel.pages[1]
            XCTAssertEqual(carousel.viewport.bounds.height, 80)
            XCTAssertEqual(text.bounds.height, CGFloat(height))
            carousel.next()
            layout()
            XCTAssertEqual(carousel.viewport.bounds.height, CGFloat(height))
            let caption = try XCTUnwrap(text.caption)
            let button = try XCTUnwrap(text.button)
            let message = caption.convert(caption.bounds, to: carousel)
            let action = button.convert(button.bounds, to: carousel)
            XCTAssertGreaterThanOrEqual(message.minY, 0)
            XCTAssertGreaterThanOrEqual(action.minY, message.maxY)
            XCTAssertLessThanOrEqual(action.maxY, carousel.bounds.height - PopupV3SlideView.dotsHeight)
            XCTAssertTrue(carousel.hitTest(CGPoint(x: action.midX, y: action.midY), with: nil) === button)
            carousel.previous()
            layout()
            XCTAssertEqual(carousel.viewport.bounds.height, 80)
            XCTAssertEqual(text.bounds.height, CGFloat(height))
        }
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
