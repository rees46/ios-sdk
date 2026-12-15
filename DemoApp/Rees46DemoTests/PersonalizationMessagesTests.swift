import XCTest
@testable import REES46

/// The messages of the account: the group in the list and the bubble of an incoming message.
final class PersonalizationMessagesTests: XCTestCase {

    // MARK: - Group

    private func group(_ details: String = "Details") -> PersonalizationMessageGroup {
        let group = PersonalizationMessageGroup(title: "Title", details: details, time: "Now", unreadCount: 5)
        group.avatar.initials = "AV"
        group.onTap = {}
        return group
    }

    func testTheGroupHasTheSizesOfTheDesign() throws {
        let group = group()
        XCTAssertEqual(KitTest.fit(group, width: 360).height, 64)
        XCTAssertEqual(group.avatar.size, .sm)
        XCTAssertEqual(KitTest.frame(group.avatar, in: group), CGRect(x: 12, y: 12, width: 40, height: 40))
        let title = try XCTUnwrap(KitTest.label("Title", in: group))
        let details = try XCTUnwrap(KitTest.label("Details", in: group))
        let time = try XCTUnwrap(KitTest.label("Now", in: group))
        assertText(title, 16, 20, .semibold, PersonalizationColor.textPrimary)
        assertText(details, 14, 20, .regular, PersonalizationColor.textSecondary)
        assertText(time, 12, 16, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(KitTest.frame(title, in: group).minX, 64, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(title, in: group).minY, 12, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(details, in: group).minY, 32, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(time, in: group).maxX, 348, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(time, in: group).minY, 12, accuracy: 0.5)
        let badge = try XCTUnwrap(KitTest.visible(PersonalizationBadge.self, in: group).first)
        XCTAssertEqual(badge.size, .sm)
        XCTAssertEqual(badge.view, .info)
        XCTAssertEqual(KitTest.frame(badge, in: group).maxX, 348, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(badge, in: group).maxY, 52, accuracy: 0.5)
        let surface = try XCTUnwrap(group.subviews.first { $0.layer.cornerRadius == 16 })
        assertColor(surface.backgroundColor, PersonalizationColor.backgroundCard)
        XCTAssertEqual(group.layer.shadowOffset.height, PersonalizationElevation.e1[0].offsetY)
        let border = try XCTUnwrap(group.layer.sublayers?.first { $0.borderWidth == 1 })
        XCTAssertEqual(border.frame, CGRect(x: -1, y: -1, width: 362, height: 66), "outside")
        XCTAssertEqual(border.cornerRadius, 17)
    }

    func testTheRightColumnIsAsTallAsTheGroup() throws {
        let group = group("New promotions and discounts, new arrivals and special offers of the store")
        let height = KitTest.fit(group, width: 280).height
        XCTAssertGreaterThan(height, 64, "the details wrap")
        let badge = try XCTUnwrap(KitTest.visible(PersonalizationBadge.self, in: group).first)
        XCTAssertEqual(KitTest.frame(badge, in: group).maxY, height - 12, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(group.avatar, in: group).minY, 12, accuracy: 0.5)
    }

    func testTheBadgeOfTheGroup() {
        let group = group()
        for (count, text) in [(0, nil), (1, "1"), (99, "99"), (100, "99+"), (2000, "99+"), (-3, nil)] as [(Int, String?)] {
            group.unreadCount = count
            XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: group).first?.text, text, "\(count)")
        }
    }

    func testTheGroupIsOneElementOfVoiceOver() {
        let group = group()
        XCTAssertTrue(group.isAccessibilityElement)
        XCTAssertEqual(group.accessibilityLabel, "Title, Details, Now, 5 unread")
        XCTAssertEqual(group.accessibilityTraits, .button)
        group.unreadLabel = { "непрочитанных: \($0)" }
        XCTAssertEqual(group.accessibilityLabel, "Title, Details, Now, непрочитанных: 5")
        group.unreadCount = 0
        XCTAssertEqual(group.accessibilityLabel, "Title, Details, Now")
        group.onTap = nil
        XCTAssertEqual(group.accessibilityTraits, .staticText)
    }

    func testTheGroupIsTappedAsAWhole() {
        let group = group()
        KitTest.fit(group, width: 360)
        var taps = 0
        group.onTap = { taps += 1 }
        XCTAssertTrue(group.hitTest(CGPoint(x: 30, y: 30), with: nil) === group)
        XCTAssertTrue(group.hitTest(CGPoint(x: 340, y: 45), with: nil) === group)
        group.sendActions(for: .touchUpInside)
        XCTAssertEqual(taps, 1)
    }

    // MARK: - Message

    private func bubble(_ message: PersonalizationMessage) -> PersonalizationMessage.Bubble {
        KitTest.views(PersonalizationMessage.Bubble.self, in: message)[0]
    }

    func testTheMessageHasTheSizesOfTheDesign() throws {
        let message = PersonalizationMessage(title: "Title", text: "Message", time: "Now")
        XCTAssertEqual(KitTest.fit(message, width: 370).height, 72)
        let bubble = bubble(message)
        XCTAssertEqual(bubble.frame.minX, 8, "the tail has its place")
        let title = try XCTUnwrap(KitTest.label("Title", in: message))
        let text = try XCTUnwrap(KitTest.label("Message", in: message))
        let time = try XCTUnwrap(KitTest.label("Now", in: message))
        assertText(title, 12, 16, .semibold, PersonalizationColor.textPrimary)
        assertText(text, 12, 16, .regular, PersonalizationColor.textSecondary)
        assertText(time, 12, 16, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(KitTest.frame(title, in: message).origin, CGPoint(x: 20, y: 12))
        XCTAssertEqual(KitTest.frame(text, in: message).minY, 28, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(time, in: message).minY, 44, accuracy: 0.5)
        XCTAssertLessThan(bubble.bounds.width, 120, "as wide as its text")
        XCTAssertEqual((time.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.alignment, .right)
        XCTAssertEqual(message.accessibilityLabel, "Title, Message, Now")
    }

    func testTheBubbleIsNotWiderThan85PercentOfTheParent() {
        let message = PersonalizationMessage(title: "Title", text: String(repeating: "A long text of the message. ", count: 10), time: "9:00")
        KitTest.fit(message, width: 370)
        XCTAssertLessThanOrEqual(bubble(message).bounds.width, 370 * 0.85 + 0.5)
        XCTAssertGreaterThan(bubble(message).bounds.width, 280)
        XCTAssertGreaterThan(message.bounds.height, 100)
    }

    func testTheTitleAndTheTimeAreOptional() {
        let message = PersonalizationMessage(text: "Message")
        XCTAssertEqual(KitTest.fit(message, width: 370).height, 40)
        XCTAssertEqual(KitTest.texts(in: message), ["Message"])
        XCTAssertEqual(message.accessibilityLabel, "Message")
    }

    func testTheTailIsAtTheStartOfTheBottomEdge() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 72)
        let path = PersonalizationMessage.Bubble.path(in: rect, mirrored: false)
        XCTAssertEqual(path.bounds.minX, -8, accuracy: 0.01)
        XCTAssertEqual(path.bounds.maxX, 200, accuracy: 0.01)
        XCTAssertEqual(path.bounds.maxY, 72, accuracy: 0.01)
        XCTAssertTrue(path.contains(CGPoint(x: 0.5, y: 71)), "the corner at the tail is square")
        XCTAssertTrue(path.contains(CGPoint(x: -1, y: 71)))
        XCTAssertFalse(path.contains(CGPoint(x: -4, y: 66)), "the tail is cut by an arc")
        XCTAssertFalse(path.contains(CGPoint(x: 199.5, y: 71.5)), "the other corners are round")
        XCTAssertFalse(path.contains(CGPoint(x: 0.5, y: 0.5)))

        let mirrored = PersonalizationMessage.Bubble.path(in: rect, mirrored: true)
        XCTAssertEqual(mirrored.bounds.maxX, 208, accuracy: 0.01)
        XCTAssertEqual(mirrored.bounds.minX, 0, accuracy: 0.01)
    }
}
