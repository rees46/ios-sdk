//
//  StoriesV3AppearanceTests.swift
//  REES46CoreTests
//
//  DEV-4948: the slide overlay `{color, opacity}`, the appearance animations of text blocks,
//  buttons and polls (delay from the start of the slide, paused with the slide, at once with
//  Reduce Motion) and the corner radius and the border of a slide button.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3AppearanceTests: XCTestCase {

    /// Clock and delayed actions under the control of the test.
    private final class FakeClock {
        var time: TimeInterval = 0
        var pending: [(at: TimeInterval, action: () -> Void, cancelled: Bool)] = []
        var delays: [TimeInterval] = []

        var schedule: StoriesVideoStartWatch.Schedule {
            { [unowned self] delay, action in
                self.delays.append(delay)
                self.pending.append((self.time + delay, action, false))
                let index = self.pending.count - 1
                return { [weak self] in self?.pending[index].cancelled = true }
            }
        }

        func advance(_ seconds: TimeInterval) {
            time += seconds
            for index in pending.indices where !pending[index].cancelled && pending[index].at <= time {
                pending[index].cancelled = true
                pending[index].action()
            }
        }
    }

    private struct Transport: PersonalizationStoryPollTransport {
        func answerMiniPoll(code: String, body: [String: Any], completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void) {}
        func review(kind: PersonalizationStoryPoll.Scale, body: [String: Any], completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void) {}
    }

    private var savedReduce: (() -> Bool)!
    private var clock: FakeClock!

    override func setUp() {
        super.setUp()
        savedReduce = PersonalizationStoryAppearanceAnimator.reducesMotion
        PersonalizationStoryAppearanceAnimator.reducesMotion = { false }
        clock = FakeClock()
    }

    override func tearDown() {
        PersonalizationStoryAppearanceAnimator.reducesMotion = savedReduce
        super.tearDown()
    }

    private func animator() -> PersonalizationStoryAppearanceAnimator {
        PersonalizationStoryAppearanceAnimator(schedule: clock.schedule, now: { [unowned self] in self.clock.time })
    }

    private func slide(_ json: [String: Any], v3: Bool = true) throws -> PersonalizationStorySlide {
        try XCTUnwrap(PersonalizationStorySlide(json: ["id": 1, "type": "image", "background": "https://cdn.test/1.jpg"].merging(json) { $1 }, v3: v3))
    }

    func test_background_fit_parsing_accepts_only_the_v3_cover_string() throws {
        XCTAssertEqual(try slide([:]).backgroundFit, .contain)
        for value: Any in [NSNull(), "stretch", "contain", true, 1, ["cover"]] {
            XCTAssertEqual(try slide(["background_fit": value]).backgroundFit, .contain)
        }
        XCTAssertEqual(try slide(["background_fit": "cover"]).backgroundFit, .cover)
        XCTAssertEqual(try slide(["background_fit": "cover"], v3: false).backgroundFit, .contain)
    }

    func test_background_fit_is_per_slide_and_only_v3_understands_cover() throws {
        let cover = slideView(try slide(["background_fit": "cover", "background": "https://cdn.test/a.gif"]))
        XCTAssertEqual(cover.mediaImage.contentMode, .scaleAspectFill)
        XCTAssertTrue(cover.mediaImage.clipsToBounds)
        XCTAssertEqual(slideView(try slide([:])).mediaImage.contentMode, .scaleAspectFit)
        XCTAssertEqual(slideView(try slide(["background_fit": "cover"], v3: false)).mediaImage.contentMode, .scaleAspectFit)
    }

    func test_video_and_poster_use_the_same_fit_including_poster_fallback() throws {
        for cover in [true, false] {
            let slide = try slide(["type": "video", "background": "https://cdn.test/v.mp4",
                                   "preview": "https://cdn.test/p.jpg", "background_fit": cover ? "cover" : "contain"])
            var loaded: [String] = []
            let view = PersonalizationStorySlideView(slide: slide, texts: .init(), isMuted: true, imageLoader: { _, url in loaded.append(url) })
            XCTAssertTrue(view.isVideo)
            XCTAssertEqual(loaded.first, slide.preview)
            XCTAssertEqual(view.mediaImage.contentMode, cover ? .scaleAspectFill : .scaleAspectFit)
            XCTAssertEqual(view.videoView.playerLayer.videoGravity, cover ? .resizeAspectFill : .resizeAspect)
            view.showPoster(noData: true)
            XCTAssertTrue(view.isPoster)
            XCTAssertEqual(view.mediaImage.contentMode, cover ? .scaleAspectFill : .scaleAspectFit)
        }
    }

    private func animation(_ fields: [String: Any]) -> PersonalizationStoryAnimation? {
        PersonalizationStoryAnimation(json: fields)
    }

    // MARK: - The feed

    func test_the_animation_of_an_element_and_its_limits() {
        XCTAssertEqual(animation(["animation": "slide_up", "animation_delay": 300, "animation_duration": 500]),
                       PersonalizationStoryAnimation(kind: .slideUp, delay: 0.3, duration: 0.5))
        XCTAssertEqual(animation(["animation": "fade"]), PersonalizationStoryAnimation(kind: .fade, delay: 0, duration: 0.5), "defaults 0 and 500 ms")
        XCTAssertEqual(animation(["animation": "zoom", "animation_delay": -5, "animation_duration": 50])?.delay, 0)
        XCTAssertEqual(animation(["animation": "zoom", "animation_duration": 50])?.duration, 0.1)
        XCTAssertEqual(animation(["animation": "zoom", "animation_delay": "20000", "animation_duration": 9000]),
                       PersonalizationStoryAnimation(kind: .zoom, delay: 10, duration: 3))
        XCTAssertEqual(PersonalizationStoryAnimation.Kind.allCases.map(\.rawValue),
                       ["fade", "slide_up", "slide_down", "slide_left", "slide_right", "zoom"])
        XCTAssertNil(animation([:]), "shown at once")
        XCTAssertNil(animation(["animation": "none"]))
        XCTAssertNil(animation(["animation": "spin"]))
    }

    func test_the_start_of_every_animation() {
        func start(_ kind: PersonalizationStoryAnimation.Kind) -> CGAffineTransform {
            PersonalizationStoryAnimation(kind: kind).initialTransform
        }
        XCTAssertEqual(start(.fade), .identity)
        XCTAssertEqual(start(.slideUp), CGAffineTransform(translationX: 0, y: 32), "below, it goes up")
        XCTAssertEqual(start(.slideDown), CGAffineTransform(translationX: 0, y: -32))
        XCTAssertEqual(start(.slideLeft), CGAffineTransform(translationX: 32, y: 0), "to the right, it goes left")
        XCTAssertEqual(start(.slideRight), CGAffineTransform(translationX: -32, y: 0))
        XCTAssertEqual(start(.zoom), CGAffineTransform(scaleX: 0.8, y: 0.8))
    }

    func test_the_elements_of_a_v3_slide_have_their_animations() throws {
        let animated: [String: Any] = ["animation": "fade", "animation_delay": 100]
        let elements: [[String: Any]] = [
            ["type": "text_block", "text_input": "Hi"].merging(animated) { $1 },
            ["type": "button", "title": "Go"].merging(animated) { $1 },
            ["type": "poll", "poll_type": "mini_poll", "poll": ["code": "p", "kind": "text"]].merging(animated) { $1 }
        ]
        let v3 = try slide(["elements": elements])
        XCTAssertEqual(v3.textBlocks.first?.animation?.kind, .fade)
        XCTAssertEqual(v3.buttons.first?.animation?.delay, 0.1)
        XCTAssertEqual(v3.polls.first?.animation?.kind, .fade)
        let old = try slide(["elements": elements], v3: false)
        XCTAssertNil(old.textBlocks.first?.animation, "the old feed is as before")
        XCTAssertNil(old.buttons.first?.animation)
    }

    func test_the_overlay_of_the_slide() throws {
        func rgba(_ color: UIColor?) -> [CGFloat]? {
            guard let color else { return nil }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            return [r, g, b, a].map { ($0 * 100).rounded() / 100 }
        }
        XCTAssertEqual(rgba(try slide(["overlay": ["color": "#000000", "opacity": 40]]).overlay), [0, 0, 0, 0.4])
        XCTAssertEqual(rgba(try slide(["overlay": ["color": "#f00", "opacity": "100"]]).overlay), [1, 0, 0, 1])
        XCTAssertEqual(rgba(try slide(["overlay": ["color": "red", "opacity": 50]]).overlay), [0, 0, 0, 0.5], "not a hex — black, as the web")
        XCTAssertEqual(rgba(try slide(["overlay": ["opacity": 250]]).overlay), [0, 0, 0, 1])
        XCTAssertNil(try slide(["overlay": ["color": "#000000", "opacity": 0]]).overlay)
        XCTAssertNil(try slide([:]).overlay)
        XCTAssertNil(try slide(["overlay": ["color": "#000000", "opacity": 40]], v3: false).overlay)
    }

    func test_the_corner_radius_and_the_border_of_a_button() throws {
        func button(_ fields: [String: Any], v3: Bool = true) throws -> PersonalizationStorySlide.Button {
            try XCTUnwrap(slide(["elements": [["type": "button", "title": "Go"].merging(fields) { $1 }]], v3: v3).buttons.first)
        }
        let styled = try button(["border_radius": 12, "border_width": 2, "border_color": "#ffffff"])
        XCTAssertEqual(styled.cornerRadius, 12)
        XCTAssertEqual(styled.borderWidth, 2)
        XCTAssertEqual(styled.borderColor, PersonalizationStoryColors.parse("#ffffff"))
        XCTAssertEqual(try button(["border_radius": 40]).cornerRadius, 28)
        XCTAssertEqual(try button(["border_radius": 0]).cornerRadius, 0, "square")
        XCTAssertEqual(try button(["border_width": 9, "border_color": "#000"]).borderWidth, 4)
        let plain = try button([:])
        XCTAssertNil(plain.cornerRadius, "the kit radius")
        XCTAssertEqual(plain.borderWidth, 0)
        XCTAssertEqual(try button(["border_width": 2]).borderWidth, 0, "no border without a color")
        XCTAssertEqual(try button(["border_width": 2, "border_color": "white"]).borderWidth, 0, "only a hex color")
        XCTAssertEqual(try button(["border_width": 0, "border_color": "#fff"]).borderWidth, 0)
        let old = try button(["border_radius": 12, "border_width": 2, "border_color": "#ffffff"], v3: false)
        XCTAssertNil(old.cornerRadius)
        XCTAssertEqual(old.borderWidth, 0)
    }

    // MARK: - The slide

    private func slideView(_ slide: PersonalizationStorySlide) -> PersonalizationStorySlideView {
        let view = PersonalizationStorySlideView(slide: slide, texts: .init(), isMuted: true, imageLoader: { _, _ in })
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        view.layoutIfNeeded()
        return view
    }

    func test_the_overlay_lies_over_the_media_and_under_the_elements_and_takes_no_touches() throws {
        let view = slideView(try slide([
            "overlay": ["color": "#000000", "opacity": 40],
            "elements": [["type": "text_block", "text_input": "Hi"], ["type": "button", "title": "Go"]]
        ]))
        let overlay = try XCTUnwrap(view.overlayView)
        let order = view.subviews
        let index = try XCTUnwrap(order.firstIndex(of: overlay))
        XCTAssertGreaterThan(index, try XCTUnwrap(order.firstIndex(of: view.videoView)))
        XCTAssertGreaterThan(index, try XCTUnwrap(order.firstIndex(of: view.mediaImage)))
        let block = try XCTUnwrap(order.firstIndex { $0 is PersonalizationStoryTextBlock })
        XCTAssertLessThan(index, block)
        XCTAssertFalse(overlay.isUserInteractionEnabled)
        XCTAssertEqual(overlay.frame, view.bounds, "the whole frame")
        XCTAssertNil(slideView(try slide([:])).overlayView, "no layer without the key")
    }

    func test_the_button_gets_its_corner_radius_and_border() throws {
        let view = slideView(try slide(["elements": [
            ["type": "button", "title": "Go", "border_radius": 20, "border_width": 3, "border_color": "#ff0000"],
            ["type": "button", "title": "Plain"]
        ]]))
        let buttons = allSubviews(of: view).compactMap { $0 as? PersonalizationButton }.filter { $0 !== view.retryButton }
        let styled = try XCTUnwrap(buttons.first { $0.text == "Go" })
        let plain = try XCTUnwrap(buttons.first { $0.text == "Plain" })
        XCTAssertEqual(styled.layer.cornerRadius, 20)
        XCTAssertEqual(styled.layer.borderWidth, 3)
        XCTAssertEqual(styled.layer.borderColor.map { UIColor(cgColor: $0) }, PersonalizationStoryColors.parse("#ff0000"))
        XCTAssertEqual(plain.layer.cornerRadius, PersonalizationRadius.buttonLg, "as before")
        XCTAssertEqual(plain.layer.borderWidth, 0)
    }

    private func allSubviews(of view: UIView) -> [UIView] {
        view.subviews + view.subviews.flatMap(allSubviews)
    }

    func test_the_slide_plays_the_appearance_only_while_it_plays() throws {
        // A slide without media is ready at once.
        let content = try slide(["type": "", "elements": [
            ["type": "text_block", "text_input": "Hi", "animation": "slide_up", "animation_delay": 300]
        ]])
        let view = slideView(content)
        let block = try XCTUnwrap(view.subviews.first { $0 is PersonalizationStoryTextBlock })
        XCTAssertEqual(block.alpha, 0, "invisible before the start")
        XCTAssertEqual(block.transform, CGAffineTransform(translationX: 0, y: 32))
        XCTAssertFalse(view.appearance.isRunning)
        view.play()
        XCTAssertTrue(view.appearance.isRunning, "the media is ready: the slide has started")
        view.pause()
        XCTAssertFalse(view.appearance.isRunning)
        view.stop()
        XCTAssertFalse(view.appearance.isRunning)
    }

    func test_the_poll_card_keeps_its_appearance_alpha() throws {
        let poll = try XCTUnwrap(PersonalizationStoryPoll(json: [
            "poll_type": "mini_poll", "poll": ["code": "p", "kind": "text"], "animation": "zoom"
        ]))
        let controller = StoryPollController(
            poll: poll, storyId: "1", slideId: "1", shopId: "shop",
            texts: StoryPollTexts(host: PersonalizationStoriesTexts(), labels: poll.labels), transport: Transport()
        )
        let card = PersonalizationStoryPollView(controller: controller)
        let view = slideView(try slide([:]))
        view.attachPoll(card)
        XCTAssertEqual(card.alpha, 0)
        XCTAssertEqual(card.transform, CGAffineTransform(scaleX: 0.8, y: 0.8))
        card.update()
        XCTAssertEqual(card.alpha, 0, "the redraw of the card does not show it before its animation")
    }

    // MARK: - The animator

    func test_the_element_appears_after_its_delay_from_the_start_of_the_slide() {
        let appearance = animator()
        let view = UIView()
        appearance.add(view, PersonalizationStoryAnimation(kind: .slideLeft, delay: 0.3, duration: 0.5))
        XCTAssertEqual(view.alpha, 0)
        XCTAssertEqual(view.transform, CGAffineTransform(translationX: 32, y: 0))
        clock.advance(1)
        XCTAssertEqual(view.alpha, 0, "the slide has not started")
        appearance.resume()
        XCTAssertEqual(clock.delays, [0.3])
        clock.advance(0.29)
        XCTAssertEqual(view.alpha, 0)
        clock.advance(0.01)
        XCTAssertEqual(view.alpha, 1, "animated to the normal state")
        XCTAssertEqual(view.transform, .identity)
        XCTAssertEqual(appearance.animator(of: view)?.isRunning, true)
    }

    func test_the_pause_stops_the_delay_and_the_animation() {
        let appearance = animator()
        let late = UIView(), early = UIView()
        appearance.add(late, PersonalizationStoryAnimation(kind: .fade, delay: 1, duration: 3))
        appearance.add(early, PersonalizationStoryAnimation(kind: .fade, delay: 0, duration: 3))
        appearance.resume()
        clock.advance(0.4)
        XCTAssertEqual(appearance.animator(of: early)?.isRunning, true)
        appearance.pause()
        XCTAssertEqual(appearance.animator(of: early)?.isRunning, false, "paused with the slide")
        clock.advance(5)
        XCTAssertNil(appearance.animator(of: late), "the delay waits for the slide")
        XCTAssertEqual(late.alpha, 0)
        appearance.resume()
        XCTAssertEqual(clock.delays.last ?? 0, 0.6, accuracy: 0.0001, "the rest of the delay")
        XCTAssertEqual(appearance.animator(of: early)?.isRunning, true)
        clock.advance(0.6)
        XCTAssertNotNil(appearance.animator(of: late))
        appearance.resume()
        XCTAssertEqual(clock.delays.count, 3, "resume of a running slide changes nothing")
    }

    func test_a_new_start_of_the_slide_shows_the_elements_again() {
        let appearance = animator()
        let view = UIView()
        appearance.add(view, PersonalizationStoryAnimation(kind: .zoom, delay: 0.2))
        appearance.resume()
        clock.advance(0.5)
        XCTAssertEqual(view.alpha, 1)
        appearance.reset()
        XCTAssertEqual(view.alpha, 0)
        XCTAssertEqual(view.transform, CGAffineTransform(scaleX: 0.8, y: 0.8))
        XCTAssertEqual(clock.delays.last, 0.2, "the delay from the new start")
        clock.advance(0.2)
        XCTAssertEqual(view.alpha, 1)
    }

    func test_with_reduce_motion_the_elements_appear_at_once() {
        PersonalizationStoryAppearanceAnimator.reducesMotion = { true }
        let appearance = animator()
        let view = UIView()
        appearance.add(view, PersonalizationStoryAnimation(kind: .slideUp, delay: 2))
        XCTAssertEqual(view.alpha, 1)
        XCTAssertEqual(view.transform, .identity)
        XCTAssertTrue(appearance.isEmpty)
    }

    func test_an_element_without_an_animation_is_shown_at_once() {
        let appearance = animator()
        let view = UIView()
        appearance.add(view, nil)
        XCTAssertEqual(view.alpha, 1)
        XCTAssertTrue(appearance.isEmpty)
    }

    func test_an_element_added_to_a_playing_slide_counts_its_delay_from_the_start() {
        let appearance = animator()
        appearance.add(UIView(), PersonalizationStoryAnimation(kind: .fade, delay: 5))
        appearance.resume()
        clock.advance(0.5)
        let card = UIView()
        appearance.add(card, PersonalizationStoryAnimation(kind: .fade, delay: 1))
        XCTAssertEqual(clock.delays.last ?? 0, 0.5, accuracy: 0.0001)
    }
}
