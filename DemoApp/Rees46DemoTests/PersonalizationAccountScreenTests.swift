import XCTest
@testable import REES46

/// The account's main screen over the host's data and a fake SDK: an item only with its handler, the
/// badges above zero, the profile card and the loyalty card from the host (or none), the initials, the
/// pencil with `onEdit`, every tap to its own handler, "Log out" that only calls the host, the paddings
/// and gaps, the scroll, the empty screen, and the screen's code for popups v3 — with an instance,
/// found by the shop, or none. Nothing reaches a server.
final class PersonalizationAccountScreenTests: XCTestCase {

    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var screen: PersonalizationAccountScreen!
    private var reported: [String] = []
    private var registered: [PersonalizationSDK] = []

    override func setUp() {
        super.setUp()
        // Never shown: the screen lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        sdk = FakeSDK(shopId: "account-screen-tests")
        reported = []
        screen = makeScreen()
    }

    override func tearDown() {
        screen.removeFromSuperview()
        screen = nil
        registered.forEach { SdkRegistry.shared.unregister($0) }
        registered = []
        sdk = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeScreen(shopId: String? = nil) -> PersonalizationAccountScreen {
        let screen = PersonalizationAccountScreen(shopId: shopId)
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        return screen
    }

    /// An explicit instance and the screen on the window: one show.
    private func open() {
        screen.attach(sdk)
        show()
    }

    private func show() {
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    /// A fake instance of a new shop in the registry, as `Rees46` would have it.
    private func register(_ shop: String) -> FakeSDK {
        let fake = FakeSDK(shopId: shop)
        SdkRegistry.shared.register(shopId: shop, sdk: fake)
        registered.append(fake)
        return fake
    }

    private func item(_ item: AccountMenuItem) -> PersonalizationMenuItem {
        guard let view = screen.menuItems[item] else {
            XCTFail("no row for \(item)")
            return PersonalizationMenuItem()
        }
        return view
    }

    /// The items on screen, in the order they stand.
    private var shownItems: [String] {
        screen.content.arrangedSubviews.compactMap { view in
            guard let row = view as? PersonalizationMenuItem, !row.isHidden else { return nil }
            return row.text
        }
    }

    /// Every item with a handler that writes its name into `taps`.
    private func handleAll(into taps: @escaping (String) -> Void) {
        screen.onOrders = { taps("orders") }
        screen.onFavorites = { taps("favorites") }
        screen.onMessages = { taps("messages") }
        screen.onReviews = { taps("reviews") }
        screen.onSubscriptions = { taps("subscriptions") }
        screen.onLogout = { taps("logout") }
    }

    private func fullScreen() {
        screen.profile = PersonalizationAccountProfile(name: "User Name", details: "+7 (123) 123-45-67", onEdit: {})
        screen.loyalty = PersonalizationAccountLoyalty(balance: "50 550", level: "Basic", code: "2000012345678", stamps: 2, stampsTotal: 5)
        handleAll { _ in }
    }

    private var editButton: PersonalizationButton? {
        KitTest.visible(PersonalizationButton.self, in: screen.profileCard).first
    }

    private func png(_ image: UIImage?) -> Data? {
        image?.pngData()
    }

    // MARK: - The menu

    func testAnItemWithoutAHandlerIsHidden() {
        open()
        XCTAssertEqual(shownItems, [])

        screen.onFavorites = {}
        screen.onSubscriptions = {}
        XCTAssertEqual(shownItems, ["Favorites", "Subscriptions"])

        screen.onFavorites = nil
        XCTAssertEqual(shownItems, ["Subscriptions"])
    }

    func testTheItemsStandInTheLayoutsOrderWithTheKitsIconsAndLogOutHasNoArrow() {
        handleAll { _ in }
        open()
        XCTAssertEqual(shownItems, ["Orders", "Favorites", "Messages", "Reviews", "Subscriptions", "Log out"])

        let icons: [AccountMenuItem: UIImage?] = [
            .orders: PersonalizationIcons.bags, .favorites: PersonalizationIcons.heart,
            .messages: PersonalizationIcons.messageCenter, .reviews: PersonalizationIcons.star,
            .subscriptions: PersonalizationIcons.envelope, .logout: PersonalizationIcons.logOut
        ]
        for (kind, icon) in icons {
            XCTAssertNotNil(icon, "\(kind): the kit has the icon")
            XCTAssertEqual(png(item(kind).icon), png(icon), "\(kind)")
        }
        for kind in AccountMenuItem.allCases {
            XCTAssertEqual(item(kind).showArrow, kind != .logout, "\(kind): an arrow on every item but Log out")
        }
    }

    func testABadgeIsShownOnlyAboveZero() {
        handleAll { _ in }
        open()
        XCTAssertNil(item(.orders).badge, "nil — no badge")
        screen.ordersBadge = 0
        XCTAssertNil(item(.orders).badge, "0 — no badge")
        screen.ordersBadge = -1
        XCTAssertNil(item(.orders).badge)
        screen.ordersBadge = 2
        XCTAssertEqual(item(.orders).badge, "2")
        screen.reviewsBadge = 33
        XCTAssertEqual(item(.reviews).badge, "33")
        screen.ordersBadge = nil
        XCTAssertNil(item(.orders).badge)
    }

    func testEveryBadgeGoesOnItsOwnItem() {
        handleAll { _ in }
        screen.ordersBadge = 1
        screen.favoritesBadge = 2
        screen.messagesBadge = 3
        screen.reviewsBadge = 4
        screen.subscriptionsBadge = 5
        open()
        XCTAssertEqual(
            AccountMenuItem.allCases.map { item($0).badge },
            ["1", "2", "3", "4", "5", nil]
        )
    }

    func testEveryTapCallsItsOwnHandler() {
        var taps: [String] = []
        handleAll { taps.append($0) }
        open()
        for kind in AccountMenuItem.allCases {
            item(kind).sendActions(for: .touchUpInside)
        }
        XCTAssertEqual(taps, ["orders", "favorites", "messages", "reviews", "subscriptions", "logout"])
    }

    func testLogOutOnlyCallsTheHost() {
        fullScreen()
        var logouts = 0
        screen.onLogout = { logouts += 1 }
        open()
        XCTAssertEqual(reported, ["account"])

        item(.logout).sendActions(for: .touchUpInside)

        XCTAssertEqual(logouts, 1)
        XCTAssertNotNil(screen.window, "the kit does not leave the screen")
        XCTAssertFalse(screen.profileCard.isHidden, "nor wipe what the host gave")
        XCTAssertFalse(screen.loyaltyCard.isHidden)
        XCTAssertEqual(screen.profile?.name, "User Name")
        XCTAssertEqual(reported, ["account"], "nothing is reported")
        XCTAssertTrue(sdk.trackedEvents.isEmpty, "and nothing is sent")
    }

    func testTheTextsAreEnglishByDefaultAndTheHostsOtherwise() {
        handleAll { _ in }
        open()
        XCTAssertEqual(PersonalizationAccountScreen.defaultOrdersText, "Orders")
        XCTAssertEqual(PersonalizationAccountScreen.defaultLogoutText, "Log out")

        screen.ordersText = "Заказы"
        screen.favoritesText = "Избранное"
        screen.messagesText = "Сообщения"
        screen.reviewsText = "Отзывы"
        screen.subscriptionsText = "Подписки"
        screen.logoutText = "Выход"
        XCTAssertEqual(shownItems, ["Заказы", "Избранное", "Сообщения", "Отзывы", "Подписки", "Выход"])

        screen.ordersText = nil
        screen.logoutText = ""
        XCTAssertEqual(screen.ordersText, "Orders", "nil is the default")
        XCTAssertEqual(screen.logoutText, "Log out", "so is an empty text")
        XCTAssertEqual(shownItems.first, "Orders")
        XCTAssertEqual(shownItems.last, "Log out")
    }

    // MARK: - The profile

    func testNoProfileNoCard() {
        open()
        XCTAssertTrue(screen.profileCard.isHidden)
    }

    func testTheProfileShowsTheNameTheDetailsAndTheInitials() {
        screen.profile = PersonalizationAccountProfile(name: "User Name", details: "+7 (123) 123-45-67")
        open()
        XCTAssertFalse(screen.profileCard.isHidden)
        XCTAssertEqual(screen.profileCard.name, "User Name")
        XCTAssertEqual(screen.profileCard.details, "+7 (123) 123-45-67")
        XCTAssertEqual(screen.profileCard.avatar.initials, "UN")
        XCTAssertEqual(KitTest.texts(in: screen.profileCard), ["UN", "User Name", "+7 (123) 123-45-67"])

        screen.profile = nil
        XCTAssertTrue(screen.profileCard.isHidden)
    }

    func testAnEmptyNameIsNoCardEvenWithDetails() {
        screen.profile = PersonalizationAccountProfile(name: "   ", details: "+7 (123) 123-45-67")
        open()
        XCTAssertTrue(screen.profileCard.isHidden)
    }

    func testEmptyDetailsAreNoLine() {
        screen.profile = PersonalizationAccountProfile(name: "  User Name ", details: "")
        open()
        XCTAssertNil(screen.profileCard.details)
        XCTAssertEqual(screen.profileCard.name, "User Name", "the name is trimmed")
        XCTAssertEqual(KitTest.texts(in: screen.profileCard), ["UN", "User Name"])
    }

    func testTheInitialsAreTheFirstLettersOfTheFirstTwoWordsWithLetters() {
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "User Name"), "UN")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "oleg"), "O")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "  anna   maria  petrova "), "AM")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "иван петров"), "ИП")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "Jean-Luc Picard"), "JP")
        // A letter outside the basic plane stays whole; a word without letters gives none.
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "\u{1D49C}lice Bob"), "\u{1D49C}B")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "😀 smile"), "S")
        // A phone as the name (signed in by phone): no letters, no initials — not "+(".
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "+7 (999) 123-45-67"), "")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "+7 Anna (Lee)"), "AL")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: "  "), "")
        XCTAssertEqual(PersonalizationAccountScreen.initials(of: nil), "")
    }

    func testThePencilOnlyWithOnEdit() {
        screen.profile = PersonalizationAccountProfile(name: "User Name")
        open()
        XCTAssertNil(editButton)

        var edits = 0
        screen.profile = PersonalizationAccountProfile(name: "User Name", onEdit: { edits += 1 })
        XCTAssertNotNil(editButton)
        editButton?.sendActions(for: .touchUpInside)
        XCTAssertEqual(edits, 1)
    }

    func testThePencilsLabelForVoiceOver() {
        screen.profile = PersonalizationAccountProfile(name: "User Name", onEdit: {})
        open()
        XCTAssertEqual(editButton?.accessibilityLabel, "Edit")
        screen.editLabel = "Изменить"
        XCTAssertEqual(editButton?.accessibilityLabel, "Изменить")
        screen.editLabel = nil
        XCTAssertEqual(editButton?.accessibilityLabel, "Edit")
    }

    // MARK: - The loyalty card

    func testNoLoyaltyNoCard() {
        open()
        XCTAssertTrue(screen.loyaltyCard.isHidden)
    }

    func testTheCardShowsTheHostsDataWithTheDefaultLabels() {
        screen.loyalty = PersonalizationAccountLoyalty(balance: "50 550", level: "Basic", code: "2000012345678", stamps: 2, stampsTotal: 5)
        open()
        let card = screen.loyaltyCard
        XCTAssertFalse(card.isHidden)
        XCTAssertEqual(card.balanceValue, "50 550")
        XCTAssertEqual(card.balanceLabel, "bonuses")
        XCTAssertEqual(card.fields, [.init(label: "LEVEL", value: "Basic")])
        XCTAssertEqual(card.code, "2000012345678")
        XCTAssertEqual(card.stamps, 2)
        XCTAssertEqual(card.stampsTotal, 5)
        XCTAssertTrue(KitTest.texts(in: card).contains("BONUSES"), "the card prints its labels in capitals")

        screen.loyalty = nil
        XCTAssertTrue(card.isHidden)
    }

    func testTheHostsLabels() {
        screen.loyalty = PersonalizationAccountLoyalty(balance: "50 550", balanceLabel: "бонусы", level: "Базовый", levelLabel: "Уровень")
        open()
        XCTAssertEqual(screen.loyaltyCard.balanceLabel, "бонусы")
        XCTAssertEqual(screen.loyaltyCard.fields, [.init(label: "Уровень", value: "Базовый")])

        screen.loyalty = PersonalizationAccountLoyalty(balance: "50 550", balanceLabel: "", level: "Basic", levelLabel: "")
        XCTAssertEqual(screen.loyaltyCard.balanceLabel, "bonuses", "an empty label is the default")
        XCTAssertEqual(screen.loyaltyCard.fields.first?.label, "LEVEL")
    }

    func testAnEmptyBalanceNoLevelAndNoCodeAreLeftOut() {
        screen.loyalty = PersonalizationAccountLoyalty(balance: "", balanceLabel: "бонусы", level: "", code: "")
        open()
        let card = screen.loyaltyCard
        XCTAssertFalse(card.isHidden, "the card is there")
        XCTAssertNil(card.balanceValue)
        XCTAssertNil(card.balanceLabel, "no balance — no label either")
        XCTAssertEqual(card.fields, [])
        XCTAssertNil(card.code)
    }

    func testTheHostsLoadersFillTheCardsImages() {
        var loaded: [String] = []
        screen.loyalty = PersonalizationAccountLoyalty(
            balance: "1",
            logoLoader: { _ in loaded.append("logo") },
            stripeLoader: { _ in loaded.append("stripe") },
            emblemLoader: { _ in loaded.append("emblem") }
        )
        open()
        XCTAssertEqual(loaded, ["logo", "stripe", "emblem"])
    }

    func testTheHostsColoursOnTheCardOutliveANewLoyalty() {
        screen.loyaltyCard.cardColor = .red
        screen.loyaltyCard.contentColor = .white
        screen.loyalty = PersonalizationAccountLoyalty(balance: "1")
        screen.loyalty = PersonalizationAccountLoyalty(balance: "2")
        XCTAssertEqual(screen.loyaltyCard.cardColor, .red)
        XCTAssertEqual(screen.loyaltyCard.contentColor, .white)
        XCTAssertEqual(screen.loyaltyCard.balanceValue, "2")
    }

    // MARK: - Layout

    private func frame(_ view: UIView) -> CGRect {
        KitTest.frame(view, in: screen.content)
    }

    func testPaddingsOf16AndGapsOf24BetweenTheBlocksAndTheItems() {
        fullScreen()
        open()
        let content = KitTest.frame(screen.content, in: screen.scroll)
        XCTAssertEqual(content.minX, 16)
        XCTAssertEqual(content.minY, 16)
        XCTAssertEqual(content.width, 402 - 32)
        XCTAssertEqual(screen.scroll.contentSize.height, content.maxY + 16, "16 below the last item")

        let blocks: [UIView] = [screen.profileCard, screen.loyaltyCard] + AccountMenuItem.allCases.map { item($0) }
        XCTAssertEqual(frame(blocks[0]).minY, 0)
        for (upper, lower) in zip(blocks, blocks.dropFirst()) {
            XCTAssertEqual(frame(lower).minY - frame(upper).maxY, 24, accuracy: 0.5)
        }
        for block in blocks {
            XCTAssertEqual(frame(block).width, 402 - 32)
        }
    }

    func testTheGapsStayWithoutTheHiddenBlocks() {
        screen.onFavorites = {}
        screen.onSubscriptions = {}
        open()
        let favorites = frame(item(.favorites))
        let subscriptions = frame(item(.subscriptions))
        XCTAssertEqual(favorites.minY, 0, "the first item takes the top without a profile or a card")
        XCTAssertEqual(subscriptions.minY - favorites.maxY, 24, accuracy: 0.5)
    }

    func testTheWholeContentScrolls() {
        fullScreen()
        screen.frame = CGRect(x: 0, y: 0, width: 402, height: 600)
        open()
        XCTAssertTrue(screen.scroll.isScrollEnabled)
        XCTAssertTrue(screen.profileCard.isDescendant(of: screen.scroll))
        XCTAssertTrue(item(.logout).isDescendant(of: screen.scroll))
        XCTAssertGreaterThan(screen.scroll.contentSize.height, screen.scroll.bounds.height)
    }

    func testWithoutItsOwnScrollTheScreenIsAsHighAsItsContent() {
        fullScreen()
        screen.isScrollEnabled = false
        let size = KitTest.fit(screen, width: 402)
        XCTAssertFalse(screen.scroll.isScrollEnabled)
        XCTAssertEqual(size.height, screen.content.bounds.height + 32, accuracy: 0.5)
        XCTAssertGreaterThan(size.height, 874, "the whole layout, taller than a phone")
    }

    func testNothingGivenIsAnEmptyScreen() {
        open()
        XCTAssertTrue(screen.profileCard.isHidden)
        XCTAssertTrue(screen.loyaltyCard.isHidden)
        XCTAssertEqual(shownItems, [])
        XCTAssertEqual(KitTest.texts(in: screen), [])
        XCTAssertEqual(screen.content.bounds.height, 0)
    }

    // MARK: - Popups v3

    func testTheScreenNameGoesOnEveryShow() {
        open()
        XCTAssertEqual(reported, ["account"])
        screen.removeFromSuperview()
        XCTAssertEqual(reported, ["account"])
        window.addSubview(screen)
        XCTAssertEqual(reported, ["account", "account"])
    }

    func testAScreenNameOfTheHost() {
        screen.screenName = "cabinet"
        open()
        XCTAssertEqual(reported, ["cabinet"])
    }

    func testNoScreenNameNoReport() {
        screen.screenName = nil
        open()
        XCTAssertTrue(reported.isEmpty)
        screen.screenName = "  "
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertTrue(reported.isEmpty, "a blank code is none")
    }

    func testNothingIsReportedBeforeTheScreenIsShown() {
        screen.attach(sdk)
        XCTAssertTrue(reported.isEmpty)
    }

    func testTheDefaultScreenNameIsAccount() {
        XCTAssertEqual(PersonalizationAccountScreen().screenName, "account")
        XCTAssertEqual(PersonalizationAccountScreen.defaultScreenName, "account")
    }

    // MARK: - A show in the middle of a view controller transition

    func testAShowInTheMiddleOfATransitionWaitsForItsEndAndACancelledOneIsNone() {
        let swipe = FakeTransition()
        screen.shows.transition = { _ in swipe }
        open()
        XCTAssertTrue(reported.isEmpty, "not yet: the transition goes on")
        swipe.cancel()
        XCTAssertTrue(reported.isEmpty, "a back swipe let go is no show")

        screen.removeFromSuperview()
        let pop = FakeTransition()
        screen.shows.transition = { _ in pop }
        show()
        XCTAssertTrue(reported.isEmpty)
        pop.finish()
        XCTAssertEqual(reported, ["account"])
    }

    func testAScreenThatLeftTheWindowBeforeTheEndOfTheTransitionIsNoShow() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open()
        screen.removeFromSuperview()
        transition.finish()
        XCTAssertTrue(reported.isEmpty)
    }

    func testAnInstanceFoundWhileTheTransitionGoesReportsOnceAtItsEnd() {
        let shop = "account-transition-\(UUID().uuidString.prefix(8))"
        _ = register(shop)
        screen = makeScreen(shopId: shop)
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        show()
        screen.screenName = "account"
        XCTAssertTrue(reported.isEmpty)
        transition.finish()
        XCTAssertEqual(reported, ["account"])
    }

    func testABackSwipeOfARealNavigationLetGoIsNoShowAndAPopThatGoesThroughIsOne() {
        let bottom = UIViewController()
        screen.frame = bottom.view.bounds
        screen.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        screen.attach(sdk)
        bottom.view.addSubview(screen)
        let navigation = UINavigationController(rootViewController: bottom)
        let swipeBack = SwipeBackNavigation()
        navigation.delegate = swipeBack
        let shown = UIWindow(frame: window.frame)
        shown.rootViewController = navigation
        shown.isHidden = false
        defer {
            shown.isHidden = true
            shown.rootViewController = nil
        }
        XCTAssertTrue(spin(until: { self.screen.window != nil }))
        navigation.pushViewController(UIViewController(), animated: false)
        XCTAssertTrue(spin(until: { self.screen.window == nil && navigation.transitionCoordinator == nil }))
        reported = []

        // The back swipe starts: the screen goes into the window under the top one...
        swipeBack.interactive = true
        navigation.popViewController(animated: true)
        XCTAssertTrue(spin(until: { self.screen.window != nil }), "the screen under the top one is in the window")
        XCTAssertNotNil(KitScreenShows.transition(of: screen), "in the middle of the navigation's transition")
        XCTAssertTrue(reported.isEmpty, "not a show yet")

        // ...and is let go.
        swipeBack.swipe?.update(0.3)
        swipeBack.swipe?.cancel()
        XCTAssertTrue(spin(until: { navigation.transitionCoordinator == nil && self.screen.window == nil }))
        XCTAssertEqual(navigation.viewControllers.count, 2, "the top screen stays")
        XCTAssertTrue(reported.isEmpty, "a back swipe let go is no show")

        // A pop that goes through is one.
        swipeBack.interactive = false
        navigation.popViewController(animated: true)
        XCTAssertTrue(spin(until: { navigation.transitionCoordinator == nil && navigation.viewControllers.count == 1 }))
        XCTAssertTrue(spin(until: { !self.reported.isEmpty }, seconds: 1))
        XCTAssertNotNil(screen.window)
        XCTAssertEqual(reported, ["account"])
    }

    // MARK: - The instance

    func testWithoutAnInstanceTheScreenWorksAndReportsNothing() {
        screen = makeScreen(shopId: "account-unknown-\(UUID().uuidString.prefix(8))")
        var taps: [String] = []
        fullScreen()
        handleAll { taps.append($0) }
        show()

        XCTAssertNil(screen.sdk)
        XCTAssertTrue(reported.isEmpty)
        XCTAssertFalse(screen.profileCard.isHidden)
        item(.favorites).sendActions(for: .touchUpInside)
        XCTAssertEqual(taps, ["favorites"])
    }

    func testTheShopsInstanceIsFoundAndTheScreenReported() {
        let shop = "account-found-\(UUID().uuidString.prefix(8))"
        let fake = register(shop)
        screen = makeScreen(shopId: shop)
        show()
        XCTAssertTrue(screen.sdk as AnyObject? === fake)
        XCTAssertEqual(reported, ["account"])
    }

    func testAnInstanceRegisteredLaterIsTakenOnTheScreen() {
        let shop = "account-later-\(UUID().uuidString.prefix(8))"
        screen = makeScreen(shopId: shop)
        show()
        XCTAssertNil(screen.sdk)

        let fake = register(shop)
        XCTAssertTrue(screen.sdk as AnyObject? === fake)
        XCTAssertEqual(reported, ["account"])
    }

    func testWithoutAScreenNameNoInstanceIsLookedUp() {
        let shop = "account-silent-\(UUID().uuidString.prefix(8))"
        _ = register(shop)
        screen = makeScreen(shopId: shop)
        screen.screenName = nil
        show()
        XCTAssertNil(screen.sdk)
        XCTAssertTrue(reported.isEmpty)

        screen.screenName = "account"
        XCTAssertNotNil(screen.sdk, "a code on screen looks the instance up")
        XCTAssertEqual(reported, ["account"])
    }

    func testSeveralShopsWithoutAShopIdReportNothing() {
        _ = register("account-a-\(UUID().uuidString.prefix(8))")
        _ = register("account-b-\(UUID().uuidString.prefix(8))")
        screen = makeScreen()
        screen.onFavorites = {}
        show()
        XCTAssertNil(screen.sdk, "not another shop's instance")
        XCTAssertTrue(reported.isEmpty)
        XCTAssertEqual(shownItems, ["Favorites"])
    }
}
