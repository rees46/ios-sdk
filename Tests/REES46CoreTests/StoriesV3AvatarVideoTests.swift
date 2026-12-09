//
//  StoriesV3AvatarVideoTests.swift
//  REES46CoreTests
//
//  DEV-4943: the video preview of a campaign in the feed (`avatar_video`) — muted and looped over
//  the `avatar` poster, only on the screen, not on a slow network, Low Data Mode or Reduce Motion,
//  no more players than the visible previews.
//

import XCTest
import UIKit
import AVFoundation
@testable import REES46

final class StoriesV3AvatarVideoTests: XCTestCase {

    private var stub: StoriesV3Stub!
    private var sdk: StoriesFakeSDK!
    private var window: UIWindow?
    private var savedReduce: (() -> Bool)!
    private var savedSlow: (() -> Bool)!
    private var savedAsset: ((String) -> (asset: AVURLAsset, keeper: AnyObject?)?)!
    private var assets: [String] = []

    override func setUp() {
        super.setUp()
        stub = StoriesV3Stub()
        sdk = StoriesFakeSDK(shopId: "stories-avatar-\(UUID().uuidString)")
        savedReduce = PersonalizationStoryAvatarVideo.reducesMotion
        savedSlow = PersonalizationStoryAvatarVideo.isSlowNetwork
        savedAsset = PersonalizationStoryAvatarVideo.makeAsset
        PersonalizationStoryAvatarVideo.reducesMotion = { false }
        PersonalizationStoryAvatarVideo.isSlowNetwork = { false }
        PersonalizationStoryAvatarVideo.resetFailed()
        assets = []
        // A local file that never comes: the player is made, nothing goes to the network.
        PersonalizationStoryAvatarVideo.makeAsset = { [unowned self] url in
            self.assets.append(url)
            return (AVURLAsset(url: URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString).mp4")), nil)
        }
    }

    override func tearDown() {
        PersonalizationStoryAvatarVideo.reducesMotion = savedReduce
        PersonalizationStoryAvatarVideo.isSlowNetwork = savedSlow
        PersonalizationStoryAvatarVideo.makeAsset = savedAsset
        PersonalizationStoryAvatarVideo.resetFailed()
        stub.restore()
        window?.isHidden = true
        window = nil
        sdk = nil
        super.tearDown()
    }

    /// The bar 320 wide in a window: three previews of 88 with a step of 16 fit in it.
    private func shownBar(_ count: Int, video: Bool = true) -> PersonalizationStoriesBar {
        let bar = PersonalizationStoriesBar()
        bar.items = (0..<count).map { index in
            PersonalizationStoriesBar.Item(
                id: "\(index)", title: "Story \(index)", imageUrl: "https://cdn.test/\(index).png",
                videoUrl: video ? "https://cdn.test/\(index).mp4" : nil
            )
        }
        let screen = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        let host = UIViewController()
        screen.rootViewController = host
        bar.frame = CGRect(x: 0, y: 0, width: 320, height: bar.intrinsicContentSize.height)
        host.view.addSubview(bar)
        screen.isHidden = false
        window = screen
        bar.layoutIfNeeded()
        bar.updateVideos()
        return bar
    }

    private func videos(_ bar: PersonalizationStoriesBar) -> [PersonalizationStoryAvatarVideo] {
        bar.scrollView.subviews.compactMap { $0 as? UIStackView }.first?.arrangedSubviews
            .compactMap { ($0 as? PersonalizationStoryPreview)?.cover.avatarVideo } ?? []
    }

    private func playing(_ bar: PersonalizationStoriesBar) -> [Int] {
        videos(bar).enumerated().filter { $0.element.player != nil }.map(\.offset)
    }

    // MARK: - The feed

    func test_the_feed_gives_the_video_only_with_an_http_link() {
        func story(_ video: Any?) -> PersonalizationStory? {
            var object: [String: Any] = ["id": 5, "avatar": "https://cdn.test/5.png", "slides": [["id": 1, "type": "image"]]]
            object["avatar_video"] = video
            return PersonalizationStory(json: object, v3: true)
        }
        XCTAssertEqual(story("https://cdn.test/5.mp4")?.avatarVideoUrl, "https://cdn.test/5.mp4")
        XCTAssertEqual(story("HTTP://cdn.test/5.mp4")?.avatarVideoUrl, "HTTP://cdn.test/5.mp4")
        XCTAssertNil(story(nil)?.avatarVideoUrl, "a campaign without a video")
        XCTAssertNil(story("")?.avatarVideoUrl)
        XCTAssertNil(story("ftp://cdn.test/5.mp4")?.avatarVideoUrl)
        XCTAssertEqual(story("https://cdn.test/5.mp4")?.avatarUrl, "https://cdn.test/5.png", "the avatar stays the poster")
    }

    func test_the_preview_of_the_feed_has_the_video_and_the_folder_has_not() {
        stub.answers["block"] = #"{"status":"success","payload":{"id":1,"saved_count":1,"settings":{"save_button":"visible"},"#
            + #""stories":[{"id":5,"avatar":"https://cdn.test/5.png","avatar_video":"https://cdn.test/5.mp4","slides":[{"id":1,"type":"image","background":"https://cdn.test/1.jpg"}]},"#
            + #"{"id":6,"avatar":"https://cdn.test/6.png","slides":[{"id":2,"type":"image","background":"https://cdn.test/2.jpg"}]}]}}"#
        let widget = loadedWidget(sdk)
        XCTAssertEqual(widget.bar.items.map(\.videoUrl), ["https://cdn.test/5.mp4", nil, nil])
        XCTAssertEqual(widget.bar.items.map(\.imageUrl), ["https://cdn.test/5.png", "https://cdn.test/6.png", nil])
        XCTAssertEqual(widget.bar.items.last?.id, PersonalizationStories.savedFolderId)
    }

    // MARK: - When the video plays

    func test_the_video_is_not_played_with_reduce_motion_or_on_a_slow_network() {
        XCTAssertTrue(PersonalizationStoryAvatarVideo.isAllowed)
        PersonalizationStoryAvatarVideo.reducesMotion = { true }
        XCTAssertFalse(PersonalizationStoryAvatarVideo.isAllowed)
        PersonalizationStoryAvatarVideo.reducesMotion = { false }
        PersonalizationStoryAvatarVideo.isSlowNetwork = { true }
        XCTAssertFalse(PersonalizationStoryAvatarVideo.isAllowed)
    }

    func test_3g_is_slow_for_the_preview_but_not_for_a_video_slide() {
        typealias Network = PersonalizationStoryNetwork
        let hspa = "CTRadioAccessTechnologyHSDPA", lte = "CTRadioAccessTechnologyLTE", edge = "CTRadioAccessTechnologyEdge"
        XCTAssertTrue(Network.isSlow(constrained: false, cellular: true, radio: hspa, radios: Network.previewSlowRadios))
        XCTAssertFalse(Network.isSlow(constrained: false, cellular: true, radio: hspa), "slides keep 2G only")
        XCTAssertTrue(Network.isSlow(constrained: false, cellular: true, radio: edge, radios: Network.previewSlowRadios))
        XCTAssertFalse(Network.isSlow(constrained: false, cellular: true, radio: lte, radios: Network.previewSlowRadios))
        XCTAssertFalse(Network.isSlow(constrained: false, cellular: false, radio: hspa, radios: Network.previewSlowRadios), "Wi-Fi")
        XCTAssertTrue(Network.isSlow(constrained: true, cellular: false, radio: nil, radios: Network.previewSlowRadios), "Low Data Mode")
    }

    // MARK: - The bar

    func test_only_the_visible_previews_have_players_and_the_video_is_muted() {
        let bar = shownBar(8)
        XCTAssertEqual(playing(bar), [0, 1, 2], "three previews fit in 320")
        XCTAssertEqual(assets.count, 3, "the others are not loaded")
        let player = try? XCTUnwrap(videos(bar)[0].player)
        XCTAssertEqual(player?.isMuted, true)
        XCTAssertEqual(player?.allowsExternalPlayback, false)
        XCTAssertTrue(videos(bar).allSatisfy { !$0.isShowingVideo }, "the poster until the first frame")
    }

    func test_scrolling_moves_the_players_with_the_visible_previews() {
        let bar = shownBar(8)
        bar.scrollView.contentOffset = CGPoint(x: 400, y: 0)
        bar.updateVideos()
        XCTAssertEqual(playing(bar), [3, 4, 5, 6], "a preview partly on the screen plays too")
        XCTAssertLessThanOrEqual(playing(bar).count, 4)
    }

    func test_the_videos_stop_in_the_background_and_go_on_in_the_foreground() {
        let bar = shownBar(4)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertEqual(playing(bar), [])
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        XCTAssertEqual(playing(bar), [0, 1, 2])
    }

    func test_the_videos_stop_out_of_the_window_and_when_the_bar_is_hidden() {
        let bar = shownBar(4)
        bar.isHidden = true
        bar.updateVideos()
        XCTAssertEqual(playing(bar), [])
        bar.isHidden = false
        bar.updateVideos()
        XCTAssertEqual(playing(bar), [0, 1, 2])
        // The player on the full screen takes the feed out of the window.
        bar.removeFromSuperview()
        XCTAssertEqual(playing(bar), [])
    }

    func test_reduce_motion_and_a_slow_network_stop_the_playing_videos() {
        let bar = shownBar(3)
        PersonalizationStoryAvatarVideo.reducesMotion = { true }
        NotificationCenter.default.post(name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        XCTAssertEqual(playing(bar), [])
        PersonalizationStoryAvatarVideo.reducesMotion = { false }
        PersonalizationStoryAvatarVideo.isSlowNetwork = { true }
        NotificationCenter.default.post(name: PersonalizationStoryNetwork.didChange, object: nil)
        XCTAssertEqual(playing(bar), [])
        PersonalizationStoryAvatarVideo.isSlowNetwork = { false }
        NotificationCenter.default.post(name: PersonalizationStoryNetwork.didChange, object: nil)
        XCTAssertEqual(playing(bar), [0, 1, 2])
    }

    func test_previews_without_a_video_have_no_players() {
        let bar = shownBar(3, video: false)
        XCTAssertEqual(playing(bar), [])
        XCTAssertTrue(assets.isEmpty)
    }

    func test_a_video_that_fails_leaves_the_poster_and_is_not_tried_again() {
        let bar = shownBar(1)
        let video = videos(bar)[0]
        XCTAssertNotNil(video.player)
        let failed = expectation(description: "failed")
        func check() {
            if video.player == nil { return failed.fulfill() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: check)
        }
        check()
        wait(for: [failed], timeout: 5)
        XCTAssertTrue(PersonalizationStoryAvatarVideo.failed.contains("https://cdn.test/0.mp4"))
        XCTAssertFalse(video.isShowingVideo, "the poster")
        bar.updateVideos()
        XCTAssertNil(video.player, "not tried again")
        XCTAssertEqual(assets.count, 1)
    }

    func test_new_items_with_the_same_ids_change_the_video_in_place() {
        let bar = shownBar(2)
        var items = bar.items
        items[0].videoUrl = nil
        bar.items = items
        bar.updateVideos()
        XCTAssertEqual(playing(bar), [1])
    }
}
