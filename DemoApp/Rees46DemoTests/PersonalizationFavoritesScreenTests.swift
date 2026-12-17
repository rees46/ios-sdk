import XCTest
@testable import REES46

/// The favorites screen over a store of its own and a fake SDK whose `recommend` answers are
/// scripted: the device's list at once, the loader rather than the empty state while the first
/// request goes, no request without a block code, the merge of the answer, an error or an empty
/// answer that leave the list, the heart that takes a product away, the screen following the store,
/// and the screen's code for popups v3. Nothing reaches a server.
final class PersonalizationFavoritesScreenTests: XCTestCase {

    private let suite = "PersonalizationFavoritesScreenTests"
    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var favorites: PersonalizationFavorites!
    private var screen: PersonalizationFavoritesScreen!
    private var reported: [String] = []
    private var errors: [SdkError] = []

    override func setUp() {
        super.setUp()
        // Never shown: the screen lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        UserDefaults().removePersistentDomain(forName: suite)
        sdk = FakeSDK(shopId: "favorites-screen-tests")
        favorites = PersonalizationFavorites(shopId: sdk.shopId, defaults: UserDefaults(suiteName: suite) ?? .standard)
        favorites.bind(sdk)
        PersonalizationFavorites.use(favorites, forShop: sdk.shopId)
        reported = []
        errors = []
        screen = PersonalizationFavoritesScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.onError = { [weak self] error in self?.errors.append(error) }
    }

