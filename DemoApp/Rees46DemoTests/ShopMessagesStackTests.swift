//
//  ShopMessagesStackTests.swift
//  REES46Tests
//
//  The demo's messages leave the stack when their customer signs out or another one signs in: the real
//  `ShopMessagesViewController` and the group's screen it opens, in the real `ShopNavigationController`,
//  reached by their runtime names, as `ShopProfileStackTests` does for the personal info. The record is the
//  app's own and is put back after each test; a build with the local keys asks the stub server.
//

import XCTest
@testable import REES46

@MainActor
final class ShopMessagesStackTests: XCTestCase {

    private var window: UIWindow!
    private var kept: String?
    private let key = "demo_shop_customer"
    private let changed = Notification.Name("ShopSignIn.didChange")

    override func setUp() {
        super.setUp()
        StubURLProtocol.install()
        StubURLProtocol.handler = { _ in
            StubReply(json: #"{"status":"success","payload":{"messages":[{"code":"a","type":"bulk","channel":"sms","body":"Hi","sent_at":"2026-12-22T11:00:00.000Z"}]}}"#)
        }
        kept = UserDefaults.standard.string(forKey: key)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: UIScreen.main.bounds)
        signIn("71231234568")
    }

    override func tearDown() {
        window.isHidden = true
        window = nil
        UserDefaults.standard.set(kept, forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
        // What the group's screen marked as read for this customer.
        UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix("demo_shop_messages_read_") && !keptRecords.contains($0) }
            .forEach(UserDefaults.standard.removeObject)
        StubURLProtocol.uninstall()
        super.tearDown()
    }

    private lazy var keptRecords = Set(UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix("demo_shop_messages_read_") })

    private func signIn(_ phone: String) {
        _ = keptRecords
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

    private func plain() -> UIViewController {
        let screen = UIViewController()
        screen.view.backgroundColor = .white
        return screen
    }

    /// Home, the messages; with `group` — the first group opened by a tap on its card.
    private func open(group: Bool) throws -> (stack: UINavigationController, messages: UIViewController, group: UIViewController?) {
        let navigation = try XCTUnwrap(NSClassFromString("REES46Demo.ShopNavigationController") as? UINavigationController.Type)
        let type = try XCTUnwrap(NSClassFromString("REES46Demo.ShopMessagesViewController") as? UIViewController.Type)
        let messages = type.init()
        let stack = navigation.init(rootViewController: plain())
        window.rootViewController = stack
        window.makeKeyAndVisible()
        stack.setViewControllers([stack.viewControllers[0], messages], animated: false)
        guard group else {
            wait(0.3)
            return (stack, messages, nil)
        }
        let cards = { KitTest.visible(PersonalizationMessageGroup.self, in: messages.view) }
        XCTAssertTrue(spin(until: { !cards().isEmpty }), "the groups are on the screen")
        cards().first?.sendActions(for: .touchUpInside)
        XCTAssertTrue(spin(until: { stack.viewControllers.count == 3 && stack.transitionCoordinator == nil }))
        return (stack, messages, stack.viewControllers.last)
    }

    private func assertClosed(_ stack: UINavigationController, _ screens: [UIViewController?], _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        wait(1.2)
        for screen in screens.compactMap({ $0 }) {
            XCTAssertFalse(stack.viewControllers.contains { $0 === screen }, "\(name): out of the stack", file: file, line: line)
            XCTAssertNil(screen.viewIfLoaded?.window, "\(name): out of the window", file: file, line: line)
        }
        let next = plain()
        stack.pushViewController(next, animated: true)
        wait(0.8)
        XCTAssertTrue(stack.topViewController === next && next.view.window != nil, "\(name): the stack is alive", file: file, line: line)
    }

    func testTheMessagesCloseWhenTheCustomerSignsOut() throws {
        let opened = try open(group: false)
        signOut()
        assertClosed(opened.stack, [opened.messages], "the messages")
    }

    func testBothScreensCloseWhenTheCustomerSignsOut() throws {
        let opened = try open(group: true)
        signOut()
        assertClosed(opened.stack, [opened.messages, opened.group], "the group over the messages")
    }

    func testBothScreensCloseForAnotherCustomerUnderAnotherScreen() throws {
        let opened = try open(group: true)
        opened.stack.pushViewController(plain(), animated: true)
        wait(1)
        signIn("71231234569")
        assertClosed(opened.stack, [opened.messages, opened.group], "another customer")
    }

    func testBothScreensCloseDuringTheGroupsPop() throws {
        let opened = try open(group: true)
        opened.stack.popViewController(animated: true)
        wait(0.12)
        signOut()
        assertClosed(opened.stack, [opened.messages, opened.group], "during the group's pop")
    }

    func testTheSameCustomerKeepsThem() throws {
        let opened = try open(group: true)
        signIn("71231234568")
        wait(0.5)
        XCTAssertEqual(opened.stack.viewControllers.count, 3)
        XCTAssertTrue(opened.stack.topViewController === opened.group)
    }
}
