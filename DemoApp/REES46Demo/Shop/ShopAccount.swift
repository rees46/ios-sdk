import UIKit
import REES46

/// Account (the layout's PersonalAccount / Main): the kit's `PersonalizationAccountScreen` under the
/// shop's header, opened by the header's account button. The menu has the account screens the kit
/// has — "Orders" opens the kit's orders screen, "Favorites" the kit's favorites screen,
/// "Subscriptions" the kit's subscriptions screen. No messages or reviews yet, and no sign-in — so no
/// profile, no loyalty card and no "Log out": the screen shows only the items it has handlers for. It
/// reports itself to popups v3 as `account` on its own.
///
/// The kit's screen has no title of its own, as in the layout; the demo puts the kit's page title with
/// "back" over it, as on the other account screens.
final class ShopAccountViewController: UIViewController {

    private let screen = PersonalizationAccountScreen(shopId: AppEnvironments.shopId)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)

        let title = PersonalizationPageTitle(text: "Account")
        title.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        title.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(title)
        let padding = PersonalizationSpacing.xl
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: header.bottomAnchor),
            title.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: padding),
            title.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -padding)
        ])

        screen.onOrders = { [weak self] in self?.openShopOrders() }
        screen.onFavorites = { [weak self] in self?.openShopFavorites() }
        screen.onSubscriptions = { [weak self] in self?.openShopSubscriptions() }
        screen.shopPinScreen(to: view, under: title)
    }
}

/// Subscriptions: the kit's `PersonalizationSubscriptionsScreen` as the whole screen under the shop's
/// header. The widget reads and saves the device's subscriptions and reports itself to popups v3 as
/// `subscriptions` on its own; the host gives it the links and the contact of the layout and routes
/// back. The links open in the browser (the widget's default), the contact as a mail.
///
/// Email and SMS take effect only for a customer whose email or phone is in the profile; the demo sets
/// none, so on a fresh device those are off.
final class ShopSubscriptionsViewController: UIViewController {

    static let contact = "support@demostore.ru"

    private let screen = PersonalizationSubscriptionsScreen(shopId: AppEnvironments.shopId)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.links = ShopSubscriptionsViewController.links
        screen.contacts = Self.contact
        screen.onContactClick = { contact in
            guard let mail = URL(string: "mailto:\(contact)") else { return }
            UIApplication.shared.open(mail)
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }

    /// The layout's three links; the demo has no pages of its own for them.
    static var links: [PersonalizationSubscriptionLink] {
        guard let site = URL(string: "https://rees46.ru") else { return [] }
        return ["Mailing rules", "Privacy policy", "Advertising consent"].map {
            PersonalizationSubscriptionLink(title: $0, url: site)
        }
    }
}

extension UIViewController {

    /// The account on the shop's stack.
    func openShopAccount() {
        navigationController?.pushViewController(ShopAccountViewController(), animated: true)
    }

    /// The subscriptions on the shop's stack.
    func openShopSubscriptions() {
        navigationController?.pushViewController(ShopSubscriptionsViewController(), animated: true)
    }
}
