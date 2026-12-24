import UIKit
import REES46

/// Orders (the layout's PersonalAccount / Orders): the kit's `PersonalizationOrdersScreen` as the
/// whole screen under the shop's header, opened from the account's "Orders".
///
/// The widget loads on every show from the host's loader — here the demo's "shop backend",
/// `ShopOrders`: the orders the demo's cart placed on this device (the shop's own history needs a
/// secret key the demo does not have). It reports itself to popups v3 as `orders` on its own. The host
/// only routes: an order opens its details, a product its page, "Place an order" goes back to Home.
/// No "Rate products" on the cards: the reviews are the account's "Reviews".
final class ShopOrdersViewController: UIViewController {

    private let screen = PersonalizationOrdersScreen(shopId: AppEnvironments.shopId)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.loader = { @MainActor in ShopOrders.load() }
        screen.onOrderClick = { [weak self] order in
            self?.navigationController?.pushViewController(ShopOrderViewController(order: order), animated: true)
        }
        screen.onProductClick = { [weak self] _, item in self?.openShopProduct(item.id) }
        screen.onStartShopping = { [weak self] in self?.navigationController?.popToRootViewController(animated: true) }
        screen.onError = { error in print("[demo shop] the orders did not load: \(error)") }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }
}

/// An order's details (the layout's PersonalAccount / Orders / Order details): the kit's
/// `PersonalizationOrderScreen` with the order the list handed over. "Repeat" puts the order's lines
/// into the cart and opens it; the demo has no API to return or cancel an order, so no "Return" and
/// no "Cancel". It reports itself to popups v3 as `order` on its own.
final class ShopOrderViewController: UIViewController {

    private let order: PersonalizationOrder
    private let screen = PersonalizationOrderScreen(shopId: AppEnvironments.shopId)

    init(order: PersonalizationOrder) {
        self.order = order
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.order = order
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onProductClick = { [weak self] _, item in self?.openShopProduct(item.id) }
        screen.onRepeat = { [weak self] order in
            ShopOrders.repeatOrder(order, into: Shop.cart)
            self?.openShopCart()
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }
}

extension UIViewController {

    /// The orders on the shop's stack.
    func openShopOrders() {
        navigationController?.pushViewController(ShopOrdersViewController(), animated: true)
    }
}
