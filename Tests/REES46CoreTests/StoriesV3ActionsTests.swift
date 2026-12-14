//
//  StoriesV3ActionsTests.swift
//  REES46CoreTests
//
//  DEV-4937: the player buttons "Like", "Dislike", "Save" (`like_button` / `dislike_button` /
//  `save_button`, `action_color` / `action_active_color`), their state from `reaction` / `favorite`
//  and their events, the "Saved" folder at the end of the feed (`saved_count`, `GET …/saved`).
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3ActionsTests: XCTestCase {

    private var stub: StoriesV3Stub!
    private var sdk: StoriesFakeSDK!
    private var window: UIWindow?

    override func setUp() {
        super.setUp()
        stub = StoriesV3Stub()
        sdk = StoriesFakeSDK(shopId: "stories-actions-\(UUID().uuidString)")
    }

    override func tearDown() {
        stub.restore()
        window?.isHidden = true
        window = nil
        sdk = nil
        super.tearDown()
    }

    private static let story = #"{"id":5,"slides":[{"id":11,"type":"image","background":"https://cdn.test/1.jpg"},{"id":12,"type":"image","background":"https://cdn.test/2.jpg"}]}"#

    private func feed(settings: String, savedCount: Int = 0, stories: String = story) -> String {
        #"{"status":"success","payload":{"id":1,"saved_count":\#(savedCount),"settings":\#(settings),"stories":[\#(stories)]}}"#
    }

    private func slides(_ ids: [String]) -> [PersonalizationStorySlide] {
        ids.map { PersonalizationStorySlide(id: $0, kind: .image) }
    }

    // MARK: - Settings

    func test_the_buttons_of_the_theme_and_their_colors() {
        let all = PersonalizationStoriesSettings(payload: [
            "settings": ["save_button": "visible", "like_button": "visible", "dislike_button": "visible",
                         "action_color": "#00ff00", "action_active_color": "#ff0000"]
        ])
        XCTAssertEqual(all.actions, [.like, .dislike, .save], "the order of the web")
        XCTAssertEqual(all.actionActiveColor, PersonalizationStoryColors.parse(css: "#ff0000"))
        XCTAssertNotNil(all.actionActiveColor)
        XCTAssertEqual(PersonalizationStoriesSettings(payload: ["settings": ["dislike_button": "visible"]]).actions, [.dislike])
        XCTAssertEqual(PersonalizationStoriesSettings(payload: [:]).actions, [], "hidden by default")
        XCTAssertNil(PersonalizationStoriesSettings(payload: [:]).actionActiveColor)
    }

    func test_the_folder_needs_the_save_button_and_saved_campaigns() {
        XCTAssertTrue(PersonalizationStoriesSettings(saveButton: true, savedCount: 1).showsSavedFolder)
        XCTAssertFalse(PersonalizationStoriesSettings(saveButton: true, savedCount: 0).showsSavedFolder)
        XCTAssertFalse(PersonalizationStoriesSettings(saveButton: false, savedCount: 3).showsSavedFolder)
    }

    func test_the_next_reaction_removes_the_same_and_switches_the_other() {
        XCTAssertEqual(PersonalizationStoryAction.nextReaction(nil, .like), .like)
        XCTAssertNil(PersonalizationStoryAction.nextReaction(.like, .like))
        XCTAssertEqual(PersonalizationStoryAction.nextReaction(.like, .dislike), .dislike)
        var story = PersonalizationStory(id: "1", name: "S", slides: slides(["1"]))
        story.reaction = .dislike
        story.favorite = true
        XCTAssertFalse(PersonalizationStoryAction.like.isActive(for: story))
        XCTAssertTrue(PersonalizationStoryAction.dislike.isActive(for: story))
        XCTAssertTrue(PersonalizationStoryAction.save.isActive(for: story))
    }

    // MARK: - Player

    private func makeViewer(settings: PersonalizationStoriesSettings?, story: PersonalizationStory) -> (StoriesSession, PersonalizationStoriesViewController) {
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        session.settings = settings
        return (session, session.makeViewer(stories: [story], startIndex: 0))
    }

    func test_the_buttons_of_the_theme_are_on_the_page_with_the_state_of_the_campaign() throws {
        var story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        story.reaction = .like
        let settings = PersonalizationStoriesSettings(likeButton: true, dislikeButton: true, saveButton: true, actionColor: .green, actionActiveColor: .red)
        let (_, viewer) = makeViewer(settings: settings, story: story)
        let page = try showViewer(viewer, keep: &window)
        let bar = try XCTUnwrap(page.actionBar)
        XCTAssertEqual(bar.buttons.map(\.action), [.like, .dislike, .save])
        XCTAssertEqual(bar.buttons.map(\.isActive), [true, false, false], "restored from the feed")
        XCTAssertEqual(bar.button(.like)?.iconColor, .red)
        XCTAssertEqual(bar.button(.save)?.iconColor, .green)
        XCTAssertTrue(bar.buttons.allSatisfy { $0 is UIControl }, "a touch on them is theirs, not the page's tap or hold")
        XCTAssertTrue(bar.buttons.allSatisfy { $0.actions(forTarget: bar, forControlEvent: .touchUpInside)?.isEmpty == false }, "a tap goes to onTap")
    }

    func test_without_buttons_in_the_theme_there_is_no_bar() throws {
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        let (_, viewer) = makeViewer(settings: PersonalizationStoriesSettings(), story: story)
        XCTAssertNil(try showViewer(viewer, keep: &window).actionBar)
        let (_, plain) = makeViewer(settings: nil, story: story)
        window = nil
        XCTAssertNil(try showViewer(plain, keep: &window).actionBar)
    }

    func test_the_old_api_has_no_buttons() throws {
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11"]))
        let session = StoriesSession(sdk: sdk, code: "block")
        session.settings = PersonalizationStoriesSettings(likeButton: true)
        let viewer = session.makeViewer(stories: [story], startIndex: 0)
        XCTAssertNil(try showViewer(viewer, keep: &window).actionBar)
    }

    func test_taps_change_the_state_at_once_and_send_the_events_without_moving_the_slide() throws {
        let recorder = StoriesEventRecorder()
        sdk.addEventListener(recorder, source: .stories)
        let story = PersonalizationStory(id: "5", name: "S", slides: slides(["11", "12"]))
        let (session, viewer) = makeViewer(settings: PersonalizationStoriesSettings(likeButton: true, dislikeButton: true, saveButton: true), story: story)
        var changes: [(String, PersonalizationStoryAction, Bool)] = []
        session.onStoryChange = { story, action in changes.append((story.id, action, story.favorite)) }
        let page = try showViewer(viewer, keep: &window)
        let bar = try XCTUnwrap(page.actionBar)

        bar.onTap?(.like)
        XCTAssertEqual(viewer.stories[0].reaction, .like)
        XCTAssertEqual(bar.buttons.map(\.isActive), [true, false, false])
        bar.onTap?(.dislike)
        XCTAssertEqual(viewer.stories[0].reaction, .dislike, "the other reaction switches")
        bar.onTap?(.dislike)
        XCTAssertNil(viewer.stories[0].reaction, "a second tap removes it")
        bar.onTap?(.save)
        XCTAssertTrue(viewer.stories[0].favorite)
        XCTAssertEqual(bar.buttons.map(\.isActive), [false, false, true])
        bar.onTap?(.save)
        XCTAssertFalse(viewer.stories[0].favorite)

        XCTAssertEqual(page.slideIndex, 0, "the slide stays")
        XCTAssertTrue(viewer.state.pauses.isEmpty, "no pause")
        XCTAssertEqual(stub.sentEvents().filter { $0 != "preview_click" && $0 != "view" }, ["dislike", "favorite", "like", "unfavorite", "unlike"])
        XCTAssertTrue(stub.sent().filter { $0["event"] as? String == "like" }.allSatisfy { $0["slide_id"] as? String == "11" }, "the slide on screen")
        XCTAssertEqual(recorder.types.filter { ["like", "dislike", "unlike", "favorite", "unfavorite"].contains($0) },
                       ["like", "dislike", "unlike", "favorite", "unfavorite"])
        XCTAssertEqual(changes.map(\.1), [.like, .dislike, .dislike, .save, .save])
        XCTAssertEqual(changes.map(\.2), [false, false, false, true, false])
    }

    func test_the_widget_state_reaches_the_buttons_of_the_open_viewer() throws {
        stub.answers["block"] = feed(settings: #"{"like_button":"visible"}"#)
        let widget = loadedWidget(sdk)
        let session = StoriesSession(sdk: sdk, code: "block", v3Domain: "app.test")
        session.settings = widget.settings
        let viewer = session.makeViewer(stories: widget.stories, startIndex: 0)
        let page = try showViewer(viewer, keep: &window)
        viewer.updateStory("5") { $0.reaction = .like }
        XCTAssertEqual(page.actionBar?.button(.like)?.isActive, true)
    }

    // MARK: - The "Saved" folder

    private func folder(_ widget: PersonalizationStories) -> PersonalizationStoriesBar.Item? {
        widget.bar.items.last.flatMap { $0.id == PersonalizationStories.savedFolderId ? $0 : nil }
    }

    func test_the_folder_is_the_last_item_of_the_feed_when_there_are_saved_campaigns() {
        stub.answers["block"] = feed(settings: ##"{"save_button":"visible","action_active_color":"#ff0000"}"##, savedCount: 2)
        let widget = loadedWidget(sdk)
        XCTAssertEqual(widget.bar.items.count, 2)
        let item = folder(widget)
        XCTAssertEqual(item?.title, "Saved")
        XCTAssertNotNil(item?.icon)
        XCTAssertEqual(item?.iconColor, PersonalizationStoryColors.parse(css: "#ff0000"))
        XCTAssertEqual(widget.stories.count, 1, "the folder is not a campaign")
    }

    func test_no_folder_without_saved_campaigns_or_without_the_save_button() {
        stub.answers["block"] = feed(settings: #"{"save_button":"visible"}"#, savedCount: 0)
        XCTAssertNil(folder(loadedWidget(sdk)))
        stub.answers["block"] = feed(settings: #"{"save_button":"hidden"}"#, savedCount: 4)
        XCTAssertNil(folder(loadedWidget(sdk)))
    }

    func test_saving_shows_the_folder_and_unsaving_the_last_one_removes_it_without_a_new_feed() {
        stub.answers["block"] = feed(settings: #"{"save_button":"visible"}"#, savedCount: 0)
        let widget = loadedWidget(sdk)
        let feeds = stub.gets.count
        var story = widget.stories[0]
        story.favorite = true
        widget.storyChanged(story, .save)
        XCTAssertEqual(widget.settings?.savedCount, 1)
        XCTAssertNotNil(folder(widget))
        XCTAssertEqual(widget.stories[0].favorite, true, "the feed campaign has the new state")
        story.favorite = false
        widget.storyChanged(story, .save)
        XCTAssertEqual(widget.settings?.savedCount, 0)
        XCTAssertNil(folder(widget))
        XCTAssertEqual(stub.gets.count, feeds, "no new feed")
    }

    func test_setFavorite_of_the_widget_counts_the_folder_too() {
        stub.answers["block"] = feed(settings: #"{"save_button":"visible"}"#, savedCount: 1)
        let widget = loadedWidget(sdk)
        widget.setFavorite(true, storyId: "5")
        XCTAssertEqual(widget.settings?.savedCount, 2)
        widget.setFavorite(true, storyId: "5")
        XCTAssertEqual(widget.settings?.savedCount, 2, "no change — no count")
        widget.setFavorite(false, storyId: "5")
        XCTAssertEqual(widget.settings?.savedCount, 1)
    }

    func test_a_reaction_in_the_folder_goes_to_the_campaign_of_the_feed() {
        stub.answers["block"] = feed(settings: #"{"like_button":"visible","save_button":"visible"}"#, savedCount: 1)
        let widget = loadedWidget(sdk)
        var saved = widget.stories[0]
        saved.reaction = .like
        widget.storyChanged(saved, .like)
        XCTAssertEqual(widget.stories[0].reaction, .like)
        XCTAssertEqual(widget.settings?.savedCount, 1, "a like does not count")
    }

    func test_the_folder_request_has_the_parameters_of_the_feed() throws {
        let api = StoriesApiV3(domain: "app.test")
        let identity = StoriesApiV3.Identity(shopId: "s", did: "d", sid: "i", segment: "A", stream: "ios", testMode: true)
        let url = try XCTUnwrap(api.savedURL(code: "my block", identity: identity))
        XCTAssertEqual(url.path, "/api/v3/storefront/stories/my block/saved")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") }),
                       ["shop_id": "s", "did": "d", "sid": "i", "segment": "A", "stream": "ios", "testmode": "true"])
        XCTAssertFalse(items.contains { $0.name == "campaign_types" }, "the folder has no link campaigns")
    }

    func test_an_empty_folder_is_removed_from_the_feed() {
        stub.answers["block"] = feed(settings: #"{"save_button":"visible"}"#, savedCount: 3)
        stub.answers["saved"] = #"{"status":"success","payload":{"id":1,"stories":[]}}"#
        let widget = loadedWidget(sdk)
        XCTAssertNotNil(folder(widget))
        widget.openSavedFolder()
        let gone = expectation(description: "folder removed")
        func check() {
            if widget.settings?.savedCount == 0 { return gone.fulfill() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: check)
        }
        check()
        wait(for: [gone], timeout: 5)
        XCTAssertNil(folder(widget))
        XCTAssertTrue(stub.gets.contains { $0.lastPathComponent == "saved" })
    }

    func test_the_folder_opens_its_campaigns_in_the_player() throws {
        stub.answers["block"] = feed(settings: #"{"save_button":"visible"}"#, savedCount: 1)
        stub.answers["saved"] = #"{"status":"success","payload":{"id":1,"stories":[{"id":9,"favorite":true,"slides":[{"id":91,"type":"image","background":"https://cdn.test/9.jpg"}]}]}}"#
        let host = UIViewController()
        let screen = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        screen.rootViewController = host
        screen.isHidden = false
        window = screen
        let widget = loadedWidget(sdk)
        widget.hostViewController = host
        widget.bar.onItemTap?(try XCTUnwrap(folder(widget)), 1)
        let shown = expectation(description: "player")
        func check() {
            if let viewer = host.presentedViewController as? PersonalizationStoriesViewController {
                XCTAssertEqual(viewer.stories.map(\.id), ["9"])
                XCTAssertEqual(viewer.stories.first?.favorite, true)
                return shown.fulfill()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: check)
        }
        check()
        wait(for: [shown], timeout: 5)
        host.dismiss(animated: false)
    }

    func test_the_pinned_badge_is_public_under_its_new_name() {
        let badge: PersonalizationPinnedBadge = PersonalizationPinnedBadge()
        XCTAssertEqual(PersonalizationPinnedBadge.side, 24)
        XCTAssertNotNil(badge)
    }
}
