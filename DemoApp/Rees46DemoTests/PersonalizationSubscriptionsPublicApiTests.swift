import XCTest
import REES46

/// The subscriptions screen as an app sees it. This file imports the SDK without `@testable`: it
/// compiles only while the screen's inputs, texts, rows of the host, links and callbacks stay public,
/// and the defaults are the same on every platform.
final class PersonalizationSubscriptionsPublicApiTests: XCTestCase {

    func testTheScreensDefaultsAreTheSameOnEveryPlatform() {
        let screen = PersonalizationSubscriptionsScreen(shopId: "subscriptions-public")
        XCTAssertEqual(screen.titleText, "Subscriptions")
        XCTAssertEqual(screen.subtitleText, "Choose which messages to receive:")
        XCTAssertEqual(screen.serviceTitleText, "Service notifications")
        XCTAssertEqual(screen.serviceDescriptionText, "About orders, delivery, payment and returns.")
        XCTAssertEqual(screen.emailText, "Email")
        XCTAssertEqual(screen.smsText, "SMS")
        XCTAssertEqual(screen.pushText, "Push notifications")
        XCTAssertEqual(screen.promoTitleText, "Promotional mailings")
        XCTAssertEqual(screen.promoDescriptionText, "Sales, discounts, new arrivals. Turning them off does not affect orders and bonuses")
        XCTAssertEqual(screen.mailingsText, "Receive mailings")
        XCTAssertEqual(screen.messengersText, "Messengers (WhatsApp/Telegram)")
        XCTAssertEqual(screen.otherTitleText, "Other messages")
        XCTAssertEqual(screen.triggeredText, "Triggered messages")
        XCTAssertEqual(screen.triggeredDescriptionText, "Abandoned cart, bonus reminders")
        XCTAssertEqual(screen.unsubscribeTitleText, "Unsubscribe")
        XCTAssertEqual(screen.unsubscribeAllText, "Unsubscribe from all mailings")
        XCTAssertEqual(screen.contactsTitleText, "Contacts:")
        XCTAssertEqual(screen.saveText, "Save changes")
        XCTAssertEqual(screen.alertText, "Keep at least one channel, or we will not be able to tell you about your delivery")
        XCTAssertEqual(screen.savedText, "Saved")
        XCTAssertEqual(screen.screenName, "subscriptions")
        XCTAssertEqual(PersonalizationSubscriptionsScreen.defaultScreenName, "subscriptions")
        XCTAssertTrue(screen.links.isEmpty)
        XCTAssertNil(screen.contacts)
        XCTAssertTrue(screen.customRows.isEmpty)
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.isSaving)
    }

    func testAHostSetsItsLinksContactsRowsAndCallbacks() throws {
        let screen = PersonalizationSubscriptionsScreen()
        let rules = try XCTUnwrap(URL(string: "https://example.com/rules"))
        screen.links = [PersonalizationSubscriptionLink(title: "Mailing rules", url: rules)]
        screen.contacts = "support@example.com"
        screen.customRows = [
            PersonalizationSubscriptionRow(id: "courier_call", section: .service, title: "Courier call", description: nil, value: true),
            PersonalizationSubscriptionRow(id: "offers_call", section: .promo, title: "Calls with offers", value: false),
            PersonalizationSubscriptionRow(id: "news", section: .other, title: "News", description: "Once a week", value: true)
        ]
        screen.onBack = {}
        screen.onError = { (_: SdkError) in }
        screen.onLinkClick = { (_: URL) in }
        screen.onContactClick = { (_: String) in }
        screen.onSaveCustom = { (_: [String: Bool]) in }
        screen.screenName = nil
        XCTAssertEqual(screen.links.first?.url, rules)
        XCTAssertEqual(screen.customRows.map(\.section), [PersonalizationSubscriptionSection.service, .promo, .other])
        XCTAssertEqual(screen.customRows.last?.description, "Once a week")
    }
}
