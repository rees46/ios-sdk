import UIKit
import REES46

/// Search results: the kit's `PersonalizationSearchResultsScreen` for the phrase submitted on Home,
/// under the shop's header.
///
/// The widget searches, pages, filters and tracks `search` on its own; the host only routes. Its
/// title carries a back arrow that returns to Home (the shop's stack has no bar). A tapped product
/// opens its page, the card button adds it to the cart, the sort button opens the shop's sort
/// sheet. Facet titles and values of the demo feed are named in `ShopFacets`.
final class ShopSearchViewController: UIViewController {

    private let screen = PersonalizationSearchResultsScreen()

    init(query: String) {
        super.init(nibName: nil, bundle: nil)
        screen.shopId = AppEnvironments.shopId
        screen.query = query
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.productActionText = Shop.actionText
        ShopSort.attach(to: screen, host: self)
        ShopFacets.attach(to: screen)
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onProductTap = { [weak self] product in self?.openShopProduct(product.id) }
        screen.onProductAction = { product in
            // A product without an id cannot be a line: the server would reject the whole order.
            guard !product.id.isEmpty else { return }
            Shop.addToCart(product.cartProduct)
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric)
        screen.shopPinScreen(to: view, under: header)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DemoScreen.opened(DemoScreen.search)
    }
}
