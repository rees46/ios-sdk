//
//  StoriesV3Stub.swift
//  REES46CoreTests
//
//  The API v3 of stories without the network: GET answers by the path of the address, POST bodies
//  (events) and GET addresses are recorded.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3Stub {

    private let lock = NSLock()
    private var posted: [[String: Any]] = []
    private var requested: [URL] = []
    /// Answers of GET by the last path component (`block`, `saved`…); without one — an empty feed.
    var answers: [String: String] = [:]
    private let saved: ((URLRequest, @escaping (Data?, URLResponse?, Error?) -> Void) -> Void)

    init() {
        saved = StoriesApiV3.transport
        StoriesApiV3.transport = { [unowned self] request, completion in
            let url = request.url!
            let ok = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
            self.lock.lock()
            if request.httpMethod == "POST" {
                self.posted.append(request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:])
                self.lock.unlock()
                return completion(Data("{}".utf8), ok, nil)
            }
            self.requested.append(url)
            let answer = self.answers[url.lastPathComponent] ?? #"{"status":"success","payload":{"id":1,"stories":[]}}"#
            self.lock.unlock()
            completion(Data(answer.utf8), ok, nil)
        }
    }

    func restore() {
        _ = StoriesApiV3.eventsInFlight.wait(timeout: .now() + 2)
        StoriesApiV3.transport = saved
    }

    /// Event bodies, once the events in flight are answered.
    func sent() -> [[String: Any]] {
        _ = StoriesApiV3.eventsInFlight.wait(timeout: .now() + 2)
        lock.lock()
        defer { lock.unlock() }
        return posted
    }

    /// Events on the wire, sorted: their order there is not fixed.
    func sentEvents() -> [String] {
        sent().compactMap { $0["event"] as? String }.sorted()
    }

    var gets: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return requested
    }
}

/// Listener of SDK events for the tests.
final class StoriesEventRecorder: PersonalizationEventListener {
    private(set) var events: [PersonalizationEvent] = []
    func personalizationSDK(didEmit event: PersonalizationEvent) { events.append(event) }
    var types: [String] { events.map(\.type) }
}

extension XCTestCase {

    /// The widget on a v3 feed, loaded.
    func loadedWidget(_ sdk: PersonalizationSDK, code: String = "block") -> PersonalizationStories {
        let widget = PersonalizationStories(code: code, apiV3Domain: "app.test")
        let loaded = expectation(description: "loaded")
        widget.onLoaded = { _ in loaded.fulfill() }
        widget.attach(sdk)
        wait(for: [loaded], timeout: 5)
        return widget
    }

    /// The viewer in a window, its first page settled.
    func showViewer(_ viewer: PersonalizationStoriesViewController, keep window: inout UIWindow?) throws -> PersonalizationStoryPageViewController {
        let screen = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        screen.rootViewController = viewer
        screen.isHidden = false
        window = screen
        let page = try XCTUnwrap(viewer.pager.viewControllers?.first as? PersonalizationStoryPageViewController)
        viewer.settle(on: page)
        viewer.hasAppeared = true
        return page
    }

    func json(_ text: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }
}
