//
//  ShopReviewsStackTests.swift
//  REES46Tests
//
//  The demo's reviews in the real `ShopNavigationController`: the list, the form it opens, a sent review,
//  and both leave the stack when their customer signs out or another one signs in. The real controllers by
//  their runtime names, as `ShopMessagesStackTests` does. The records are the app's own and are put back
//  after each test; a build with the local keys asks the stub server.
//

import XCTest
@testable import REES46

@MainActor
final class ShopReviewsStackTests: XCTestCase {

    private var window: UIWindow!
    private var kept: String?
    private let key = "demo_shop_customer"
    private let prefix = "demo_shop_reviews_"
    private let changed = Notification.Name("ShopSignIn.didChange")
    private lazy var keptRecords = Set(records)

    private var records: [String] {
        UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix(prefix) }
    }

    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipIf(ShopBackendKeys(info: Bundle.main.infoDictionary) != nil, "a build with the local keys has no stub")
        StubURLProtocol.install()
        kept = UserDefaults.standard.string(forKey: key)
        _ = keptRecords
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: UIScreen.main.bounds)
        // Each test has a customer of its own: what was sent stays till the end of the run.
        signIn(phone)
    }

    override func tearDown() async throws {
        if window != nil {
            window.isHidden = true
            window = nil
            UserDefaults.standard.set(kept, forKey: key)
            NotificationCenter.default.post(name: changed, object: nil)
            records.filter { !keptRecords.contains($0) }.forEach(UserDefaults.standard.removeObject)
            StubURLProtocol.uninstall()
        }
        try await super.tearDown()
    }

    private lazy var phone = "7123" + String(Int.random(in: 1_000_000...9_999_998))

    private func signIn(_ phone: String) {
        UserDefaults.standard.set(#"{"phone":"\#(phone)","firstName":"Anna"}"#, forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    private func signOut() {
        UserDefaults.standard.removeObject(forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    private func wait(_ seconds: TimeInterval) {
        spin(until: { false }, seconds: seconds)
    }

    private func settled(_ stack: UINavigationController, _ count: Int) -> Bool {
        spin(until: { stack.viewControllers.count == count && stack.transitionCoordinator == nil })
    }

    /// Home and the reviews with their list on the screen.
    private func openList() throws -> (stack: UINavigationController, list: UIViewController, screen: PersonalizationReviewsScreen) {
        let navigation = try XCTUnwrap(NSClassFromString("REES46Demo.ShopNavigationController") as? UINavigationController.Type)
        let type = try XCTUnwrap(NSClassFromString("REES46Demo.ShopReviewsViewController") as? UIViewController.Type)
        let list = type.init()
        let stack = navigation.init(rootViewController: UIViewController())
        window.rootViewController = stack
        window.makeKeyAndVisible()
        stack.setViewControllers([stack.viewControllers[0], list], animated: false)
        let screen = try XCTUnwrap(KitTest.views(PersonalizationReviewsScreen.self, in: list.view).first)
        XCTAssertTrue(spin(until: { screen.reviews != nil }), "the reviews are on the screen")
        return (stack, list, screen)
    }

    private func openForm(_ stack: UINavigationController, _ screen: PersonalizationReviewsScreen) throws -> PersonalizationNewReviewScreen {
        screen.waitingCard.item.sendActions(for: .touchUpInside)
        XCTAssertTrue(settled(stack, 3))
        return try XCTUnwrap(stack.topViewController.flatMap { KitTest.views(PersonalizationNewReviewScreen.self, in: $0.view).first })
    }

    func testASentReviewIsFirstInTheListAndTheLastOneClosesTheForm() throws {
        let (stack, _, screen) = try openList()
        XCTAssertEqual(screen.waitingCount, 3)
        XCTAssertEqual(screen.total, 12)
        let form = try openForm(stack, screen)
        XCTAssertEqual(form.items.count, 3)
        XCTAssertNil(form.onAddPhotos, "REES46's reviews take no photos")
        let names = form.items.map(\.name)
        for left in [2, 1, 0] {
            while form.stars.filledStars < 4 { form.stars.accessibilityIncrement() }
            form.send.button.sendActions(for: .touchUpInside)
            XCTAssertTrue(spin(until: { form.items.count == left && !form.isSubmitting }), "\(left) left")
        }
        XCTAssertTrue(settled(stack, 2), "the form is closed")
        XCTAssertTrue(spin(until: { screen.waitingCount == 0 && screen.total == 15 }))
        XCTAssertEqual(screen.reviews?.first?.name, names[2])
        XCTAssertEqual(screen.reviews?.first?.statusText, "On moderation")
        XCTAssertTrue(screen.waitingRow.isHidden)
    }

    func testBothScreensLeaveTheStackWithTheirCustomer() throws {
        for another in [false, true] {
            signIn(phone)
            let (stack, list, screen) = try openList()
            let form = try openForm(stack, screen)
            if another { signIn("71239999999") } else { signOut() }
            wait(1.2)
            XCTAssertEqual(stack.viewControllers.count, 1, "another customer: \(another)")
            XCTAssertNil(list.viewIfLoaded?.window)
            XCTAssertNil(form.window)
        }
    }

    func testTheSameCustomerKeepsThem() throws {
        let (stack, _, screen) = try openList()
        _ = try openForm(stack, screen)
        signIn(phone)
        wait(0.5)
        XCTAssertEqual(stack.viewControllers.count, 3)
    }
}
