import UIKit
import REES46

/// Category: the kit's `PersonalizationCategoryScreen` as the whole screen under the shop's header.
///
/// The widget loads the category page by page, filters, sorts, tracks `categoryView` once and shows
/// the empty state and the error with "Retry" on its own; the host only routes. Its title is the
/// category name with a back arrow that returns along the shop's stack (the stack has no bar). A
/// tapped product opens its page, the card button adds it to the cart, its heart is the kit's
/// favorites (`ShopFavorites`), the sort button opens the shop's sort sheet. Facet titles and values
/// of the demo feed are named in `ShopFacets`. The search lives on Home.
final class ShopCategoryViewController: UIViewController {

    private let screen: PersonalizationCategoryScreen
    private var favorites: ShopFavoritesFollower?

    init(categoryId: String, name: String) {
        let screen = PersonalizationCategoryScreen(categoryId: categoryId, shopId: AppEnvironments.shopId)
        screen.titleText = name
        self.screen = screen
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.productActionText = Shop.actionText
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onProductTap = { [weak self] product in self?.openShopProduct(product.id ?? "") }
        screen.onProductAction = { product in
            guard let id = product.id, !id.isEmpty else { return }
            Shop.addToCart(product.cartProduct)
        }
        screen.onFavoriteChange = { product, favorite in ShopFavorites.set(product.shopCard, favorite: favorite) }
        favorites = ShopFavoritesFollower { [weak self] ids in self?.screen.favoriteIds = ids }
        ShopSort.attach(to: screen, host: self)
        ShopFacets.attach(to: screen)
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric)
        screen.shopPinScreen(to: view, under: header)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DemoScreen.opened(DemoScreen.category)
    }
}
