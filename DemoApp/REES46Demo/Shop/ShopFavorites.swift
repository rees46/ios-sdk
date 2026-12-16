import UIKit
import REES46

/// The shop's favorites are the kit's store, `PersonalizationFavorites.of(sdk)`: it keeps the products
/// on the device and sends `addToFavorites` / `removeFromFavorites` itself, so the demo sends no
/// favorites event of its own. Every heart of the shop — the cart's rows, the recommender blocks, a
/// category and search results — is wired to it, and the favorites screen shows it.
enum ShopFavorites {

    /// The demo shop's recommender block with the "Favorites" algorithm, which the favorites screen
    /// merges into the device's list. Empty — the screen shows the device's list only.
    static let blockCode = ""

    /// Where the demo's own store kept its ids before the kit's store: dropped, without a migration.
    static let legacyKey = "demo_shop_favorites"

    static func forgetLegacyStore(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: legacyKey)
    }

    /// A heart turned on or off: the store keeps the product's card or lets it go.
    static func set(_ product: PersonalizationProduct, favorite: Bool) {
        guard !product.id.isEmpty else { return }
        Shop.withSDK { sdk in PersonalizationFavorites.of(sdk).set(product, favorite: favorite) }
    }
}

/// A screen's hearts follow the store: `apply` gets its ids as soon as the shop's instance is there
/// and again on every change, on the main thread, for as long as the follower lives.
final class ShopFavoritesFollower {

    private var sdkHandle: Cancellable?
    private var observation: Cancellable?

    init(_ apply: @escaping (Set<String>) -> Void) {
        sdkHandle = Shop.withSDK { [weak self] sdk in
            let store = PersonalizationFavorites.of(sdk)
            self?.observation = store.observe { _ in apply(store.ids) }
            apply(store.ids)
        }
    }

    deinit {
        sdkHandle?.cancel()
        observation?.cancel()
    }
}

/// Favorites: the kit's `PersonalizationFavoritesScreen` as the whole screen under the shop's header,
/// opened by the header's account button.
///
/// The widget draws the device's favorites at once, takes a product away on its heart, follows the
/// hearts of the other screens and reports itself to popups v3 as `favorites` on its own; with
/// `ShopFavorites.blockCode` it would also merge the server's favorites block. The host only routes:
/// a tapped product opens its page, the card button adds it to the cart, "Continue shopping" goes
/// back to Home.
final class ShopFavoritesViewController: UIViewController {

    private let screen = PersonalizationFavoritesScreen(shopId: AppEnvironments.shopId, blockCode: ShopFavorites.blockCode)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.productActionText = Shop.actionText
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onProductTap = { [weak self] product in self?.openShopProduct(product.id) }
        screen.onProductAction = { [weak self] product in
            // The card's texts only: the cart asks for the product's numbers first, as for a block.
            Shop.addToCart(recommended: product, source: nil, from: self)
        }
        screen.onContinueShopping = { [weak self] in self?.navigationController?.popToRootViewController(animated: true) }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensFavorites: false)
        screen.shopPinScreen(to: view, under: header)
    }
}
