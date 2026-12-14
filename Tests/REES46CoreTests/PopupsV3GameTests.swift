//
//  PopupsV3GameTests.swift
//  REES46CoreTests
//
//  Popups v3 while a game (`PersonalizationGames`) is on the screen — opening, open or still leaving:
//  a popup in its own window that is due then, by a trigger, the queue or `show(id:)`, waits for the
//  game without a `show` and comes once after it, if it still fits (its screen, the foreground,
//  frequency and limits). The web does not do so; the mobile SDKs do. Inline banners of a group are
//  part of the screen and do not wait.
//

import XCTest
import UIKit
@testable import REES46

final class PopupsV3GameTests: XCTestCase {

    private var clock: PopupsTestClock!
    private var backend: PopupsTestBackend!
    private var presenter: PopupsTestPresenter!
    private var images: PopupsTestImages!
    private var defaults: UserDefaults!
    private var suite = ""
    private var gameOnScreen = false
    private var engines: [PopupsV3Engine] = []

    override func setUp() {
        super.setUp()
        clock = PopupsTestClock()
        backend = PopupsTestBackend()
        presenter = PopupsTestPresenter()
        images = PopupsTestImages()
        suite = "popups-v3-game-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        gameOnScreen = false
        engines = []
    }

    override func tearDown() {
        engines = []
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    @discardableResult
    private func start(_ popups: [PopupV3?], screen: String? = nil) -> PopupsV3Engine {
        backend.list = .list(PopupsV3List(ttl: 300, popups: popups.compactMap { $0 }))
        let frequency = PopupsV3Frequency(defaults: defaults, now: { [unowned self] in self.clock.now }, sid: { "SID-1" }, testMode: { false })
        let engine = PopupsV3Engine(backend: backend, presenter: presenter, clock: clock, frequency: frequency, sid: { "SID-1" }, images: images)
        engine.gameOnScreen = { [unowned self] in self.gameOnScreen }
        if let screen { engine.screenOpened(screen) }
        engine.enabled = true
        engine.initFinished(flag: true)
        engines.append(engine)
        return engine
    }

    /// The game has left the screen.
    private func gameLeft(_ engine: PopupsV3Engine) {
        gameOnScreen = false
        engine.gameLeftScreen()
    }

    func test_a_popup_due_while_a_game_is_on_the_screen_waits_without_show_and_comes_once_after_it() {
        gameOnScreen = true
        let engine = start([PopupsTestDesigns.popup(1)])
        XCTAssertTrue(presenter.shown.isEmpty, "not over the game nor under it")
        XCTAssertEqual(backend.count(1, "show"), 0)
        XCTAssertEqual(engine.heldForGame.map(\.popup.id), [1])

        engine.gameLeftScreen()
        XCTAssertTrue(presenter.shown.isEmpty, "another game is still on the screen")

        gameLeft(engine)
        XCTAssertEqual(presenter.shown, [1])
        XCTAssertEqual(backend.count(1, "show"), 1, "show goes when the popup is on the screen")
        XCTAssertTrue(engine.heldForGame.isEmpty)
        engine.gameLeftScreen()
        XCTAssertEqual(presenter.shown, [1], "once")
        XCTAssertEqual(backend.count(1, "show"), 1)
    }

    /// The demo shop: the fullscreen 185 opens a game with its button and closes; the modal 182
    /// waiting in the queue for the slot does not come under the game, but after it.
    func test_the_queued_popup_freed_by_the_popup_that_opened_the_game_comes_after_the_game() {
        let engine = start([PopupsTestDesigns.popup(185, ["layout": "fullscreen"]), PopupsTestDesigns.popup(182)])
        XCTAssertEqual(presenter.shown, [185])
        XCTAssertEqual(engine.queue, [182])

        gameOnScreen = true
        presenter.close(185)
        XCTAssertEqual(presenter.shown, [185])
        XCTAssertEqual(backend.count(182, "show"), 0)
        XCTAssertTrue(engine.queue.isEmpty)
        XCTAssertEqual(engine.heldForGame.map(\.popup.id), [182])

        gameLeft(engine)
        XCTAssertEqual(presenter.shown, [185, 182])
        XCTAssertEqual(backend.count(182, "show"), 1)
    }

    func test_a_popup_held_for_a_game_is_not_shown_once_its_screen_was_left_meanwhile() {
        gameOnScreen = true
        let engine = start([PopupsTestDesigns.popup(1, ["target_screens": ["home"]])], screen: "home")
        XCTAssertEqual(engine.heldForGame.map(\.popup.id), [1])

        engine.screenOpened("cart")
        XCTAssertTrue(engine.heldForGame.isEmpty)
        gameLeft(engine)
        XCTAssertTrue(presenter.shown.isEmpty)
        XCTAssertEqual(backend.count(1, "show"), 0)
    }

    func test_a_popup_prepared_while_a_game_opens_waits_for_it() {
        let image = "https://cdn.test/popup.png"
        let engine = start([PopupsTestDesigns.popup(1, ["design": PopupsTestDesigns.text(image: image)])])
        XCTAssertTrue(presenter.shown.isEmpty, "its picture is loading")

        gameOnScreen = true
        images.finish(image)
        XCTAssertTrue(presenter.shown.isEmpty)
        XCTAssertEqual(backend.count(1, "show"), 0)

        gameLeft(engine)
        XCTAssertEqual(presenter.shown, [1])
        XCTAssertEqual(backend.count(1, "show"), 1)
    }

    func test_a_manual_popup_waits_for_the_game_too() throws {
        backend.popupsById[7] = try XCTUnwrap(PopupsTestDesigns.popup(7, ["trigger_type": "manual"]))
        let engine = start([])
        gameOnScreen = true
        engine.show(id: 7)
        XCTAssertTrue(presenter.shown.isEmpty)
        XCTAssertEqual(backend.count(7, "show"), 0)

        gameLeft(engine)
        XCTAssertEqual(presenter.shown, [7])
        XCTAssertEqual(backend.count(7, "show"), 1)
    }

    func test_a_popup_held_for_a_game_that_leaves_in_the_background_is_not_shown() {
        gameOnScreen = true
        let engine = start([PopupsTestDesigns.popup(1)])
        engine.enteredBackground()
        gameLeft(engine)
        engine.enteredForeground()
        XCTAssertTrue(presenter.shown.isEmpty)
        XCTAssertEqual(backend.count(1, "show"), 0)
    }

    func test_inline_banners_do_not_wait_for_a_game() {
        gameOnScreen = true
        let engine = start([PopupsTestDesigns.banner(520)])
        XCTAssertEqual(engine.banners(group: "home_top").map(\.id), [520])
    }

    func test_the_popups_of_an_sdk_ask_the_games() {
        let popups = PersonalizationPopups.detached
        let saved = PersonalizationGames.awaitPresenter
        defer {
            PersonalizationGames.close()
            PersonalizationGames.awaitPresenter = saved
        }
        PersonalizationGames.awaitPresenter = { _, _ in }
        XCTAssertFalse(popups.engine.gameOnScreen())
        Games.open("spring_wheel", sdk: StoriesFakeSDK(shopId: "popups-game-\(UUID().uuidString)"))
        XCTAssertTrue(popups.engine.gameOnScreen(), "a game that is opening counts")
        PersonalizationGames.close()
        XCTAssertFalse(popups.engine.gameOnScreen())
    }
}
