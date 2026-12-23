//
//  ShopHomeColumnTests.swift
//  REES46Tests
//
//  The rows of the demo shop's Home (`ShopHomeColumn`, compiled into this target as well): the gaps of
//  the page with and without banners of the group, and no show of a banner the search mode hides. The
//  feed of popups v3 is made here: no SDK instance, no server.
//

import XCTest
@testable import REES46

final class ShopHomeColumnTests: XCTestCase {

    private final class Feed: PopupsV3Backend {
        var banners: [PopupV3] = []
        private(set) var events: [String] = []

        func fetchList(testMode: Bool, debug: Bool, completion: @escaping (PopupsV3ListResult) -> Void) {
            completion(.list(PopupsV3List(ttl: 300, popups: banners)))
        }

        func fetchPopup(id: Int, testMode: Bool, completion: @escaping (PopupV3?) -> Void) { completion(nil) }
        func sendEvent(popupId: Int, event: String, channel: String?) { events.append("\(event) \(popupId)") }
        func fetchPromoCode(listId: String, completion: @escaping (String?) -> Void) { completion(nil) }
    }

    private final class NoPopups: PopupsV3Presenting {
        func isOpen(_ id: Int) -> Bool { false }
        func canOpen(_ popup: PopupV3) -> (ok: Bool, reason: String?) { (false, "no popups here") }
        func present(_ presentation: PopupV3Presentation, completion: @escaping (Bool) -> Void) { completion(false) }
    }

    private let feed = Feed()
    private let presenter = NoPopups()
    private let suite = "ShopHomeColumnTests"
    private var engine: PopupsV3Engine!
    private var window: UIWindow!
    private var banners: PersonalizationBannerGroupView!
    private var bannersRow: UIView!
    private var column: ShopHomeColumn!
    private let searchRow = ShopHomeColumnTests.row(44)
    private let stories = ShopHomeColumnTests.row(100)
    private let recommender = ShopHomeColumnTests.row(200)
    private let categories = ShopHomeColumnTests.row(150)

