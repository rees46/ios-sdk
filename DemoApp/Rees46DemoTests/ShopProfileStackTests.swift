//
//  ShopProfileStackTests.swift
//  REES46Tests
//
//  The demo's personal info really leaves the stack when its customer signs out or another one signs
//  in: the real `ShopProfileEditViewController` in the real `ShopNavigationController`, reached by
//  their runtime names (the app's screens are not in the test target). After each case the screen is
//  out of the stack and out of the window, and the stack takes a new push. The record is the app's
//  own and is put back after each test; nothing reaches a server.
//

import XCTest
@testable import REES46

final class ShopProfileStackTests: XCTestCase {

    private var window: UIWindow!
    private var kept: String?
    private let key = "demo_shop_customer"
    private let changed = Notification.Name("ShopSignIn.didChange")

    override func setUp() {
        super.setUp()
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
        super.tearDown()
    }

    // MARK: - Helpers

    private func signIn(_ phone: String, post: Bool = true) {
        UserDefaults.standard.set(#"{"phone":"\#(phone)","firstName":"Anna"}"#, forKey: key)
        if post { NotificationCenter.default.post(name: changed, object: nil) }
    }

    private func signOut(post: Bool = true) {
        UserDefaults.standard.removeObject(forKey: key)
        if post { NotificationCenter.default.post(name: changed, object: nil) }
    }

    private func profile() throws -> UIViewController {
        let type = try XCTUnwrap(NSClassFromString("REES46Demo.ShopProfileEditViewController") as? UIViewController.Type)
        return type.init()
    }

    private func stack(_ list: [UIViewController]) throws -> UINavigationController {
        let type = try XCTUnwrap(NSClassFromString("REES46Demo.ShopNavigationController") as? UINavigationController.Type)
        let stack = type.init(rootViewController: list[0])
        window.rootViewController = stack
        window.makeKeyAndVisible()
        if list.count > 1 { stack.setViewControllers(list, animated: false) }
        wait(0.3)
        return stack
    }

    private func plain() -> UIViewController {
        let screen = UIViewController()
        screen.view.backgroundColor = .white
        return screen
    }

    private func wait(_ seconds: TimeInterval) {
        spin(until: { false }, seconds: seconds)
    }

    /// The screen is gone from the stack and the window; the stack still takes a push.
    private func assertClosed(_ profile: UIViewController, in stack: UINavigationController, _ name: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        wait(1.2)
        // A slow machine may still be in the middle of the transition.
        spin(until: { !stack.viewControllers.contains { $0 === profile } && profile.viewIfLoaded?.window == nil }, seconds: 5)
        XCTAssertFalse(stack.viewControllers.contains { $0 === profile }, "\(name): out of the stack", file: file, line: line)
        XCTAssertNil(profile.viewIfLoaded?.window, "\(name): out of the window", file: file, line: line)
        let next = plain()
        stack.pushViewController(next, animated: true)
        wait(0.8)
        XCTAssertTrue(spin(until: { stack.topViewController === next && next.view.window != nil }), "\(name): the stack is alive", file: file, line: line)
    }

    // MARK: - Signed out or another customer

    func testOnTop() throws {
        let profile = try profile()
        let stack = try stack([plain(), plain(), profile])
        signOut()
        assertClosed(profile, in: stack, "on top")
    }

    func testUnderAnotherScreen() throws {
        let profile = try profile()
        let stack = try stack([plain(), plain(), profile])
        stack.pushViewController(plain(), animated: true)
        wait(1)
        signOut()
        assertClosed(profile, in: stack, "under another screen")
    }

    func testAnotherCustomerUnderAnotherScreen() throws {
        let profile = try profile()
        let stack = try stack([plain(), plain(), profile, plain()])
        _ = profile.view
        signIn("71231234569")
        assertClosed(profile, in: stack, "another customer, not on top")
    }

    func testUnderAFullScreenModal() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile])
        let modal = plain()
        modal.modalPresentationStyle = .fullScreen
        stack.present(modal, animated: false)
        wait(0.5)
        signOut()
        wait(1)
        modal.dismiss(animated: false)
        assertClosed(profile, in: stack, "under a full-screen modal")
    }

    func testUnderASheet() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile])
        let sheet = plain()
        stack.present(sheet, animated: true)
        wait(1)
        signOut()
        wait(1)
        sheet.dismiss(animated: true)
        assertClosed(profile, in: stack, "under a sheet")
    }

    func testDuringAPresentation() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile])
        let sheet = plain()
        stack.present(sheet, animated: true)
        wait(0.1)
        signOut()
        wait(1)
        sheet.dismiss(animated: true)
        assertClosed(profile, in: stack, "during a presentation")
    }

    func testDuringADismissal() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile])
        let sheet = plain()
        stack.present(sheet, animated: true)
        wait(1)
        sheet.dismiss(animated: true)
        wait(0.1)
        signOut()
        assertClosed(profile, in: stack, "during a dismissal")
    }

    func testDuringItsOwnPush() throws {
        let profile = try profile()
        let stack = try stack([plain()])
        stack.pushViewController(profile, animated: true)
        wait(0.12)
        signOut()
        assertClosed(profile, in: stack, "during its own push")
    }

    func testInTheSameTurnAsItsPush() throws {
        let profile = try profile()
        let stack = try stack([plain()])
        stack.pushViewController(profile, animated: true)
        _ = profile.view
        signOut()
        assertClosed(profile, in: stack, "in the same turn as its push")
    }

    func testDuringAPushOverIt() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile])
        stack.pushViewController(plain(), animated: true)
        wait(0.12)
        signOut()
        assertClosed(profile, in: stack, "during a push over it")
    }

    func testDuringThePopBackToIt() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile, plain()])
        _ = profile.view
        stack.popViewController(animated: true)
        wait(0.12)
        signOut()
        assertClosed(profile, in: stack, "during the pop back to it")
    }

    func testDuringItsOwnPop() throws {
        let profile = try profile()
        let stack = try stack([plain(), plain(), profile])
        stack.popViewController(animated: true)
        wait(0.12)
        signOut()
        assertClosed(profile, in: stack, "during its own pop")
    }

    func testSignedOutWithNoNoteThenBackToIt() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile, plain()])
        _ = profile.view
        signOut(post: false)
        stack.popViewController(animated: true)
        assertClosed(profile, in: stack, "signed out with no note, then back to it")
    }

    func testPushedWhenSignedOut() throws {
        signOut()
        let profile = try profile()
        let stack = try stack([plain()])
        stack.pushViewController(profile, animated: true)
        assertClosed(profile, in: stack, "pushed when signed out")
    }

    func testTheSameCustomerKeepsIt() throws {
        let profile = try profile()
        let stack = try stack([plain(), profile])
        signIn("71231234568")
        wait(1.2)
        XCTAssertTrue(stack.topViewController === profile, "the same customer: the screen stays")
        XCTAssertNotNil(profile.viewIfLoaded?.window)
    }

    func testAClosedScreenIsReleased() throws {
        weak var released: UIViewController?
        let stack = try stack([plain()])
        try autoreleasepool {
            let profile = try profile()
            released = profile
            stack.pushViewController(profile, animated: false)
            wait(0.3)
            signOut()
        }
        XCTAssertTrue(spin(until: { released == nil }, seconds: 3), "the controller is released")
    }
}
