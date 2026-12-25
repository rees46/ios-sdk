import XCTest
import REES46

/// The kit's favorites as an app sees them. This file imports the SDK without `@testable`: it
/// compiles only while the store — `merge` included, so a host can mix in favorites of its own server
/// — and the screen's inputs stay public. A fake SDK records the events; nothing reaches a server.
final class PersonalizationFavoritesPublicApiTests: XCTestCase {

    private var shop = ""

    override func setUp() {
        super.setUp()
        shop = "favorites-public-\(UUID().uuidString.prefix(8))"
    }

    override func tearDown() {
        FavoritesTestSupport.forget(shop: shop)
        super.tearDown()
    }

    private func product(_ id: String, price: String = "10 ₽") -> PersonalizationProduct {
        PersonalizationProduct(id: id, name: "Product \(id)", price: price)
    }

    func testAHostMergesItsOwnServerFavoritesByTheRules() {
        let sdk = FakeSDK(shopId: shop)
        let favorites: PersonalizationFavorites = PersonalizationFavorites.of(sdk)
        favorites.add(product("1"))
        favorites.add(product("2"))
        favorites.remove("2")

        favorites.merge([product("2"), product("1", price: "8 ₽"), product("3")])

        XCTAssertEqual(favorites.items.map(\.id), ["1", "3"], "a removed product stays out, a new one goes last")
        XCTAssertEqual(favorites.items.map(\.origin), [.local, .server])
        XCTAssertEqual(favorites.items.first?.product.price, "8 ₽", "a known product takes the fresher card")
        XCTAssertEqual(FavoritesTestSupport.events(of: sdk), ["wish 1", "wish 2", "remove_wish 2"], "a merge sends nothing")
    }

    func testTheScreensDefaultsAreTheSameOnEveryPlatform() {
        let screen = PersonalizationFavoritesScreen(shopId: shop, blockCode: nil)
        XCTAssertEqual(screen.titleText, "Favorites")
        XCTAssertEqual(screen.emptyText, "You have not added any products to favorites yet.")
        XCTAssertEqual(screen.continueShoppingText, "Continue shopping")
        XCTAssertEqual(screen.productActionText, "Add to cart")
        XCTAssertEqual(screen.screenName, PersonalizationFavoritesScreen.defaultScreenName)
        XCTAssertEqual(PersonalizationFavoritesScreen.defaultScreenName, "favorites")
    }
}