    override func tearDown() {
        screen = nil
        PersonalizationFavorites.use(nil, forShop: "favorites-screen-tests")
        UserDefaults().removePersistentDomain(forName: suite)
        favorites = nil
        sdk = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// An explicit instance and the screen on the window: one show.
    private func open(blockCode: String? = nil) {
        screen.blockCode = blockCode
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func product(_ id: String) -> PersonalizationProduct {
        PersonalizationProduct(id: id, name: "Product \(id)", price: "10 ₽", brand: "Brand", ratingValue: "4,7", reviews: 257)
    }

    private func answer(_ ids: [String]) -> Result<RecommenderResponse, SdkError> {
        let items: [[String: Any]] = ids.map { ["id": $0, "name": "Server \($0)", "price": 9.0, "price_formatted": "9 ₽"] }
        return .success(RecommenderResponse(json: ["title": "Favorites", "recommends": items]))
    }

    private var shownIds: [String] {
        screen.products.map(\.id)
    }

    private var showsEmptyState: Bool {
        !screen.emptyState.isHidden && screen.catalog.isHidden
    }

    private var hearts: [PersonalizationHeartBadge] {
        KitTest.visible(PersonalizationHeartBadge.self, in: screen.catalog)
    }

    private var events: [String] {
        sdk.trackedEvents.map { event -> String in
            switch event {
            case .productAddedToFavorites(let id): return "wish \(id)"
            case .productRemovedFromFavorites(let id): return "remove_wish \(id)"
            case .synchronizeFavorites(let ids): return "full_wish \(ids)"
            default: return "other"
            }
        }
    }

    // MARK: - Without a block code

    func testWithoutABlockCodeTheServerIsNotAsked() {
        favorites.add(product("1"))
        open()
        XCTAssertTrue(sdk.recommendCalls.isEmpty)
        XCTAssertEqual(shownIds, ["1"])
        XCTAssertFalse(screen.catalog.isLoading)
        XCTAssertFalse(showsEmptyState)

        screen.blockCode = "   "
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertTrue(sdk.recommendCalls.isEmpty, "a blank code is none")
    }

    func testAnEmptyListWithoutABlockCodeShowsTheEmptyStateAtOnce() {
        open()
        XCTAssertTrue(showsEmptyState)
        XCTAssertFalse(screen.catalog.isLoading)
        XCTAssertEqual(KitTest.texts(in: screen.emptyState), ["You have not added any products to favorites yet."])
        XCTAssertEqual(screen.title.text, "Favorites")
    }

    // MARK: - With a block code

    func testTheLoaderAndNotTheEmptyStateWhileTheFirstRequestGoes() {
        sdk.holdsRecommend = true
        open(blockCode: "favorites-block")

        XCTAssertEqual(sdk.recommendCalls.count, 1)
        XCTAssertEqual(sdk.recommendCalls.first?.blockId, "favorites-block")
        XCTAssertEqual(sdk.recommendCalls.first?.extended, true)
        XCTAssertNil(sdk.recommendCalls.first?.itemId)
        XCTAssertTrue(screen.catalog.isLoading)
        XCTAssertTrue(screen.isLoading)
        XCTAssertFalse(showsEmptyState)

        sdk.heldRecommend[0](answer([]))
        XCTAssertFalse(screen.catalog.isLoading)
        XCTAssertTrue(showsEmptyState)
    }

    func testTheDevicesListShowsAtOnceWhileTheBlockLoads() {
        favorites.add(product("1"))
        sdk.holdsRecommend = true
        open(blockCode: "favorites-block")

        XCTAssertEqual(shownIds, ["1"])
        XCTAssertFalse(screen.catalog.isLoading, "no loader over the device's list")

        sdk.heldRecommend[0](answer(["2", "1"]))
        XCTAssertEqual(shownIds, ["1", "2"])
        XCTAssertEqual(screen.products[0].price, "9 ₽", "the local card takes the fresher price")
        XCTAssertEqual(favorites.items.map(\.origin), [.local, .server])
        XCTAssertEqual(events, ["wish 1"], "the merge sends nothing")
    }

    func testTheAnswerIsMergedByTheRules() {
        favorites.add(product("1"))
        favorites.add(product("3"))
        favorites.remove("3")
        favorites.add(product("2"))
        sdk.recommendResults = [answer(["3", "4", "1", "5"])]
        open(blockCode: "favorites-block")

        XCTAssertEqual(shownIds, ["2", "1", "4", "5"])
        XCTAssertEqual(events, ["wish 1", "wish 3", "remove_wish 3", "wish 2"])
    }

    func testAnErrorLeavesTheListWithoutAnErrorScreen() {
        favorites.add(product("1"))
        sdk.recommendResults = [.failure(.networkOfflineError)]
        open(blockCode: "favorites-block")

        XCTAssertEqual(shownIds, ["1"])
        XCTAssertEqual(errors.count, 1)
        XCTAssertFalse(screen.catalog.isLoading)
        XCTAssertNil(screen.catalog.errorText)
        XCTAssertFalse(showsEmptyState)
    }

    func testAnErrorOnAnEmptyListShowsTheEmptyState() {
        sdk.recommendResults = [.failure(.networkOfflineError)]
        open(blockCode: "favorites-block")
        XCTAssertTrue(showsEmptyState)
        XCTAssertEqual(errors.count, 1)
    }

    func testAnEmptyAnswerLeavesTheList() {
        favorites.add(product("1"))
        sdk.recommendResults = [answer([])]
        open(blockCode: "favorites-block")
        XCTAssertEqual(shownIds, ["1"])
        XCTAssertEqual(screen.products[0].price, "10 ₽")
        XCTAssertTrue(errors.isEmpty)
    }

    func testOneRequestPerShow() {
        sdk.recommendResults = [answer(["1"]), answer(["2"])]
        open(blockCode: "favorites-block")
        window.layoutIfNeeded()
        XCTAssertEqual(sdk.recommendCalls.count, 1)

        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(sdk.recommendCalls.count, 2)
        XCTAssertEqual(shownIds, ["1", "2"])
    }

    // MARK: - Hearts and the store

    func testEveryHeartIsFilledAndATapTakesTheProductAway() {
        favorites.add(product("1"))
        favorites.add(product("2"))
        open()
        XCTAssertEqual(hearts.count, 2)
        XCTAssertTrue(hearts.allSatisfy(\.checked))

        hearts[0].sendActions(for: .touchUpInside)
        window.layoutIfNeeded()

        XCTAssertEqual(screen.products.count, 1)
        XCTAssertEqual(favorites.items.count, 1)
        XCTAssertEqual(shownIds, favorites.items.map(\.id))
        XCTAssertEqual(hearts.count, 1)
        XCTAssertTrue(hearts.allSatisfy(\.checked))
        XCTAssertEqual(events.filter { $0.hasPrefix("remove_wish") }.count, 1)
        XCTAssertFalse(events.contains { $0.hasPrefix("full_wish") })
    }

    func testTheScreenFollowsTheStore() {
        open()
        XCTAssertTrue(showsEmptyState)

        favorites.add(product("5"))
        XCTAssertEqual(shownIds, ["5"])
        XCTAssertFalse(showsEmptyState)

        favorites.remove("5")
        XCTAssertTrue(shownIds.isEmpty)
        XCTAssertTrue(showsEmptyState)
    }

    func testAWipeOfTheShopsFavoritesShowsTheEmptyState() {
        favorites.add(product("1"))
        favorites.add(product("2"))
        open()
        XCTAssertEqual(shownIds, ["2", "1"])

        // What `deleteUserCredentials()` of the shop does to its favorites.
        PersonalizationFavorites.forget(shopId: sdk.shopId, defaults: UserDefaults(suiteName: suite) ?? .standard, keyScope: nil)
        window.layoutIfNeeded()

        XCTAssertTrue(shownIds.isEmpty)
        XCTAssertTrue(showsEmptyState)
        XCTAssertEqual(screen.title.text, "Favorites")
        XCTAssertFalse(screen.title.isHidden)
    }

    func testABlockAnswerRequestedBeforeTheWipeIsNotMergedAfterIt() {
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        sdk.holdsRecommend = true
        open(blockCode: "favorites-block")
        XCTAssertEqual(sdk.heldRecommend.count, 1, "the block request is in flight with the old customer's did")

        // What deleteUserCredentials() does to the shop's favorites.
        PersonalizationFavorites.forget(shopId: sdk.shopId, defaults: defaults, keyScope: nil)
        XCTAssertTrue(favorites.items.isEmpty)

        // The old customer's answer comes now.
        sdk.heldRecommend[0](answer(["old-1"]))

        XCTAssertTrue(favorites.items.isEmpty, "the deleted customer's favorites came back: \(favorites.ids)")
        XCTAssertTrue(PersonalizationFavorites(shopId: sdk.shopId, defaults: defaults).items.isEmpty, "nor are they on the device")
        XCTAssertFalse(screen.isLoading)
        XCTAssertTrue(showsEmptyState)
        XCTAssertTrue(errors.isEmpty)

        // The next show asks for the new customer, and that answer is merged.
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(sdk.heldRecommend.count, 2)
        sdk.heldRecommend[1](answer(["new-1"]))
        XCTAssertEqual(favorites.ids, ["new-1"])
        XCTAssertEqual(shownIds, ["new-1"])
    }

    func testABlockAnswerAfterAWipeOfAListWithProductsIsNotMergedEither() {
        favorites.add(product("1"))
        sdk.holdsRecommend = true
        open(blockCode: "favorites-block")
        PersonalizationFavorites.forget(shopId: sdk.shopId, defaults: UserDefaults(suiteName: suite) ?? .standard, keyScope: nil)

        sdk.heldRecommend[0](answer(["1", "old-2"]))

        XCTAssertTrue(favorites.items.isEmpty)
        XCTAssertTrue(shownIds.isEmpty)
    }

    func testTheScreenUsesTheStoreOfItsShop() {
        open()
        XCTAssertTrue(screen.favorites === favorites)
    }

    // MARK: - Layout

    func testTheTitleScrollsWithTheGridLikeTheCategoryAndTheSearch() {
        favorites.add(product("1"))
        open()
        XCTAssertTrue(screen.catalog.header === screen.title, "the title is the feed's first row")
        XCTAssertTrue(screen.title.isDescendant(of: screen.catalog))
    }

    func testTheTitleStandsOverTheEmptyStateAndGoesBackIntoTheFeed() {
        open()
        XCTAssertTrue(showsEmptyState)
        XCTAssertNil(screen.catalog.header)
        XCTAssertFalse(screen.title.isDescendant(of: screen.catalog))
        let title = KitTest.frame(screen.title, in: screen)
        let state = KitTest.frame(screen.emptyState, in: screen)
        XCTAssertGreaterThan(title.height, 0)
        XCTAssertEqual(state.minY, title.maxY, accuracy: 0.5, "the empty state starts under the title")

        favorites.add(product("1"))
        window.layoutIfNeeded()
        XCTAssertTrue(screen.catalog.header === screen.title)
        XCTAssertTrue(screen.title.isDescendant(of: screen.catalog))

        favorites.remove("1")
        window.layoutIfNeeded()
        XCTAssertFalse(screen.title.isDescendant(of: screen.catalog))
        XCTAssertEqual(KitTest.frame(screen.emptyState, in: screen).minY, KitTest.frame(screen.title, in: screen).maxY, accuracy: 0.5)
    }

    func testTheLastCardOfAnOddRowKeepsHalfTheWidth() {
        for id in ["1", "2", "3"] { favorites.add(product(id)) }
        open()
        let cards = KitTest.visible(PersonalizationProductCard.self, in: screen.catalog)
            .map { KitTest.frame($0, in: screen) }
            .sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        XCTAssertEqual(cards.count, 3)
        guard cards.count == 3 else { return }
        XCTAssertEqual(cards[2].width, cards[0].width, accuracy: 0.5, "the third card is as wide as the others")
        XCTAssertEqual(cards[2].minX, cards[0].minX, accuracy: 0.5, "and stands in the first column")
        XCTAssertLessThan(cards[2].width, screen.bounds.width / 2)
    }

    // MARK: - Taps and texts

    func testATappedProductGoesToTheHostWithoutASource() {
        favorites.add(product("1"))
        var tapped: [String] = []
        var actions: [String] = []
        screen.onProductTap = { tapped.append($0.id) }
        screen.onProductAction = { actions.append($0.id) }
        screen.productActionText = "Add to cart"
        open()

        XCTAssertEqual(screen.products.map(\.actionText), ["Add to cart"])
        screen.catalog.onProductTap?(screen.products[0])
        screen.catalog.onProductAction?(screen.products[0])
        XCTAssertEqual(tapped, ["1"])
        XCTAssertEqual(actions, ["1"])
        XCTAssertTrue(sdk.storedSources.isEmpty)
    }

    func testContinueShoppingOnlyWithAHandler() {
        open()
        XCTAssertTrue(KitTest.visible(PersonalizationButton.self, in: screen.emptyState).isEmpty)

        var continued = 0
        screen.onContinueShopping = { continued += 1 }
        let buttons = KitTest.visible(PersonalizationButton.self, in: screen.emptyState)
        XCTAssertEqual(buttons.count, 1)
        XCTAssertEqual(buttons.first?.text, "Continue shopping")
        buttons.first?.sendActions(for: .touchUpInside)
        XCTAssertEqual(continued, 1)
    }

    func testTheBackArrowOnlyWithAHandler() {
        open()
        let back = { KitTest.visible(PersonalizationButton.self, in: self.screen.title) }
        XCTAssertTrue(back().isEmpty)
        screen.onBack = {}
        XCTAssertEqual(back().count, 1)
    }

    func testTheTextsAreTheHosts() {
        screen.titleText = "Избранное"
        screen.emptyText = "Вы еще не добавляли товары в избранное."
        screen.continueShoppingText = "К покупкам"
        screen.onContinueShopping = {}
        open()
        XCTAssertEqual(screen.title.text, "Избранное")
        XCTAssertEqual(KitTest.texts(in: screen.emptyState), ["Вы еще не добавляли товары в избранное.", "К покупкам"])
    }

    // MARK: - Popups v3

    func testTheScreenNameGoesOnEveryShow() {
        open()
        XCTAssertEqual(reported, ["favorites"])
        screen.removeFromSuperview()
        XCTAssertEqual(reported, ["favorites"])
        window.addSubview(screen)
        XCTAssertEqual(reported, ["favorites", "favorites"])
    }

    func testAScreenNameOfTheHost() {
        screen.screenName = "wishlist"
        open()
        XCTAssertEqual(reported, ["wishlist"])
    }

    func testNoScreenNameNoReport() {
        screen.screenName = nil
        open()
        XCTAssertTrue(reported.isEmpty)
    }

    func testNothingIsReportedBeforeTheScreenIsShown() {
        screen.attach(sdk)
        XCTAssertTrue(reported.isEmpty)
        XCTAssertTrue(sdk.recommendCalls.isEmpty)
    }

    /// The texts of the cards' action buttons on screen.
    private var cardButtons: [String] {
        KitTest.visible(PersonalizationProductCard.self, in: screen.catalog).flatMap { card in
            KitTest.visible(PersonalizationButton.self, in: card).map { $0.text ?? "" }
        }
    }

    func testWithoutAHandlerTheCardsHaveNoButton() {
        favorites.add(product("1"))
        open()
        XCTAssertEqual(screen.productActionText, "Add to cart", "the text is there")
        XCTAssertEqual(screen.products.map(\.actionText), [nil], "but a button without a handler leads nowhere")
        XCTAssertTrue(cardButtons.isEmpty)
    }

    func testAHandlerBringsTheButtonWithTheDefaultTextAndTakingItAwayRemovesIt() {
        favorites.add(product("1"))
        open()
        var actions: [String] = []
        screen.onProductAction = { actions.append($0.id) }
        window.layoutIfNeeded()

        XCTAssertEqual(screen.products.map(\.actionText), ["Add to cart"])
        XCTAssertEqual(cardButtons, ["Add to cart"])
        XCTAssertNil(favorites.items.first?.product.actionText, "the store keeps no button text")
        screen.catalog.onProductAction?(screen.products[0])
        XCTAssertEqual(actions, ["1"])

        screen.onProductAction = nil
        window.layoutIfNeeded()
        XCTAssertEqual(screen.products.map(\.actionText), [nil])
        XCTAssertTrue(cardButtons.isEmpty)
    }

    func testWithoutATextTheCardsHaveNoButtonEvenWithAHandler() {
        favorites.add(product("1"))
        screen.onProductAction = { _ in }
        screen.productActionText = nil
        open()
        XCTAssertEqual(screen.products.map(\.actionText), [nil])
        XCTAssertTrue(cardButtons.isEmpty)
    }

    // MARK: - A show in the middle of a view controller transition

    func testAShowInTheMiddleOfATransitionWaitsForItsEnd() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open(blockCode: "favorites-block")
        XCTAssertTrue(reported.isEmpty, "not yet: the transition goes on")
        XCTAssertTrue(sdk.recommendCalls.isEmpty)

        transition.finish()
        XCTAssertEqual(reported, ["favorites"])
        XCTAssertEqual(sdk.recommendCalls.count, 1)
    }

    func testACancelledBackSwipeIsNoShow() {
        open(blockCode: "favorites-block")
        XCTAssertEqual(reported, ["favorites"])
        XCTAssertEqual(sdk.recommendCalls.count, 1)
        screen.removeFromSuperview()

        // A back swipe from the screen above starts: this one goes into the window under it.
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        window.addSubview(screen)
        transition.cancel()

        XCTAssertEqual(reported, ["favorites"], "no screenOpened for a screen the user never saw")
        XCTAssertEqual(sdk.recommendCalls.count, 1, "and no block request")
    }

    func testAScreenThatLeftTheWindowBeforeTheEndIsNoShow() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open(blockCode: "favorites-block")
        screen.removeFromSuperview()
        transition.finish()
        XCTAssertTrue(reported.isEmpty)
        XCTAssertTrue(sdk.recommendCalls.isEmpty)
    }

    func testAnInstanceAttachedWhileTheTransitionGoesShowsOnceAtItsEnd() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        screen.blockCode = "favorites-block"
        window.addSubview(screen)
        screen.attach(sdk)
        XCTAssertTrue(reported.isEmpty)
        XCTAssertTrue(sdk.recommendCalls.isEmpty)

        transition.finish()
        XCTAssertEqual(reported, ["favorites"])
        XCTAssertEqual(sdk.recommendCalls.count, 1)
    }

    func testATransitionThatTakesNoBlockIsAShowAtOnce() {
        let transition = FakeTransition()
        transition.takesBlocks = false
        screen.shows.transition = { _ in transition }
        open(blockCode: "favorites-block")
        XCTAssertEqual(reported, ["favorites"])
        XCTAssertEqual(sdk.recommendCalls.count, 1)
    }

    func testTheDefaultScreenNameIsFavorites() {
        let screen = PersonalizationFavoritesScreen()
        XCTAssertEqual(screen.screenName, "favorites")
        XCTAssertEqual(PersonalizationFavoritesScreen.defaultScreenName, "favorites")
    }
}
