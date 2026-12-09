//
//  StoriesV3FreeLayoutTests.swift
//  REES46CoreTests
//
//  DEV-4949: the free layout of a slide (`layout: 2`, `free_layout.md`): the 9:16 canvas fitted
//  into the slide and scaled from its design size 400×711, the frames of the elements in % of the
//  canvas, the order of layers, the `image` element, the products toggle and the poll card on the
//  canvas; a slide without `layout` is drawn as before.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3FreeLayoutTests: XCTestCase {

    private struct Transport: PersonalizationStoryPollTransport {
        func answerMiniPoll(code: String, body: [String: Any], completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void) {}
        func review(kind: PersonalizationStoryPoll.Scale, body: [String: Any], completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void) {}
    }

    private var savedReduce: (() -> Bool)!

    override func setUp() {
        super.setUp()
        savedReduce = PersonalizationStoryAppearanceAnimator.reducesMotion
        PersonalizationStoryAppearanceAnimator.reducesMotion = { false }
    }

    override func tearDown() {
        PersonalizationStoryAppearanceAnimator.reducesMotion = savedReduce
        super.tearDown()
    }

    private static let elements: [[String: Any]] = [
        ["type": "image", "uniqid": "a1", "src": "https://cdn.test/sticker.png", "fit": "cover", "border_radius": 24,
         "frame": ["x": 10, "y": 20, "w": 40, "h": 22.5], "animation": "zoom"],
        ["type": "text_block", "uniqid": "b2", "text_input": "Hello", "y_offset": 45, "frame": ["x": 5, "y": 45, "w": 90]],
        ["type": "poll", "uniqid": "poll", "poll_type": "mini_poll", "y_offset": 60,
         "poll": ["code": "p", "kind": "single_choice", "options": [["id": 1, "label": "A"], ["id": 2, "label": "B"]]],
         "frame": ["x": 4, "y": 60, "w": 92]],
        ["type": "button", "uniqid": "button", "title": "Go", "link": "https://shop.test", "frame": ["x": 20, "y": 80, "w": 60, "h": 8]]
    ]

    private func slide(_ json: [String: Any], v3: Bool = true) throws -> PersonalizationStorySlide {
        let base: [String: Any] = ["id": 1, "type": "image", "background": "https://cdn.test/1.jpg", "layout": 2, "elements": Self.elements]
        return try XCTUnwrap(PersonalizationStorySlide(json: base.merging(json) { $1 }, v3: v3))
    }

    /// The slide in a window of `size`, laid out.
    private func slideView(_ slide: PersonalizationStorySlide, size: CGSize = CGSize(width: 400, height: 900), polls: Bool = true) -> PersonalizationStorySlideView {
        let view = PersonalizationStorySlideView(slide: slide, texts: .init(), isMuted: true, imageLoader: { _, _ in })
        if polls {
            for poll in slide.polls {
                let controller = StoryPollController(
                    poll: poll, storyId: "5", slideId: slide.id, shopId: "shop", texts: StoryPollTexts(host: .init(), labels: poll.labels),
                    transport: Transport(), store: StoryPollStore()
                )
                view.attachPoll(PersonalizationStoryPollView(controller: controller))
            }
        }
        view.frame = CGRect(origin: .zero, size: size)
        view.layoutIfNeeded()
        view.canvas?.layoutIfNeeded()
        return view
    }

    // MARK: - The feed

    func test_the_frames_and_the_layers_of_the_feed() throws {
        let free = try slide([:])
        XCTAssertTrue(free.isFreeLayout)
        XCTAssertEqual(free.layers, [.image(0), .textBlock(0), .poll(0), .button(0)], "the order of `elements`, the first one at the bottom")
        XCTAssertEqual(free.images.first, PersonalizationStorySlide.Image(
            id: "a1", src: "https://cdn.test/sticker.png", fit: .cover, cornerRadius: 24, frame: .init(x: 10, y: 20, w: 40, h: 22.5)
        ).with(animation: PersonalizationStoryAnimation(kind: .zoom)))
        XCTAssertEqual(free.textBlocks.first?.frame, .init(x: 5, y: 45, w: 90), "a text block has no height")
        XCTAssertEqual(free.polls.first?.frame, .init(x: 4, y: 60, w: 92))
        XCTAssertEqual(free.buttons.first?.frame, .init(x: 20, y: 80, w: 60, h: 8))
    }

    func test_the_frame_is_kept_inside_the_canvas() {
        typealias Frame = PersonalizationStorySlide.Frame
        XCTAssertEqual(Frame(json: ["x": 90, "y": 95, "w": 30, "h": 10], autoHeight: false), Frame(x: 70, y: 90, w: 30, h: 10))
        XCTAssertEqual(Frame(json: ["x": -5, "y": 120, "w": 1], autoHeight: true), Frame(x: 0, y: 98, w: 2), "the smallest size is 2%")
        XCTAssertEqual(Frame(json: ["x": 0, "y": 0, "w": 500, "h": 0.5], autoHeight: false), Frame(x: 0, y: 0, w: 100, h: 2))
        XCTAssertNil(Frame(json: ["x": 1, "y": 2, "w": 3], autoHeight: false), "a framed element needs its height")
        XCTAssertNil(Frame(json: ["x": "1", "y": 2, "w": 3], autoHeight: true), "numbers only, as the web")
        XCTAssertNil(Frame(json: ["x": true, "y": 2, "w": 3], autoHeight: true))
        XCTAssertNil(Frame(json: nil, autoHeight: true))
    }

    func test_the_image_element() throws {
        func image(_ fields: [String: Any]) throws -> PersonalizationStorySlide.Image? {
            let element: [String: Any] = ["type": "image", "src": "https://cdn.test/i.webp", "frame": ["x": 0, "y": 0, "w": 50, "h": 50]]
            return try slide(["elements": [element.merging(fields) { $1 }]]).images.first
        }
        XCTAssertEqual(try image([:])?.fit, .contain, "contain by default")
        XCTAssertEqual(try image(["fit": "fill"])?.fit, .contain)
        XCTAssertEqual(try image([:])?.cornerRadius, 0)
        XCTAssertEqual(try image(["border_radius": 999])?.cornerRadius, 200, "0–200")
        XCTAssertEqual(try image(["border_radius": -3])?.cornerRadius, 0)
        XCTAssertEqual(try image(["animation": "fade", "animation_delay": 200])?.animation, PersonalizationStoryAnimation(kind: .fade, delay: 0.2))
        XCTAssertNil(try image(["src": "ftp://cdn.test/i.png"]), "an http(s) link only")
        XCTAssertNil(try image(["frame": NSNull()]), "an image exists only on the canvas")
        let vertical = try slide(["layout": NSNull(), "elements": [["type": "image", "src": "https://cdn.test/i.png", "frame": ["x": 0, "y": 0, "w": 9, "h": 9]]]])
        XCTAssertTrue(vertical.images.isEmpty, "an image of a vertical slide is skipped as an unknown type")
    }

    func test_a_slide_without_layout_is_as_before() throws {
        let vertical = try slide(["layout": NSNull()])
        XCTAssertFalse(vertical.isFreeLayout)
        XCTAssertTrue(vertical.layers.isEmpty)
        XCTAssertNil(vertical.textBlocks.first?.frame)
        XCTAssertNil(vertical.buttons.first?.frame)
        XCTAssertNil(vertical.polls.first?.frame)
        XCTAssertFalse(try slide(["layout": 1]).isFreeLayout)
        XCTAssertFalse(try slide(["layout": "2"]).isFreeLayout, "the number 2 only, as the web")
        XCTAssertFalse(try slide([:], v3: false).isFreeLayout, "the old feed has no free layout")

        let view = slideView(vertical)
        XCTAssertNil(view.canvas)
        let button = try XCTUnwrap(allSubviews(of: view).compactMap { $0 as? PersonalizationButton }.first { $0.text == "Go" })
        XCTAssertEqual(button.convert(button.bounds, to: view).maxY, 900 - 16, accuracy: 0.5, "the button stays at the bottom")
    }

    // MARK: - The canvas

    func test_the_canvas_is_fitted_and_centred() {
        typealias Slide = PersonalizationStorySlide
        let tall = Slide.canvasRect(in: CGSize(width: 400, height: 900))
        XCTAssertEqual(tall.scale, 1)
        XCTAssertEqual(tall.frame, CGRect(x: 0, y: 94.5, width: 400, height: 711), "the background stays above and below")
        let wide = Slide.canvasRect(in: CGSize(width: 1000, height: 711))
        XCTAssertEqual(wide.frame, CGRect(x: 300, y: 0, width: 400, height: 711), "and at the sides")
        let phone = Slide.canvasRect(in: CGSize(width: 200, height: 400))
        XCTAssertEqual(phone.scale, 0.5, "the px sizes scale by width / 400")
        XCTAssertEqual(Slide.canvasRect(in: .zero).scale, 0)
    }

    func test_the_elements_lie_on_the_canvas_by_their_frames_scaled_with_it() throws {
        let view = slideView(try slide([:]), size: CGSize(width: 200, height: 500))
        let canvas = try XCTUnwrap(view.canvas)
        XCTAssertEqual(canvas.bounds.size, CGSize(width: 400, height: 711), "laid out at the design size")
        XCTAssertEqual(canvas.scale, 0.5)
        XCTAssertEqual(canvas.frame.origin.y, (500 - 355.5) / 2, accuracy: 0.01, "centred")

        let image = try XCTUnwrap(view.imageViews.first)
        // The frame of the image is under its zoom animation: its place is the center and the bounds.
        XCTAssertEqual(image.center.x, 120, accuracy: 0.5, "in canvas px")
        XCTAssertEqual(image.center.y, 142.2 + 159.975 / 2, accuracy: 0.5)
        XCTAssertEqual(image.bounds.width, 160, accuracy: 0.5)
        XCTAssertEqual(image.bounds.height, 159.975, accuracy: 0.5)
        image.transform = .identity
        XCTAssertEqual(image.convert(image.bounds, to: view).width, 80, accuracy: 0.5, "scaled with the canvas")
        XCTAssertEqual(image.layer.cornerRadius, 24, "px of the canvas, scaled with it")

        let block = try XCTUnwrap(canvas.subviews.compactMap { $0 as? PersonalizationStoryTextBlock }.first)
        XCTAssertEqual(block.frame.minX, 20, accuracy: 0.5)
        XCTAssertEqual(block.frame.minY, 319.95, accuracy: 0.5, "y_offset is not used")
        XCTAssertEqual(block.frame.width, 360, accuracy: 0.5)

        let button = try XCTUnwrap(canvas.subviews.compactMap { $0 as? PersonalizationButton }.first)
        XCTAssertEqual(button.frame.minX, 80, accuracy: 0.5, "a button of the size of its frame")
        XCTAssertEqual(button.frame.minY, 568.8, accuracy: 0.5)
        XCTAssertEqual(button.frame.width, 240, accuracy: 0.5)
        XCTAssertEqual(button.frame.height, 56.88, accuracy: 0.5)
        XCTAssertFalse(allSubviews(of: view).contains { ($0 as? PersonalizationButton)?.text == "Go" && $0.superview !== canvas },
                       "no button at the bottom")
    }

    func test_the_order_of_layers_is_the_order_of_elements() throws {
        let view = slideView(try slide([:]))
        let canvas = try XCTUnwrap(view.canvas)
        let kinds = canvas.subviews.map { subview -> String in
            switch subview {
            case is PersonalizationStoryImageLayer: return "image"
            case is PersonalizationStoryTextBlock: return "text"
            case is PersonalizationStoryPollView: return "poll"
            case is PersonalizationButton: return "button"
            default: return "?"
            }
        }
        XCTAssertEqual(kinds, ["image", "text", "poll", "button"], "the poll card attached later takes its own layer")

        var reversed = Self.elements.reversed() as [[String: Any]]
        reversed.swapAt(0, 1)
        let other = slideView(try slide(["elements": reversed]))
        XCTAssertEqual(other.canvas?.subviews.map { String(describing: type(of: $0)) },
                       ["PersonalizationStoryPollView", "PersonalizationButton", "PersonalizationStoryTextBlock", "PersonalizationStoryImageLayer"])
    }

    func test_the_image_lets_the_touches_through_and_the_canvas_too() throws {
        let view = slideView(try slide([:]))
        let image = try XCTUnwrap(view.imageViews.first)
        XCTAssertFalse(image.isUserInteractionEnabled)
        XCTAssertEqual(image.contentMode, .scaleAspectFill, "cover")
        let center = image.convert(CGPoint(x: image.bounds.midX, y: 4), to: view)
        XCTAssertFalse(view.hitTest(center, with: nil)?.isDescendant(of: try XCTUnwrap(view.canvas)) ?? false,
                       "a touch on the image goes to the slide")
        let empty = CGPoint(x: 395, y: 100)
        XCTAssertFalse(view.hitTest(empty, with: nil) is PersonalizationStoryCanvasView, "an empty place of the canvas takes no touches")
    }

    func test_the_image_appears_with_its_animation() throws {
        let view = slideView(try slide([:]))
        let image = try XCTUnwrap(view.imageViews.first)
        XCTAssertEqual(image.alpha, 0, "hidden until the slide plays")
        XCTAssertEqual(image.transform, CGAffineTransform(scaleX: 0.8, y: 0.8), "zoom from 0.8")
        XCTAssertFalse(view.appearance.isEmpty)
        view.appearance.resume()
        XCTAssertTrue(view.appearance.isRunning, "it appears while the slide plays")
    }

    func test_the_poll_card_has_the_width_of_its_frame_and_is_lifted_on_the_canvas() throws {
        let view = slideView(try slide([:]))
        let card = try XCTUnwrap(view.pollView)
        XCTAssertTrue(card.superview is PersonalizationStoryCanvasView)
        XCTAssertEqual(card.frame.minX, 16, accuracy: 0.01)
        XCTAssertEqual(card.frame.width, 368, accuracy: 0.01, "92% of the canvas, no max width of the theme")
        XCTAssertEqual(card.frame.minY, 426.6, accuracy: 0.5, "the top of the frame")

        var low = Self.elements
        low[2]["frame"] = ["x": 4, "y": 95, "w": 92]
        let lifted = slideView(try slide(["elements": low]))
        let liftedCard = try XCTUnwrap(lifted.pollView)
        XCTAssertEqual(liftedCard.frame.maxY, 711 - 16, accuracy: 0.5, "16 above the bottom of the canvas, in its coordinates")
    }

    func test_the_products_toggle_lies_on_the_canvas_and_opens_the_carousel_as_before() throws {
        var elements = Self.elements
        elements.append(["type": "products", "uniqid": "products", "labels": ["show_carousel": "Show", "hide_carousel": "Hide"],
                         "products": [["name": "Phone", "price": 10]], "frame": ["x": 30, "y": 93.5, "w": 40, "h": 4.2]])
        let free = try slide(["elements": elements])
        XCTAssertEqual(free.layers.last, .products)
        XCTAssertEqual(free.products?.frame, .init(x: 30, y: 93.5, w: 40, h: 4.2))
        let view = slideView(free)
        let toggle = try XCTUnwrap(view.canvasProducts)
        XCTAssertTrue(toggle.superview is PersonalizationStoryCanvasView)
        XCTAssertEqual(toggle.frame.minX, 120, accuracy: 0.01)
        XCTAssertEqual(toggle.frame.width, 160, accuracy: 0.01)
        XCTAssertEqual(toggle.text, "Show")
        let sheet = try XCTUnwrap(view.usedProducts)
        XCTAssertTrue(sheet.isHidden, "no products row at the bottom")
        XCTAssertFalse(view.hasBottomRow)

        var toggled: [Bool] = []
        view.onProductsToggle = { toggled.append($0) }
        tap(toggle)
        XCTAssertTrue(sheet.isExpanded)
        XCTAssertFalse(sheet.isHidden, "the carousel opens at the bottom")
        XCTAssertEqual(toggle.text, "Hide")
        XCTAssertEqual(toggled, [true])
        view.collapseProducts()
        XCTAssertTrue(sheet.isHidden)
        XCTAssertEqual(toggle.text, "Show")
    }

    func test_an_element_without_a_frame_is_drawn_as_before() throws {
        let free = try slide(["elements": [
            ["type": "text_block", "text_input": "Old", "y_offset": 10],
            ["type": "button", "title": "Bottom"],
            ["type": "spinner", "frame": ["x": 0, "y": 0, "w": 10, "h": 10]],
            ["type": "text_block", "text_input": "New", "frame": ["x": 0, "y": 0, "w": 50]]
        ]])
        XCTAssertEqual(free.layers, [.textBlock(1)], "unknown types are skipped")
        let view = slideView(free)
        let canvas = try XCTUnwrap(view.canvas)
        let bottom = try XCTUnwrap(allSubviews(of: view).compactMap { $0 as? PersonalizationButton }.first { $0.text == "Bottom" })
        XCTAssertFalse(bottom.isDescendant(of: canvas))
        XCTAssertEqual(bottom.convert(bottom.bounds, to: view).maxY, 900 - 16, accuracy: 0.5, "a button without a frame stays at the bottom")
        let blocks = allSubviews(of: view).compactMap { $0 as? PersonalizationStoryTextBlock }
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks.filter { $0.isDescendant(of: canvas) }.count, 1)
    }

    func test_the_canvas_follows_the_size_of_the_slide() throws {
        let view = slideView(try slide([:]), size: CGSize(width: 400, height: 900))
        view.frame = CGRect(x: 0, y: 0, width: 800, height: 711)
        view.layoutIfNeeded()
        let canvas = try XCTUnwrap(view.canvas)
        XCTAssertEqual(canvas.scale, 1)
        XCTAssertEqual(canvas.frame, CGRect(x: 200, y: 0, width: 400, height: 711))
    }

    private func allSubviews(of view: UIView) -> [UIView] {
        view.subviews + view.subviews.flatMap(allSubviews(of:))
    }
}

extension XCTestCase {

    /// A tap on a control without an app: its touch-up-inside actions and targets are called.
    func tap(_ control: UIControl) {
        control.enumerateEventHandlers { action, targetAction, event, _ in
            guard event.contains(.touchUpInside) else { return }
            if let action { control.sendAction(action) }
            if let (target, selector) = targetAction { _ = (target as AnyObject?)?.perform(selector, with: control) }
        }
    }
}

private extension PersonalizationStorySlide.Image {
    func with(animation: PersonalizationStoryAnimation?) -> Self {
        var copy = self
        copy.animation = animation
        return copy
    }
}
