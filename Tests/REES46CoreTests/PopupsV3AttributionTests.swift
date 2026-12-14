//
//  PopupsV3AttributionTests.swift
//  REES46CoreTests
//
//  DEV-4970: `stream` in the events of popups v3 and the order attribution to a popup — the source
//  `popup` with the id of the popup for 48 h after a tap on its link, and `recommended_by=popup&
//  recommended_code=<id>` in the address the app gets (unless the address has its own `recommended_by`).
//

import XCTest
import UIKit
@testable import REES46

final class PopupsV3AttributionTests: XCTestCase {

    private var stub: StoriesV3Stub!
    private var sdk: StoriesFakeSDK!
    /// The fake SDK keeps its source in the shared defaults (`trackingSourceStore` fallback).
    private let sources = TrackingSourceStoreImpl(store: .standard)

    override func setUp() {
        super.setUp()
        stub = StoriesV3Stub()
        sdk = StoriesFakeSDK(shopId: "popups-attribution-\(UUID().uuidString)")
        sources.clear()
    }

    override func tearDown() {
        stub.restore()
        sources.clear()
        sdk = nil
        super.tearDown()
    }

    // MARK: - stream

    func test_the_event_body_carries_the_stream() {
        let body = PopupsV3API.eventBody(shopId: "s", did: "d", sid: "i", event: "show", channel: nil, stream: "ios")
        XCTAssertEqual(body["stream"] as? String, "ios")
        XCTAssertEqual(body["event"] as? String, "show")
        let subscribe = PopupsV3API.eventBody(shopId: "s", did: "d", sid: "i", event: "subscribe", channel: "email", stream: "android")
        XCTAssertEqual(subscribe["stream"] as? String, "android")
        XCTAssertEqual(subscribe["channel"] as? String, "email")
    }

    func test_no_or_a_too_long_stream_is_not_sent() {
        XCTAssertNil(PopupsV3API.eventBody(shopId: "s", did: "d", sid: "i", event: "show", channel: nil)["stream"])
        XCTAssertNil(PopupsV3API.eventBody(shopId: "s", did: "d", sid: "i", event: "show", channel: nil, stream: "")["stream"])
        let long = String(repeating: "x", count: 65)
        XCTAssertNil(PopupsV3API.eventBody(shopId: "s", did: "d", sid: "i", event: "show", channel: nil, stream: long)["stream"],
                     "the server answers 400 to more than 64 characters")
        let limit = String(repeating: "x", count: 64)
        XCTAssertEqual(PopupsV3API.eventBody(shopId: "s", did: "d", sid: "i", event: "show", channel: nil, stream: limit)["stream"] as? String, limit)
    }

    func test_every_event_of_a_popup_goes_with_the_stream_of_the_sdk() {
        let api = PopupsV3API(sdk: sdk, appHost: { "app.test" }, apiHost: "https://api.test/")
        for event in ["show", "click", "close", "submit"] {
            api.sendEvent(popupId: 512, event: event, channel: nil)
        }
        api.sendEvent(popupId: 512, event: "subscribe", channel: "email")
        let predicate = NSPredicate { _, _ in self.stub.sent().count == 5 }
        wait(for: [expectation(for: predicate, evaluatedWith: nil)], timeout: 5)
        let sent = stub.sent()
        XCTAssertEqual(sent.compactMap { $0["event"] as? String }.sorted(), ["click", "close", "show", "submit", "subscribe"])
        XCTAssertEqual(Set(sent.compactMap { $0["stream"] as? String }), ["ios"], "the stream of /push")
        XCTAssertTrue(sent.allSatisfy { $0["stream"] != nil })
    }

    // MARK: - Marks of the address

    private func mark(_ link: String, _ id: Int = 512) -> String {
        guard let url = URL(string: link) else { return "not a URL" }
        return PopupV3Attribution.mark(url, popupId: id).absoluteString
    }