    override func tearDown() {
        window?.isHidden = true
        window = nil
        engine = nil
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private static func row(_ height: CGFloat) -> UIView {
        let view = UIView()
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        return view
    }

    private func banner(_ id: Int, group: String = "mntest", rotation: String = "priority") throws -> PopupV3 {
        try XCTUnwrap(PopupV3(json: [
            "id": id, "layout": "inline", "placement": "slot", "frequency": "every_page", "priority": 100 - id,
            "banner_group": ["code": group, "rotation": rotation, "interval_seconds": 60],
            "design": [
                "rows": [["id": "r", "columns": [100]]],
                "elements": [["id": "t", "type": "text", "rowId": "r", "partIndex": 0, "style": ["message": "Banner \(id)"]]]
            ]
        ]))
    }

    /// Home's column on a screen of 390, over a feed of `popups`.
    private func show(_ popups: [PopupV3]) {
        feed.banners = popups
        let frequency = PopupsV3Frequency(defaults: UserDefaults(suiteName: suite)!, now: { Date() }, sid: { "SID" }, testMode: { false })
        engine = PopupsV3Engine(backend: feed, presenter: presenter, clock: PopupsV3SystemClock(), frequency: frequency, sid: { "SID" })
        engine.enabled = true
        engine.initFinished(flag: true)

        banners = PersonalizationBannerGroupView(code: "mntest")
        banners.attach(engine: engine) { popup, onEvent in
            PopupV3SDKActions(sdk: nil, appHost: "app.test", linkHandler: { _ in true }, popupId: popup.id, onEvent: onEvent)
        }
        bannersRow = UIView()
        banners.translatesAutoresizingMaskIntoConstraints = false
        bannersRow.addSubview(banners)
        column = ShopHomeColumn(
            searchRow: searchRow, banners: banners, bannersRow: bannersRow, stories: stories, recommender: recommender, categories: categories
        )
        column.translatesAutoresizingMaskIntoConstraints = false

        let root = UIViewController()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = root
        window.isHidden = false
        root.view.addSubview(column)
        NSLayoutConstraint.activate([
            banners.topAnchor.constraint(equalTo: bannersRow.topAnchor),
            banners.bottomAnchor.constraint(equalTo: bannersRow.bottomAnchor),
            banners.leadingAnchor.constraint(equalTo: bannersRow.leadingAnchor, constant: 16),
            banners.trailingAnchor.constraint(equalTo: bannersRow.trailingAnchor, constant: -16),
            column.topAnchor.constraint(equalTo: root.view.topAnchor),
            column.leadingAnchor.constraint(equalTo: root.view.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: root.view.trailingAnchor)
        ])
        layout()
    }

    private func layout() {
        for _ in 0..<2 { window.layoutIfNeeded() }
        banners.checkVisibility()
    }

    private func assertGapsWithBanners(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(bannersRow.isHidden, file: file, line: line)
        XCTAssertGreaterThan(bannersRow.frame.height, 0, file: file, line: line)
        XCTAssertEqual(bannersRow.frame.minY - searchRow.frame.maxY, 12, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(stories.frame.minY - bannersRow.frame.maxY, 24, accuracy: 0.01, file: file, line: line)
    }

    func testABannerIs12UnderTheSearchRowAnd24OverTheStories() throws {
        show([try banner(1), try banner(2)])
        XCTAssertEqual(banners.bannerIds, [1])
        assertGapsWithBanners()
        XCTAssertEqual(banners.frame.width, 390 - 32, accuracy: 0.01)
        XCTAssertEqual(recommender.frame.minY - stories.frame.maxY, 8, accuracy: 0.01)
        XCTAssertEqual(categories.frame.minY - recommender.frame.maxY, 8, accuracy: 0.01)
        XCTAssertEqual(feed.events, ["show 1"])
    }

    func testACarouselHasTheSameGaps() throws {
        show([try banner(1, rotation: "carousel"), try banner(2, rotation: "carousel")])
        XCTAssertEqual(banners.bannerIds, [1, 2])
        assertGapsWithBanners()
        XCTAssertEqual(feed.events, ["show 1"])
    }

    func testWithoutBannersOfTheGroupTheStoriesStay12UnderTheSearchRow() throws {
        for popups in [[], [try banner(1, group: "other")]] {
            show(popups)
            XCTAssertTrue(bannersRow.isHidden)
            XCTAssertEqual(stories.frame.minY - searchRow.frame.maxY, 12, accuracy: 0.01)
            XCTAssertEqual(recommender.frame.minY - stories.frame.maxY, 8, accuracy: 0.01)
            XCTAssertEqual(feed.events, [])
        }
    }

    func testTheSearchModeHidesTheGroupABannerThatComesMeanwhileIsShownOnlyAfterIt() throws {
        show([])
        column.isSearching = true
        XCTAssertTrue([bannersRow, stories, recommender, categories].allSatisfy(\.isHidden))
        XCTAssertFalse(searchRow.isHidden)

        feed.banners = [try banner(1)]
        // Another mode asks for the feed anew.
        engine.enteredBackground()
        engine.testMode = true
        engine.enteredForeground()
        layout()
        XCTAssertEqual(banners.bannerIds, [1], "the banner is in the group")
        XCTAssertTrue(bannersRow.isHidden)
        XCTAssertEqual(feed.events, [], "hidden: no show")

        column.isSearching = false
        layout()
        assertGapsWithBanners()
        XCTAssertFalse(stories.isHidden)
        XCTAssertEqual(feed.events, ["show 1"])
    }

    func testTheSearchModeOverAShownBannerAndBackKeepsItsPlace() throws {
        show([try banner(1)])
        column.isSearching = true
        layout()
        XCTAssertTrue(bannersRow.isHidden)
        column.isSearching = false
        layout()
        assertGapsWithBanners()
        XCTAssertEqual(feed.events, ["show 1"], "one drawing of the group, one show")
    }
}
