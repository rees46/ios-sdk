import UIKit
import REES46

/// The kit's header on top of every shop screen: the shop's title and the cart with the number of
/// units in it. The menu and the account are hidden: their screens come later.
///
/// The counter follows the cart on every screen. The cart button opens the cart on the shop's stack;
/// the cart screen itself passes `opensCart: false`, and there the button does nothing.
final class ShopHeaderView: UIView {

    let header = PersonalizationHeader(text: "Shop", showMenu: false, showAccount: false)

    private weak var host: UIViewController?
    private var observer: NSObjectProtocol?

    init(host: UIViewController, opensCart: Bool) {
        self.host = host
        super.init(frame: .zero)
        header.translatesAutoresizingMaskIntoConstraints = false
        addSubview(header)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor),
            header.bottomAnchor.constraint(equalTo: bottomAnchor),
            header.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor)
        ])
        if opensCart {
            header.onCart = { [weak self] in self?.host?.openShopCart() }
        }
        header.cartCount = Shop.cart.totalUnits
        observer = NotificationCenter.default.addObserver(
            forName: ShopCartStore.didChange, object: Shop.cart, queue: .main
        ) { [weak self] _ in
            self?.header.cartCount = Shop.cart.totalUnits
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        observer.map(NotificationCenter.default.removeObserver)
    }
}

extension UIViewController {

    /// The shop's header under the status bar, on `surface` that also fills the strip over the
    /// status bar — the screen's top surface. The screen puts its content under the header's bottom.
    @discardableResult
    func shopAddHeader(surface: UIColor, opensCart: Bool = true) -> ShopHeaderView {
        let header = ShopHeaderView(host: self, opensCart: opensCart)
        let backing = UIView()
        backing.backgroundColor = surface
        for part in [backing, header] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backing.topAnchor.constraint(equalTo: view.topAnchor),
            backing.bottomAnchor.constraint(equalTo: header.bottomAnchor),
            backing.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backing.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        return header
    }

    /// The cart on the shop's stack.
    func openShopCart() {
        navigationController?.pushViewController(ShopCartViewController(), animated: true)
    }
}
