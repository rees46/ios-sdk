//
//  StoriesV3PlayerBehaviorTests.swift
//  REES46CoreTests
//
//  DEV-4951: the player behavior of the block theme — `close_swipe` (any / down / up),
//  `slow_network_video` (a video slide by its poster on a slow network known in advance or when its
//  video does not start: no data for 3 s, not ready for 10 s), `viewed_order` (viewed campaigns go to
//  the end of the feed).
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3PlayerBehaviorTests: XCTestCase {

    private var stub: StoriesV3Stub!
    private var sdk: StoriesFakeSDK!
    private var window: UIWindow?
    private var savedSlow: (() -> Bool)!

    override func setUp() {
        super.setUp()
        stub = StoriesV3Stub()
        sdk = StoriesFakeSDK(shopId: "stories-player-\(UUID().uuidString)")
        savedSlow = PersonalizationStoryNetwork.isKnownSlow
        PersonalizationStoryNetwork.isKnownSlow = { false }
    }

    override func tearDown() {
        PersonalizationStoryNetwork.isKnownSlow = savedSlow
        stub.restore()
        window?.isHidden = true
        window = nil
        sdk = nil
        super.tearDown()
    }

    private func viewer(_ settings: PersonalizationStoriesSettings?, stories: [PersonalizationStory], v3: Bool = true) -> PersonalizationStoriesViewController {
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: v3 ? "app.test" : nil)
        session.settings = settings
        return session.makeViewer(stories: stories, startIndex: 0)
    }

    private func v3Slide(_ id: String, kind: PersonalizationStorySlide.Kind = .image, preview: String? = nil) -> PersonalizationStorySlide {
        var slide = PersonalizationStorySlide(
            id: id, kind: kind, background: kind == .video ? "https://cdn.test/\(id).mp4" : "https://cdn.test/\(id).jpg",
            preview: preview, duration: 7
        )
        slide.isV3 = true
        return slide
    }

    // MARK: - Close swipe

    func test_the_close_swipe_follows_the_direction_of_the_theme() {
        let down = CGPoint(x: 10, y: 150), up = CGPoint(x: -10, y: -150)
        let short = CGPoint(x: 0, y: 90), sideways = CGPoint(x: 160, y: 150)
        typealias Swipe = PersonalizationStoriesViewController
        XCTAssertTrue(Swipe.closesBySwipe(.any, translation: down))
        XCTAssertTrue(Swipe.closesBySwipe(.any, translation: up))
        XCTAssertTrue(Swipe.closesBySwipe(.down, translation: down))
        XCTAssertFalse(Swipe.closesBySwipe(.down, translation: up))
        XCTAssertTrue(Swipe.closesBySwipe(.up, translation: up))
        XCTAssertFalse(Swipe.closesBySwipe(.up, translation: down))
        XCTAssertFalse(Swipe.closesBySwipe(.any, translation: short), "not longer than the threshold")
        XCTAssertFalse(Swipe.closesBySwipe(.any, translation: sideways), "more horizontal than vertical")
    }

    func test_the_viewer_takes_the_close_swipe_of_the_theme() {
        let story = PersonalizationStory(id: "1", name: "A", slides: [v3Slide("11")])
        let up = viewer(PersonalizationStoriesSettings(closeSwipe: .up), stories: [story])
        XCTAssertEqual(up.closeSwipe, .up)
        XCTAssertTrue(up.closesOnVerticalSwipe(translation: CGPoint(x: 0, y: -150), velocity: .zero))
        XCTAssertFalse(up.closesOnVerticalSwipe(translation: CGPoint(x: 0, y: 150), velocity: CGPoint(x: 0, y: 2000)), "no fast swipe down either")
        XCTAssertTrue(up.beginsCloseSwipe(velocity: CGPoint(x: 0, y: -300)))
        XCTAssertFalse(up.beginsCloseSwipe(velocity: CGPoint(x: 0, y: 300)))
        XCTAssertEqual(up.closeSwipeOffset(80), 0, "the page does not follow the wrong way")
        XCTAssertEqual(up.closeSwipeOffset(-80), -80)

        let down = viewer(PersonalizationStoriesSettings(closeSwipe: .down), stories: [story])
        XCTAssertFalse(down.closesOnVerticalSwipe(translation: CGPoint(x: 0, y: -150), velocity: .zero))
        XCTAssertTrue(down.beginsCloseSwipe(velocity: CGPoint(x: 0, y: 300)))
        XCTAssertFalse(down.beginsCloseSwipe(velocity: CGPoint(x: 0, y: -300)))

        let any = viewer(PersonalizationStoriesSettings(), stories: [story])
        XCTAssertEqual(any.closeSwipe, .any, "the default")
        XCTAssertTrue(any.beginsCloseSwipe(velocity: CGPoint(x: 0, y: -300)))
        XCTAssertEqual(any.closeSwipeOffset(-80), -80)
    }

    func test_the_old_feed_still_closes_downwards_only() {
        let story = PersonalizationStory(id: "1", name: "A", slides: [PersonalizationStorySlide(id: "11", kind: .image, background: "https://cdn.test/1.jpg")])
        let old = viewer(PersonalizationStoriesSettings(closeSwipe: .up), stories: [story], v3: false)
        XCTAssertFalse(old.beginsCloseSwipe(velocity: CGPoint(x: 0, y: -300)))
        XCTAssertTrue(old.beginsCloseSwipe(velocity: CGPoint(x: 0, y: 300)))
        XCTAssertTrue(old.closesOnVerticalSwipe(translation: CGPoint(x: 0, y: 130), velocity: .zero))
    }

    // MARK: - Slow network known in advance

    func test_only_data_saver_and_2g_are_slow() {
        typealias Network = PersonalizationStoryNetwork
        XCTAssertTrue(Network.isSlow(constrained: true, cellular: false, radio: nil), "Low Data Mode")
        XCTAssertTrue(Network.isSlow(constrained: false, cellular: true, radio: "CTRadioAccessTechnologyEdge"))
        XCTAssertTrue(Network.isSlow(constrained: false, cellular: true, radio: "CTRadioAccessTechnologyGPRS"))
        XCTAssertTrue(Network.isSlow(constrained: false, cellular: true, radio: "CTRadioAccessTechnologyCDMA1x"))
        XCTAssertFalse(Network.isSlow(constrained: false, cellular: true, radio: "CTRadioAccessTechnologyWCDMA"), "3G plays the video")
        XCTAssertFalse(Network.isSlow(constrained: false, cellular: true, radio: "CTRadioAccessTechnologyLTE"))
        XCTAssertFalse(Network.isSlow(constrained: false, cellular: false, radio: "CTRadioAccessTechnologyEdge"), "Wi-Fi: the radio does not matter")
        XCTAssertFalse(Network.isSlow(constrained: false, cellular: true, radio: nil))
    }

    // MARK: - Watching the start of a video

    final class FakeClock {
        private(set) var now: TimeInterval = 0
        private var timers: [(at: TimeInterval, action: () -> Void, id: Int)] = []
        private var cancelled = Set<Int>()
        private var next = 0

        lazy var schedule: StoriesVideoStartWatch.Schedule = { [unowned self] delay, action in
            next += 1
            let id = next
            timers.append((now + delay, action, id))
            return { [unowned self] in self.cancelled.insert(id) }
        }

        func advance(to time: TimeInterval) {
            while let timer = timers.filter({ $0.at <= time && !cancelled.contains($0.id) }).min(by: { $0.at < $1.at }) {
                now = timer.at
                cancelled.insert(timer.id)
                timer.action()
            }
            now = time
        }
    }

    func test_no_data_for_3_seconds_gives_up_as_a_slow_network() {
        let clock = FakeClock()
        var results: [(Bool, TimeInterval)] = []
        let watch = StoriesVideoStartWatch(schedule: clock.schedule) { results.append(($0, clock.now)) }
        watch.start()
        clock.advance(to: 2.9)
        XCTAssertTrue(results.isEmpty)
        clock.advance(to: 3)
        XCTAssertEqual(results.map(\.0), [true])
        clock.advance(to: 20)
        XCTAssertEqual(results.count, 1, "once")
    }

    func test_data_restarts_the_wait_and_a_video_not_started_in_10_seconds_gives_up_this_slide_only() {
        let clock = FakeClock()
        var results: [(Bool, TimeInterval)] = []
        let watch = StoriesVideoStartWatch(schedule: clock.schedule) { results.append(($0, clock.now)) }
        watch.start()
        for second in stride(from: 2.0, through: 9.0, by: 2.0) {
            clock.advance(to: second)
            watch.data()
        }
        clock.advance(to: 9.9)
        XCTAssertTrue(results.isEmpty, "the data comes")
        clock.advance(to: 10)
        XCTAssertEqual(results.map(\.0), [false])
        XCTAssertEqual(results.first?.1, 10)

        let stalled = StoriesVideoStartWatch(schedule: clock.schedule) { results.append(($0, clock.now)) }
        clock.advance(to: 100)
        stalled.start()
        clock.advance(to: 102)
        stalled.data()
        clock.advance(to: 105)
        XCTAssertEqual(results.last?.0, true, "the data stopped: 3 s after the last of it")
        XCTAssertEqual(results.last?.1, 105)
    }

    func test_a_started_video_is_not_watched_any_more() {
        let clock = FakeClock()
        var results: [Bool] = []
        let watch = StoriesVideoStartWatch(schedule: clock.schedule) { results.append($0) }
        watch.start()
        clock.advance(to: 1)
        watch.stop()
        watch.data()
        clock.advance(to: 30)
        XCTAssertTrue(results.isEmpty)
    }

    // MARK: - Poster

    func test_the_poster_needs_the_setting_and_the_preview() {
        let video = v3Slide("11", kind: .video, preview: "https://cdn.test/p.jpg")
        let bare = v3Slide("12", kind: .video)
        let image = v3Slide("13", kind: .image, preview: "https://cdn.test/p.jpg")
        let story = PersonalizationStory(id: "1", name: "A", slides: [video, bare, image])
        let poster = viewer(PersonalizationStoriesSettings(), stories: [story])
        XCTAssertTrue(poster.canUsePoster(video), "poster is the default")
        XCTAssertFalse(poster.canUsePoster(bare), "no preview — the video")
        XCTAssertFalse(poster.canUsePoster(image))
        XCTAssertFalse(poster.usesPoster(video), "a normal network plays the video")
        XCTAssertFalse(viewer(PersonalizationStoriesSettings(slowNetworkVideo: .video), stories: [story]).canUsePoster(video))
        XCTAssertFalse(viewer(nil, stories: [story], v3: false).canUsePoster(video), "the old feed plays videos as before")

        PersonalizationStoryNetwork.isKnownSlow = { true }
        XCTAssertTrue(poster.usesPoster(video))
        XCTAssertFalse(viewer(PersonalizationStoriesSettings(slowNetworkVideo: .video), stories: [story]).usesPoster(video))
    }

    func test_a_poster_slide_is_a_picture_with_the_timer_of_the_slide_and_no_sound_button() {
        let slide = v3Slide("11", kind: .video, preview: "https://cdn.test/p.jpg")
        let view = PersonalizationStorySlideView(slide: slide, texts: .init(), isMuted: true, imageLoader: { _, _ in }, poster: true)
        XCTAssertTrue(view.isPoster)
        XCTAssertFalse(view.isVideo)
        XCTAssertEqual(view.shownMedia, .image("https://cdn.test/p.jpg"))
        XCTAssertNil(view.soundButton)
        XCTAssertNil(view.player, "the video is not loaded")
        XCTAssertEqual(view.timerDuration, 7)
        let plain = PersonalizationStorySlideView(slide: slide, texts: .init(), isMuted: true, imageLoader: { _, _ in })
        XCTAssertTrue(plain.isVideo)
        XCTAssertNotNil(plain.soundButton)
    }

    func test_a_video_that_gives_up_turns_into_its_poster() {
        let slide = v3Slide("11", kind: .video, preview: "https://cdn.test/p.jpg")
        let view = PersonalizationStorySlideView(slide: slide, texts: .init(), isMuted: true, imageLoader: { _, _ in })
        var reported: [Bool] = []
        view.onPoster = { reported.append($0) }
        view.showPoster(noData: true)
        XCTAssertEqual(reported, [true])
        XCTAssertTrue(view.isPoster)
        XCTAssertNil(view.player, "the video stops loading")
        XCTAssertEqual(view.soundButton?.isHidden, true)
        XCTAssertFalse(view.hasBottomRow)
        view.showPoster(noData: false)
        XCTAssertEqual(reported, [true], "once")
    }

    func test_the_video_slide_watches_its_start_only_with_a_poster_and_a_player() {
        let clock = FakeClock()
        let slide = v3Slide("11", kind: .video, preview: "https://cdn.test/p.jpg")
        let view = PersonalizationStorySlideView(slide: slide, texts: .init(), isMuted: true, imageLoader: { _, _ in })
        var reported: [Bool] = []
        view.onPoster = { reported.append($0) }
        view.watchVideoStart(schedule: clock.schedule)
        clock.advance(to: 3)
        XCTAssertEqual(reported, [true], "no data in 3 s — the poster")
        XCTAssertTrue(view.isPoster)

        let bare = PersonalizationStorySlideView(slide: v3Slide("12", kind: .video), texts: .init(), isMuted: true, imageLoader: { _, _ in })
        bare.onPoster = { _ in XCTFail("no poster to show") }
        bare.watchVideoStart(schedule: clock.schedule)
        clock.advance(to: 30)
    }

    func test_no_data_makes_the_next_videos_of_this_opening_posters_and_a_slow_start_does_not() throws {
        let first = v3Slide("11", kind: .video, preview: "https://cdn.test/p1.jpg")
        let second = v3Slide("12", kind: .video, preview: "https://cdn.test/p2.jpg")
        let story = PersonalizationStory(id: "1", name: "A", slides: [first, second])
        let player = viewer(PersonalizationStoriesSettings(), stories: [story])
        let page = try showViewer(player, keep: &window)
        XCTAssertEqual(page.slideView?.isPoster, false, "a normal network starts with the video")

        page.slideView?.showPoster(noData: false)
        XCTAssertFalse(player.slowNetwork, "a heavy video changes only its slide")
        XCTAssertTrue(player.state.isLoading, "the slide waits for the poster now")
        XCTAssertFalse(player.usesPoster(second))

        player.posterShown(on: page, noData: true)
        XCTAssertTrue(player.slowNetwork)
        XCTAssertTrue(player.usesPoster(second))
        player.apply(player.state.next())
        XCTAssertEqual(page.slideView?.isPoster, true, "the next video slide — the poster at once")
        XCTAssertNil(page.slideView?.player)

        let again = viewer(PersonalizationStoriesSettings(), stories: [story])
        XCTAssertFalse(again.slowNetwork, "a new opening of the player tries the video again")
    }

    func test_switching_from_a_cover_poster_to_a_contained_video_resets_both_layers() throws {
        var cover = v3Slide("11", kind: .video, preview: "https://cdn.test/p1.jpg")
        cover.backgroundFit = .cover
        let contain = v3Slide("12", kind: .video, preview: "https://cdn.test/p2.jpg")
        let story = PersonalizationStory(id: "1", name: "A", slides: [cover, contain])
        let player = viewer(PersonalizationStoriesSettings(), stories: [story])
        let page = try showViewer(player, keep: &window)
        XCTAssertEqual(page.slideView?.videoView.playerLayer.videoGravity, .resizeAspectFill)
        page.slideView?.showPoster(noData: false)
        XCTAssertEqual(page.slideView?.mediaImage.contentMode, .scaleAspectFill)
        player.apply(player.state.next())
        XCTAssertEqual(page.slideView?.slide.id, "12")
        XCTAssertEqual(page.slideView?.isVideo, true)
        XCTAssertEqual(page.slideView?.mediaImage.contentMode, .scaleAspectFit)
        XCTAssertEqual(page.slideView?.videoView.playerLayer.videoGravity, .resizeAspect)
    }

    func test_a_slow_network_known_in_advance_shows_posters_from_the_start() throws {
        PersonalizationStoryNetwork.isKnownSlow = { true }
        let story = PersonalizationStory(id: "1", name: "A", slides: [v3Slide("11", kind: .video, preview: "https://cdn.test/p1.jpg")])
        let page = try showViewer(viewer(PersonalizationStoriesSettings(), stories: [story]), keep: &window)
        XCTAssertEqual(page.slideView?.isPoster, true)
        XCTAssertNil(page.slideView?.player, "the video is not loaded at all")
    }

    // MARK: - Viewed order

    private func story(_ id: String, viewed: Bool = false, pinned: Bool = false) -> PersonalizationStory {
        PersonalizationStory(id: id, name: id, pinned: pinned, viewed: viewed, slides: [v3Slide(id + "1")])
    }

    func test_pinned_then_not_viewed_then_viewed_keeping_the_order_inside() {
        let stories = [story("1", viewed: true), story("2"), story("3", pinned: true), story("4", viewed: true, pinned: true),
                       story("5"), story("6", viewed: true)]
        let ordered = StoriesViewedOrder.order(stories, isViewed: \.viewed)
        XCTAssertEqual(ordered.map(\.id), ["3", "4", "2", "5", "1", "6"])
    }

    func test_campaigns_viewed_after_the_last_ordering_go_to_the_very_end() {
        let stories = [story("1"), story("2", viewed: true), story("3"), story("4", viewed: true)]
        let viewedNow: Set<String> = ["1", "2", "4"]
        let ordered = StoriesViewedOrder.order(stories, isViewed: { viewedNow.contains($0.id) }, viewedBefore: ["2", "4"])
        XCTAssertEqual(ordered.map(\.id), ["3", "2", "4", "1"])
    }

    private func feed(order: String) -> String {
        #"{"status":"success","payload":{"id":1,"settings":{"viewed_order":"\#(order)"},"stories":["#
            + [("1", true), ("2", false), ("3", false)].map { id, viewed in
                #"{"id":\#(id),"viewed":\#(viewed),"slides":[{"id":\#(id)1,"type":"image","background":"https://cdn.test/\#(id).jpg"}]}"#
            }.joined(separator: ",") + "]}}"
    }

    func test_the_widget_orders_the_feed_on_load_and_after_the_player_closes() throws {
        stub.answers["block"] = feed(order: "end")
        let widget = loadedWidget(sdk)
        XCTAssertEqual(widget.stories.map(\.id), ["2", "3", "1"], "viewed at the end on load")
        XCTAssertEqual(widget.bar.items.map(\.id), ["2", "3", "1"])

        // The visitor watched campaign 2 in the player: the order holds while the player is open.
        widget.progress.leftForward(widget.stories[0], throughEnd: true)
        XCTAssertEqual(widget.stories.map(\.id), ["2", "3", "1"])
        widget.reorderFeed()
        XCTAssertEqual(widget.stories.map(\.id), ["3", "1", "2"], "just watched — at the very end")
        widget.reorderFeed()
        XCTAssertEqual(widget.stories.map(\.id), ["3", "1", "2"], "stable")
    }

    func test_keep_leaves_the_feed_as_it_is() {
        stub.answers["block"] = feed(order: "keep")
        let widget = loadedWidget(sdk)
        XCTAssertEqual(widget.stories.map(\.id), ["1", "2", "3"])
        widget.progress.leftForward(widget.stories[1], throughEnd: true)
        widget.reorderFeed()
        XCTAssertEqual(widget.stories.map(\.id), ["1", "2", "3"])
    }
}
