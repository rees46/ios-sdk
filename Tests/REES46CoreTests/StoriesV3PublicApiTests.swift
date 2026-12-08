//
//  StoriesV3PublicApiTests.swift
//  REES46CoreTests
//
//  DEV-4960: the stories feed on API v3, `handleLink` and popups v3 are public API. This file
//  imports the SDK without `@testable` and without SPI, the way an app does: it compiles only while
//  everything below stays public.
//

import XCTest
import UIKit
import REES46

final class StoriesV3PublicApiTests: XCTestCase {

    private var savedDomain: String?

    override func setUp() {
        super.setUp()
        savedDomain = PersonalizationStories.apiV3Domain
    }

    override func tearDown() {
        PersonalizationStories.apiV3Domain = savedDomain
        super.tearDown()
    }

    func test_the_v3_feed_is_switched_on_by_the_public_host() {
        PersonalizationStories.apiV3Domain = "app.example"
        let stories = PersonalizationStories(code: "block")
        XCTAssertEqual(stories.apiV3Domain, "app.example", "a widget takes the global host")
        stories.shareUrlTransform = { $0 }
        stories.pollTransport = nil
        stories.shareLabel = "Share"
        XCTAssertNil(PersonalizationStories(code: "block", apiV3Domain: nil).apiV3Domain, "its own nil keeps the old API")
        let widget = PersonalizationStoriesWidget(code: "block", apiV3Domain: "own.example", shareUrlTransform: { $0 })
        XCTAssertEqual(widget.apiV3Domain, "own.example")
    }

    func test_without_the_host_nothing_changes() {
        PersonalizationStories.apiV3Domain = nil
        XCTAssertNil(PersonalizationStories(code: "block").apiV3Domain)
        XCTAssertFalse(PersonalizationStories.handleLink(URL(string: "https://shop.example/?r46_stories=b&r46_story=5")!),
                       "without API v3 a stories link is not taken")
    }

    func test_handleLink_takes_only_stories_links() {
        PersonalizationStories.apiV3Domain = "app.example"
        XCTAssertFalse(PersonalizationStories.handleLink(URL(string: "https://shop.example/catalog?utm_source=tg")!))
        XCTAssertFalse(PersonalizationStories.handleLink(URL(string: "https://shop.example/?r46_stories=b&r46_story=x")!))
        let failed = expectation(description: "no SDK instance: onError, nothing shown")
        let taken: Bool = PersonalizationStories.handleLink(
            URL(string: "https://shop.example/promo?r46_stories=b&r46_story=5&r46_slide=7")!,
            shopId: "no-such-shop-\(UUID().uuidString)",
            onError: { _ in failed.fulfill() },
            onClose: { XCTFail("not shown") }
        )
        XCTAssertTrue(taken)
        wait(for: [failed], timeout: 5)
    }

    func test_popups_v3_are_public() {
        let sdk: PersonalizationSDK = StoriesFakeSDK(shopId: "shop")
        let popups: PersonalizationPopups = sdk.popups
        XCTAssertFalse(popups.isEnabled, "asleep until the host switches it on")
        XCTAssertEqual(PersonalizationPopups.defaultAppHost, "app.rees46.ru")
    }
}
