import XCTest
import REES46

/// The account's main screen as an app sees it. This file imports the SDK without `@testable`: it
/// compiles only while everything a host fills — the profile, the loyalty card, the handlers, the
/// badges, the texts, the instance and the screen's code — stays public. Nothing reaches a server.
final class PersonalizationAccountPublicApiTests: XCTestCase {

    func testTheDefaultsAreTheSameOnEveryPlatform() {
        let screen = PersonalizationAccountScreen()
        XCTAssertEqual(screen.screenName, "account")
        XCTAssertEqual(PersonalizationAccountScreen.defaultScreenName, "account")
        XCTAssertEqual(
            [screen.ordersText, screen.favoritesText, screen.messagesText, screen.reviewsText, screen.subscriptionsText, screen.logoutText],
            ["Orders", "Favorites", "Messages", "Reviews", "Subscriptions", "Log out"]
        )
        XCTAssertEqual(screen.editLabel, "Edit")
        XCTAssertEqual(PersonalizationAccountScreen.defaultBalanceLabelText, "bonuses")
        XCTAssertEqual(PersonalizationAccountScreen.defaultLevelLabelText, "LEVEL")
        XCTAssertNil(screen.profile)
        XCTAssertNil(screen.loyalty)
        XCTAssertNil(screen.sdk)
        XCTAssertTrue(screen.isScrollEnabled)
    }

    func testAHostFillsEveryInput() {
        let screen = PersonalizationAccountScreen(shopId: "account-public")
        screen.shopId = "account-public"
        screen.screenName = nil
        screen.profile = PersonalizationAccountProfile(name: "User Name", details: "+7 (123) 123-45-67", onEdit: {})
        screen.loyalty = PersonalizationAccountLoyalty(
            balance: "50 550", balanceLabel: "бонусы", level: "Базовый", levelLabel: "Уровень", code: "2000012345678",
            stamps: 2, stampsTotal: 5, logoLoader: { _ in }, stripeLoader: { _ in }, emblemLoader: { _ in }
        )
        screen.loyaltyCard.cardColor = .blue
        screen.profileCard.avatar.image = nil
        screen.onOrders = {}
        screen.onFavorites = {}
        screen.onMessages = {}
        screen.onReviews = {}
        screen.onSubscriptions = {}
        screen.onLogout = {}
        screen.ordersBadge = 2
        screen.favoritesBadge = nil
        screen.messagesBadge = 0
        screen.reviewsBadge = 33
        screen.subscriptionsBadge = 1
        screen.ordersText = "Заказы"
        screen.favoritesText = "Избранное"
        screen.messagesText = "Сообщения"
        screen.reviewsText = "Отзывы"
        screen.subscriptionsText = "Подписки"
        screen.logoutText = "Выход"
        screen.editLabel = "Изменить"
        screen.isScrollEnabled = false
        screen.attach(FakeSDK(shopId: "account-public"))

        XCTAssertEqual(screen.profile?.name, "User Name")
        XCTAssertEqual(screen.loyalty?.balance, "50 550")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "User Name"), "UN")
        XCTAssertNotNil(screen.sdk)
    }
}

