import UIKit
import REES46

/// Account: a temporary demo screen until the kit has the account's main screen — the kit's page title
/// and a list of the kit's menu items, one per section of the account that the kit already has.
/// Opened by the header's account button.
final class ShopAccountViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)

        let title = PersonalizationPageTitle(text: "Account")
        title.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        let favorites = PersonalizationMenuItem(text: "Favorites", icon: PersonalizationIcons.heart) { [weak self] in
            self?.openShopFavorites()
        }
        let subscriptions = PersonalizationMenuItem(text: "Subscriptions", icon: PersonalizationIcons.envelope) { [weak self] in
            self?.openShopSubscriptions()
        }

        let menu = UIStackView(arrangedSubviews: [favorites, subscriptions])
        menu.axis = .vertical
        menu.spacing = PersonalizationSpacing.xl3  // 24
        let page = UIStackView(arrangedSubviews: [title, menu])
        page.axis = .vertical
        page.spacing = PersonalizationSpacing.xl  // 16
        page.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(page)
        let padding = PersonalizationSpacing.xl
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: header.bottomAnchor),
            page.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: padding),
            page.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -padding)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DemoScreen.opened(DemoScreen.account)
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