    func test_a_link_gets_the_marks_of_the_popup() {
        XCTAssertEqual(mark("https://shop.test/product/7"), "https://shop.test/product/7?recommended_by=popup&recommended_code=512")
        XCTAssertEqual(mark("https://shop.test/p?id=7&color=red#reviews"),
                       "https://shop.test/p?id=7&color=red&recommended_by=popup&recommended_code=512#reviews")
        XCTAssertEqual(mark("myapp://product/7"), "myapp://product/7?recommended_by=popup&recommended_code=512", "a deep link too")
        XCTAssertEqual(mark("https://shop.test/p?q=%D1%87%D0%B0%D0%B9"),
                       "https://shop.test/p?q=%D1%87%D0%B0%D0%B9&recommended_by=popup&recommended_code=512",
                       "the encoded query is kept as is")
    }

    func test_a_link_with_its_own_source_or_without_a_page_is_kept() {
        XCTAssertEqual(mark("https://shop.test/p?recommended_by=dynamic&recommended_code=x"),
                       "https://shop.test/p?recommended_by=dynamic&recommended_code=x")
        XCTAssertEqual(mark("https://shop.test/p?recommended_by=popup&recommended_code=1"),
                       "https://shop.test/p?recommended_by=popup&recommended_code=1")
        XCTAssertEqual(mark("mailto:shop@test.ru"), "mailto:shop@test.ru")
        XCTAssertEqual(mark("tel:+79990000000"), "tel:+79990000000")
        XCTAssertEqual(mark("/relative/path"), "/relative/path", "no scheme")
    }

    // MARK: - The source for 48 h

    func test_a_tap_on_a_link_of_a_popup_stores_the_source_and_hands_the_marked_link_to_the_app() {
        var opened: [URL] = []
        let actions = PopupV3SDKActions(sdk: sdk, appHost: "app.test", linkHandler: { opened.append($0); return true },
                                        popupId: 512, onEvent: { _, _ in })
        actions.open("https://shop.test/product/7")
        XCTAssertEqual(opened.map(\.absoluteString), ["https://shop.test/product/7?recommended_by=popup&recommended_code=512"])
        let stored = sources.currentSource()
        XCTAssertEqual(stored?.type, "popup")
        XCTAssertEqual(stored?.code, "512")
    }

    func test_a_link_the_host_does_not_take_goes_to_the_system_marked() {
        var system: [URL] = []
        let actions = PopupV3SDKActions(sdk: sdk, appHost: "app.test", linkHandler: { _ in false }, popupId: 77, onEvent: { _, _ in })
        actions.openSystem = { system.append($0) }
        actions.open("myapp://catalog?sale=1")
        XCTAssertEqual(system.map(\.absoluteString), ["myapp://catalog?sale=1&recommended_by=popup&recommended_code=77"])
        XCTAssertEqual(sources.currentSource()?.code, "77")
    }

    func test_a_product_of_the_recommendations_of_a_popup_stores_the_source() {
        var products: [String] = []
        let actions = PopupV3SDKActions(sdk: sdk, appHost: "app.test", linkHandler: nil,
                                        productHandler: { products.append($0.id); return true }, popupId: 9, onEvent: { _, _ in })
        actions.product(PersonalizationProduct(id: "sku-1", name: "Tea", price: "100"))
        XCTAssertEqual(products, ["sku-1"])
        XCTAssertEqual(sources.currentSource()?.type, "popup")
        XCTAssertEqual(sources.currentSource()?.code, "9")
    }

    func test_without_a_popup_nothing_is_attributed() {
        var opened: [URL] = []
        let actions = PopupV3SDKActions(sdk: sdk, appHost: "app.test", linkHandler: { opened.append($0); return true }, onEvent: { _, _ in })
        actions.open("https://shop.test/product/7")
        XCTAssertEqual(opened.map(\.absoluteString), ["https://shop.test/product/7"])
        XCTAssertNil(sources.currentSource())
    }

    func test_the_stored_source_colours_the_next_events_for_48_hours() {
        PopupV3Attribution.remember(popupId: 512, sdk: sdk)
        XCTAssertEqual(sources.currentSource()?.type, "popup")
        // The window of `setSource`: the same store and its 48 h.
        UserDefaults.standard.set(Date().timeIntervalSince1970 - 48 * 60 * 60 - 1, forKey: TrackingSourceStoreImpl.Keys.savedAt)
        XCTAssertNil(sources.currentSource(), "expired after 48 h")
    }
}
