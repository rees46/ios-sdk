import SwiftUI
import UIKit
import REES46

/// "UI Kit" tab — the design system, one exhibit per component.
///
/// "Components" walks through the primitives in every size, view and state the design file
/// defines; "Blocks" shows the compositions built from them (product cards, the products block,
/// the cards of the cart, the orders, the messages, the profile and the reviews, the product gallery,
/// instant search, the catalogue, the filters screen, in-app popups, the toast, the loyalty card, the
/// account's main screen, its orders and messages) and the data-bound recommender block of the demo shop
/// (`RecommenderExhibits`).
/// "Search" runs the two data-bound search widgets against the demo shop: the instant search
/// field, and the results screen it opens on submit.
/// "Stories" keeps the stories block through the SDK's SwiftUI wrapper, the counterpart of the
/// "Legacy UI" tab. "Stories V2" is the kit's stories: every component of the Stories page, the
/// viewer on sample stories, and the data-bound block of the demo shop (`StoriesV2Exhibits`).
///
/// Product data of the static exhibits is fixed: those components do
/// not fetch or format anything themselves, and images are loaded by the host — `DemoImageLoader`
/// here, through the components' `imageLoader` slot. The data-bound widgets fetch on their own and
/// load images with the built-in loader.
final class UIKitShowcaseViewController: UIViewController {

    private let segments = UISegmentedControl(items: ["Components", "Blocks", "Search", "Stories", "Stories V2"])
    private let container = UIView()
    private let appearanceButton = UIButton(type: .system)
    private var current: UIViewController?

    /// Colour scheme forced on the app by the switch; `.unspecified` hands control back to the device.
    private var appearance: UIUserInterfaceStyle = .unspecified

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DemoScreen.opened(DemoScreen.uiKit)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        segments.selectedSegmentIndex = 0
        // Five titles do not fit equal widths on a phone; each segment takes what its title needs.
        segments.apportionsSegmentWidthsByContent = true
        segments.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segments.translatesAutoresizingMaskIntoConstraints = false
        appearanceButton.addTarget(self, action: #selector(appearanceTapped), for: .touchUpInside)
        appearanceButton.translatesAutoresizingMaskIntoConstraints = false
        renderAppearanceTitle()
        container.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(appearanceButton)
        view.addSubview(segments)
        view.addSubview(container)
        NSLayoutConstraint.activate([
            appearanceButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            appearanceButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            segments.topAnchor.constraint(equalTo: appearanceButton.bottomAnchor, constant: 4),
            segments.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            segments.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            container.topAnchor.constraint(equalTo: segments.bottomAnchor, constant: 8),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        show(segment: 0)
    }

    /// Appearance switch: cycles the app between following the device, light and dark, so the kit's
    /// dark set can be checked without leaving for Settings. The override goes on the window rather
    /// than on this controller, so presented screens — the filters overlay, alerts — follow too; the
    /// kit's colours are dynamic `UIColor`s and repaint on the trait change by themselves.
    @objc private func appearanceTapped() {
        switch appearance {
        case .unspecified: appearance = .light
        case .light: appearance = .dark
        default: appearance = .unspecified
        }
        view.window?.overrideUserInterfaceStyle = appearance
        renderAppearanceTitle()
    }

    /// Title of the switch: the mode it is in now, not the one it would go to.
    private func renderAppearanceTitle() {
        let title: String
        switch appearance {
        case .light: title = "Light"
        case .dark: title = "Dark"
        default: title = "Auto"
        }
        appearanceButton.setTitle(title, for: .normal)
    }

    @objc private func segmentChanged() {
        show(segment: segments.selectedSegmentIndex)
    }

    private func show(segment: Int) {
        let next: UIViewController
        switch segment {
        case 0: next = ShowcaseViewController(exhibits: Exhibits.components())
        case 1: next = ShowcaseViewController(exhibits: Exhibits.blocks())
        case 2: next = SearchFlowViewController(shopId: AppEnvironments.shopId)
        case 3: next = UIHostingController(rootView: SwiftUIStoriesScreen())
        default: next = ShowcaseViewController(exhibits: StoriesV2Exhibits.all())
        }

        current?.willMove(toParent: nil)
        current?.view.removeFromSuperview()
        current?.removeFromParent()

        addChild(next)
        next.view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(next.view)
        NSLayoutConstraint.activate([
            next.view.topAnchor.constraint(equalTo: container.topAnchor),
            next.view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            next.view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            next.view.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        next.didMove(toParent: self)
        current = next
    }
}

// MARK: - Search flow

/// The search flow as a host would wire it: the instant search field resolves the SDK by shopId and
/// searches on its own; submitting a phrase swaps it for the results screen, whose back button
/// returns. Taps on products and categories only show an alert here — navigation is the host's.
private final class SearchFlowViewController: UIViewController {

    private let shopId: String
    private var currentView: UIView?

    init(shopId: String) {
        self.shopId = shopId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        showField()
    }

    private func showField() {
        let field = PersonalizationInstantSearchField()
        field.shopId = shopId
        field.placeholder = "Search"
        field.cancelText = "Cancel"
        field.recentLabel = "Recent searches"
        field.clearText = "Clear"
        field.moreText = "more"
        field.categoriesLabel = "Categories"
        field.productsLabel = "Products"
        field.showImages = true
        field.onSubmit = { [weak self] query in self?.showResults(query) }
        field.onCancel = { field.query = nil }
        field.onProductTap = { [weak self] product in self?.alert("Product: \(product.name)") }
        field.onCategoryTap = { [weak self] category in self?.alert("Category: \(category.name)") }
        field.onError = { [weak self] error in self?.alert("Search error: \(error)") }

        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .onDrag
        field.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(field)
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            field.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            field.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            field.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            field.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
        swap(to: scroll)
    }

    private func showResults(_ query: String) {
        let screen = PersonalizationSearchResultsScreen()
        screen.shopId = shopId
        screen.productActionText = "Add to cart"
        screen.onBack = { [weak self] in self?.showField() }
        screen.onProductTap = { [weak self] product in self?.alert("Product: \(product.name)") }
        screen.onProductAction = { [weak self] product in self?.alert("Add to cart: \(product.name)") }
        // No sort picker in the design file: cycle relevance → price ↑ → price ↓ on tap.
        screen.onSortTap = { [weak screen] in
            guard let screen else { return }
            switch (screen.sortBy, screen.sortDir) {
            case (nil, _): screen.sortBy = "price"; screen.sortDir = "asc"
            case ("price", "asc"): screen.sortDir = "desc"
            default: screen.sortBy = nil; screen.sortDir = nil
            }
        }
        screen.onError = { [weak self] error in self?.alert("Search error: \(error)") }
        screen.query = query
        swap(to: screen)
    }

    private func swap(to next: UIView) {
        currentView?.removeFromSuperview()
        next.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(next)
        NSLayoutConstraint.activate([
            next.topAnchor.constraint(equalTo: view.topAnchor),
            next.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            next.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            next.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        currentView = next
    }

    private func alert(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - Showcase scroll

/// A vertical list of captioned exhibits. Each exhibit is built once, on demand, so the views keep
/// their own state (selected segment, expanded accordion) while the screen is scrolled.
final class ShowcaseViewController: UIViewController {

    typealias Exhibit = (title: String, build: @MainActor () -> UIView)

    private let exhibits: [Exhibit]

    init(exhibits: [Exhibit]) {
        self.exhibits = exhibits
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -32),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])

        for exhibit in exhibits {
            let caption = UILabel()
            caption.text = exhibit.title
            caption.font = .preferredFont(forTextStyle: .footnote)
            caption.textColor = .secondaryLabel
            caption.numberOfLines = 0

            let section = UIStackView(arrangedSubviews: [caption, exhibit.build()])
            section.axis = .vertical
            section.spacing = 8
            stack.addArrangedSubview(section)
        }
    }
}

// MARK: - Exhibits

enum Exhibits {

    /// Grouped by what they are for: buttons and fields, titles, controls and indicators of a value,
    /// the parts of a screen, the icons.
    static func components() -> [ShowcaseViewController.Exhibit] {
        let buttons: [ShowcaseViewController.Exhibit] = [
            ("Button — LG / MD / SM, primary · secondary · ghost", {
                column([PersonalizationButton.Size.lg, .md, .sm].map { size in
                    scrollableRow([
                        PersonalizationButton(text: "Primary", size: size, view: .primary),
                        PersonalizationButton(text: "Secondary", size: size, view: .secondary),
                        PersonalizationButton(text: "Ghost", size: size, view: .ghost)
                    ])
                })
            }),
            ("Button — icons and disabled", {
                let disabled = PersonalizationButton(text: "Disabled", size: .md)
                disabled.isEnabled = false
                return scrollableRow([
                    PersonalizationButton(text: "Filters", size: .md, iconStart: PersonalizationIcons.equalizerHorizontal),
                    PersonalizationButton(text: "Sort", size: .md, view: .secondary, iconEnd: PersonalizationIcons.arrowsUpDown),
                    PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.copy),
                    disabled
                ])
            }),
            ("Button — icon only: LG / MD / SM, primary · secondary · ghost, rounded", {
                column([PersonalizationButton.Size.lg, .md, .sm].map { size in
                    let rounded = PersonalizationButton(size: size, view: .secondary, iconStart: PersonalizationIcons.crossLarge)
                    rounded.rounded = true
                    return row([PersonalizationButton.View.primary, .secondary, .ghost].map {
                        PersonalizationButton(size: size, view: $0, iconStart: PersonalizationIcons.heart)
                    } + [rounded])
                })
            }),
            ("Button Group — icons: primary and secondary, MD and SM", {
                row([
                    buttonGroup(size: .md), buttonGroup(size: .sm),
                    buttonGroup(size: .md, view: .secondary), buttonGroup(size: .sm, view: .secondary)
                ])
            }),
            ("Button Group — text: primary and secondary, MD and SM", {
                column([PersonalizationButtonGroup.View.primary, .secondary].flatMap { view in
                    [PersonalizationButtonGroup.Size.md, .sm].map { size in
                        PersonalizationButtonGroup(items: [.init(text: "Delivery"), .init(text: "Pickup")], size: size, view: view)
                    }
                }, alignment: .leading)
            })
        ]
        let titles: [ShowcaseViewController.Exhibit] = [
            ("Title — plain, with trailing action, with leading back", {
                let withAction = PersonalizationTitle(text: "Recently viewed")
                withAction.trailing = PersonalizationButton(text: "Show all", size: .sm, view: .ghost, iconEnd: PersonalizationIcons.angleLargeRight)
                let withBack = PersonalizationTitle(text: "Sneakers")
                withBack.leading = PersonalizationButton(size: .sm, view: .ghost, iconStart: PersonalizationIcons.arrowLeft)
                return column([PersonalizationTitle(text: "Recommended for you"), withAction, withBack])
            }),
            ("Link — text action next to a field or a label", {
                row([PersonalizationLink(text: "Cancel"), PersonalizationLink(text: "Clear")])
            }),
            ("Search Results Title", { fullWidth(searchResultsTitle()) }),
            ("Category title — with the arrow of subcategories", {
                let title = searchResultsTitle()
                title.text = "Subcategory"
                title.onSubcategories = {}
                return fullWidth(title)
            }),
            ("Accordion — collapsed with count, expanded", {
                column([
                    PersonalizationAccordion(text: "Brand", count: 12),
                    PersonalizationAccordion(text: "Size", expanded: true)
                ])
            }),
            ("List Label", { PersonalizationListLabel(text: "Popular categories") }),
            ("Badge — six themes, LG / MD / SM", {
                column([PersonalizationBadge.Size.lg, .md, .sm].map { size in
                    row([PersonalizationBadge.View.primary, .secondary, .success, .danger, .warning, .info].map { view in
                        PersonalizationBadge(text: "5", size: size, view: view)
                    })
                })
            }),
            ("Tag — primary with remove, secondary", {
                row([
                    PersonalizationTag(text: "Nike", onRemove: {}),
                    PersonalizationTag(text: "Size 42", view: .secondary, onRemove: {}),
                    PersonalizationTag(text: "Running", view: .secondary)
                ])
            })
        ]
        let counters: [ShowcaseViewController.Exhibit] = [
            ("Dots, Count", {
                let count = PersonalizationCount()
                count.set(prefix: "Showing", shown: 12, separator: "of", total: 128)
                return column([PersonalizationDots(count: 5, selectedIndex: 1), count], alignment: .leading)
            }),
            ("Dots — round; round and bars on dark", {
                column([PersonalizationDots(count: 5, selectedIndex: 1, view: .round)] + [PersonalizationDots.View.round, .bar].map { view in
                    let dots = PersonalizationDots(count: 5, selectedIndex: 1, view: view)
                    dots.onDark = true
                    dots.backgroundColor = PersonalizationColor.brandBlack
                    return dots
                })
            })
        ]
        let others: [ShowcaseViewController.Exhibit] = [
            ("Loader, Pinned Badge", {
                let loader = PersonalizationLoader()
                loader.startAnimating()
                return row([loader, PersonalizationPinnedBadge()])
            }),
            ("Product Image — 1:1, 4:3, 3:4", {
                row([
                    productImage(aspect: .square, product: DemoProducts.all[0]),
                    productImage(aspect: .landscape, product: DemoProducts.all[1]),
                    productImage(aspect: .portrait, product: DemoProducts.all[2])
                ])
            }),
            ("Empty State", { PersonalizationEmptyState(message: "No results for your request.") }),
            ("Barcode — Code 128", { row([barcodeBox(DemoLoyalty.code)]) })
        ]
        let icons: [ShowcaseViewController.Exhibit] = [
            ("Icons — the full set, 24 pt", {
                column(stride(from: 0, to: DemoIcons.all.count, by: 9).map { start in
                    row(DemoIcons.all[start..<min(start + 9, DemoIcons.all.count)].map(icon))
                })
            })
        ]
        let controls = KitControlExhibits.choices() + counters + KitControlExhibits.indicators()
        return buttons + KitControlExhibits.fields() + titles + controls + others + KitScreenExhibits.all() + icons
    }

    static func blocks() -> [ShowcaseViewController.Exhibit] {
        let products: [ShowcaseViewController.Exhibit] = [
            ("Product Card — carousel, grid, list", {
                let carousel = productCard(type: .carousel, product: DemoProducts.all[0])
                carousel.widthAnchor.constraint(equalToConstant: 220).isActive = true
                let grid = productCard(type: .grid, product: DemoProducts.all[1])
                grid.widthAnchor.constraint(equalToConstant: 161).isActive = true
                return column([carousel, grid, productCard(type: .list, product: DemoProducts.all[2])], alignment: .leading)
            }),
            ("Product Card — with a heart: carousel, grid, list", {
                let cards = [PersonalizationProductCard.CardType.carousel, .grid, .list].enumerated().map { index, type -> UIView in
                    let card = productCard(type: type, product: DemoProducts.all[index * 2])
                    card.isFavorite = index == 1
                    card.onFavoriteChange = { _ in }
                    if type == .grid { card.widthAnchor.constraint(equalToConstant: 161).isActive = true }
                    return card
                }
                return column(cards, alignment: .leading)
            }),
            ("Product Card — image 4:3, 1:1, 3:4 (carousel and list)", {
                let aspects: [PersonalizationProductImage.Aspect] = [.landscape, .square, .portrait]
                let carousel = aspects.enumerated().map { index, aspect -> UIView in
                    let card = productCard(type: .carousel, product: DemoProducts.all[index + 3])
                    card.imageAspect = aspect
                    card.widthAnchor.constraint(equalToConstant: 220).isActive = true
                    return card
                }
                let list = aspects.enumerated().map { index, aspect -> UIView in
                    let card = productCard(type: .list, product: DemoProducts.all[index + 3])
                    card.imageAspect = aspect
                    return card
                }
                return column([scrollableRow(carousel)] + list)
            }),
            ("Products Block — carousel with bars, across the screen", {
                let block = productsBlock(layout: .carousel, title: "Recommended for you", products: DemoProducts.all)
                block.showAllText = "Show all"
                block.showDots = true
                return fullWidth(block)
            }),
            ("Products Block — grid with hearts", {
                let block = productsBlock(layout: .grid, title: "Similar products", products: Array(DemoProducts.all.prefix(4)))
                block.favoriteIds = ["2"]
                block.onFavoriteChange = { _, _ in }
                return fullWidth(block)
            }),
            ("Products Block — list", {
                fullWidth(productsBlock(layout: .list, title: "Recently viewed", products: Array(DemoProducts.all.prefix(3))))
            })
        ]
        let others: [ShowcaseViewController.Exhibit] = [
            ("Instant Search — recent searches", { instantSearch(typing: false, images: false) }),
            ("Instant Search — typing, matches in bold", { instantSearch(typing: true, images: false) }),
            ("Instant Search — with images", { instantSearch(typing: false, images: true) }),
            ("Catalog — header, grid ⇄ list, count, load more", { catalog() }),
            ("Catalog — empty state", { catalogEmpty() }),
            ("Filters — range, checkbox lists with show more, reset / apply", { filters() }),
            ("In App Popup — image, one button", { inAppPopup(.image) }),
            ("In App Popup — image background, both buttons", {
                inAppPopup(.imageBackground, closeText: "Not now")
            }),
            ("In App Popup — text only, close button with text", {
                inAppPopup(.text, closeText: "Maybe later")
            }),
            ("In App Popup — icon, no buttons (cross only)", {
                inAppPopup(.icon, actionText: nil)
            }),
            ("In App Popup, fullscreen — image", { inAppPopup(.image, fullscreen: true) }),
            ("In App Popup, fullscreen — image background, both buttons", {
                inAppPopup(.imageBackground, closeText: "Not now", fullscreen: true)
            }),
            ("In App Popup, fullscreen — text only", { inAppPopup(.text, fullscreen: true) }),
            ("In App Popup, fullscreen — icon", { inAppPopup(.icon, fullscreen: true) }),
            ("Toast — top and bottom", { ToastExhibit() }),
            ("Loyalty Card — light, stamps 0 of 5", { loyaltyCard(stamps: 0) }),
            ("Loyalty Card — brand colour, stamps 4 of 5", { loyaltyCard(stamps: 4, brand: true) }),
            ("Account screen — profile, loyalty card, every item with badges 2 and 33", { fullWidth(accountScreen()) })
        ]
        // The data-bound recommender block of the demo shop goes right after its static exhibits;
        // the account's orders screens follow its main screen, then the login and the registration.
        return products + RecommenderExhibits.all() + KitCardExhibits.all() + others + KitOrderExhibits.all() + KitMessageExhibits.all()
            + KitReviewExhibits.all() + KitAuthExhibits.all()
    }

    /// The loyalty card as a host fills it: the SDK's loyalty status carries no balance, stamps
    /// or card number, so everything on the card comes from the host, images included.
    /// The brand variant is the dark example of the design file: Semantic/Info blue, white text.
    private static func loyaltyCard(stamps: Int, brand: Bool = false) -> PersonalizationLoyaltyCard {
        let card = PersonalizationLoyaltyCard()
        if brand {
            card.cardColor = DemoLoyalty.brandBlue
            card.contentColor = .white
        }
        // The kit leaves the host's logo untouched; this one is black artwork, so the demo
        // draws it as a template in the card's content colour.
        let logoTint = brand ? UIColor.white : PersonalizationColor.textPrimary
        card.logoLoader = { view in
            view.image = UIImage(named: DemoLoyalty.logo)?.withRenderingMode(.alwaysTemplate)
            view.tintColor = logoTint
        }
        card.stripeLoader = { view in DemoImageLoader.shared.load(DemoLoyalty.stripe, into: view) }
        card.emblemLoader = { view in DemoImageLoader.shared.load(DemoLoyalty.emblem, into: view) }
        card.balanceLabel = "Бонусы"
        card.balanceValue = "50 550"
        card.fields = [
            .init(label: "Владелец", value: "Олег"),
            .init(label: "Уровень", value: "Базовый")
        ]
        card.stampsTotal = 5
        card.stamps = stamps
        card.code = DemoLoyalty.code
        return card
    }

    /// The account's main screen with the layout's data: the profile, the loyalty card and every item
    /// of the menu. It sits in the showcase's scroll at the height of its content, reports no screen to
    /// popups v3 (`screenName = nil`, so it looks no SDK up) and sends nothing; a tap shows a toast.
    private static func accountScreen() -> PersonalizationAccountScreen {
        let screen = PersonalizationAccountScreen()
        screen.screenName = nil
        screen.isScrollEnabled = false
        let toast: (String) -> () -> Void = { text in { PersonalizationToast.show(text) } }
        screen.profile = PersonalizationAccountProfile(
            name: "User Name",
            details: "+7 (123) 123-45-67",
            onEdit: toast("Edit the profile")
        )
        screen.loyalty = PersonalizationAccountLoyalty(
            balance: "50 550",
            level: "Basic",
            code: DemoLoyalty.code,
            stamps: 2,
            stampsTotal: 5,
            logoLoader: { view in
                // Black artwork: drawn as a template in the card's text colour, as on the card's exhibit.
                view.image = UIImage(named: DemoLoyalty.logo)?.withRenderingMode(.alwaysTemplate)
                view.tintColor = PersonalizationColor.textPrimary
            },
            stripeLoader: { view in DemoImageLoader.shared.load(DemoLoyalty.stripe, into: view) },
            emblemLoader: { view in DemoImageLoader.shared.load(DemoLoyalty.emblem, into: view) }
        )
        screen.onOrders = toast(PersonalizationAccountScreen.defaultOrdersText)
        screen.onFavorites = toast(PersonalizationAccountScreen.defaultFavoritesText)
        screen.onMessages = toast(PersonalizationAccountScreen.defaultMessagesText)
        screen.onReviews = toast(PersonalizationAccountScreen.defaultReviewsText)
        screen.onSubscriptions = toast(PersonalizationAccountScreen.defaultSubscriptionsText)
        screen.onLogout = toast(PersonalizationAccountScreen.defaultLogoutText)
        screen.ordersBadge = 2
        screen.reviewsBadge = 33
        return screen
    }

    /// The barcode has no background of its own — scanners need white in both themes, so it sits
    /// on a white box here, the way the loyalty card places it.
    private static func barcodeBox(_ code: String) -> UIView {
        let barcode = PersonalizationBarcode(code: code)
        barcode.translatesAutoresizingMaskIntoConstraints = false
        let box = UIView()
        box.backgroundColor = .white
        box.layer.cornerRadius = PersonalizationRadius.lg
        box.addSubview(barcode)
        NSLayoutConstraint.activate([
            barcode.topAnchor.constraint(equalTo: box.topAnchor, constant: 20),
            barcode.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -20),
            barcode.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 20),
            barcode.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -20)
        ])
        return box
    }

    /// The popup as the SDK will hand it over: the host loads the image and wires the two
    /// callbacks. Fixed height here only because the showcase is a scrolling column — on screen
    /// the popup is sized by whoever presents it.
    private static func inAppPopup(
        _ view: PersonalizationInAppPopup.ContentView,
        actionText: String? = "Action",
        closeText: String? = nil,
        fullscreen: Bool = false
    ) -> UIView {
        let popup = PersonalizationInAppPopup()
        popup.presentation = fullscreen ? .fullscreen : .modal
        popup.contentView = view
        popup.title = "Pizza ipsum dolor meat lovers"
        popup.text = "Cheese ranch Philly roll pepperoni hand thin garlic bacon."
        popup.actionText = actionText
        popup.closeText = closeText
        popup.imageLoader = { image in DemoImageLoader.shared.load(DemoProducts.popupImage, into: image) }
        popup.translatesAutoresizingMaskIntoConstraints = false
        // Полноэкранному нужно больше места: отступы и кегли там на ступень крупнее.
        popup.heightAnchor.constraint(equalToConstant: fullscreen ? 620 : 460).isActive = true
        return popup
    }

    // MARK: Layout helpers

    static func row(_ views: [UIView]) -> UIView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        // A spacer absorbs the leftover width so the exhibits keep their intrinsic sizes.
        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        stack.addArrangedSubview(spacer)
        return stack
    }

    static func scrollableRow(_ views: [UIView]) -> UIView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            scroll.heightAnchor.constraint(equalTo: stack.heightAnchor)
        ])
        return scroll
    }

    /// A part of a screen with its own side paddings of 16 stands across the whole screen, as
    /// on a page: the gallery's own margins of 16 are taken back.
    static func fullWidth(_ view: UIView) -> UIView {
        let box = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: box.topAnchor),
            view.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: -PersonalizationSpacing.paddingX),
            view.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: PersonalizationSpacing.paddingX)
        ])
        return box
    }

    static func column(_ views: [UIView], alignment: UIStackView.Alignment = .fill) -> UIView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.alignment = alignment
        stack.spacing = 12
        return stack
    }

    // MARK: Component factories

    static func buttonGroup(size: PersonalizationButtonGroup.Size, view: PersonalizationButtonGroup.View = .primary) -> PersonalizationButtonGroup {
        PersonalizationButtonGroup(items: [
            .init(icon: PersonalizationIcons.grid2x2, accessibilityLabel: "Grid"),
            .init(icon: PersonalizationIcons.list, accessibilityLabel: "List")
        ], size: size, view: view)
    }

    private static func icon(_ image: UIImage?) -> UIView {
        let view = UIImageView(image: image?.withRenderingMode(.alwaysTemplate))
        view.tintColor = PersonalizationColor.textPrimary
        view.contentMode = .scaleAspectFit
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: 24),
            view.heightAnchor.constraint(equalToConstant: 24)
        ])
        return view
    }

    private static func searchResultsTitle(count: Int = 128) -> PersonalizationSearchResultsTitle {
        let title = PersonalizationSearchResultsTitle()
        title.text = "Sneakers"
        title.setResults(prefix: "Found", count: count, suffix: "products")
        title.setFilters([
            .init(label: "Nike", onRemove: {}),
            .init(label: "Size 42", onRemove: {})
        ])
        return title
    }

    private static func productImage(aspect: PersonalizationProductImage.Aspect, product: PersonalizationProduct) -> PersonalizationProductImage {
        let image = PersonalizationProductImage(aspect: aspect)
        image.widthAnchor.constraint(equalToConstant: 104).isActive = true
        DemoImageLoader.shared.load(product.imageUrl, into: image.imageView)
        return image
    }

    private static func productCard(type: PersonalizationProductCard.CardType, product: PersonalizationProduct) -> PersonalizationProductCard {
        let card = PersonalizationProductCard(type: type)
        card.brand = product.brand
        card.name = product.name
        card.price = product.price
        card.oldPrice = product.oldPrice
        card.discount = product.discount
        card.actionText = product.actionText
        if let rating = product.ratingValue { card.setRating(value: rating, reviews: product.reviews) }
        DemoImageLoader.shared.load(product.imageUrl, into: card.image.imageView)
        return card
    }

    private static func productsBlock(layout: PersonalizationProductsList.Layout, title: String, products: [PersonalizationProduct]) -> PersonalizationProductsBlock {
        let block = PersonalizationProductsBlock(layout: layout)
        block.text = title
        block.showAllText = "Show all"
        block.onShowAll = {}
        block.imageLoader = DemoProducts.imageLoader
        block.products = products
        return block
    }

    /// The catalogue as a host would wire it: the results title in the header slot drives the
    /// grid/list switch, "load more" appends a page after a short simulated delay.
    /// Instant search in its three states: recent searches before typing, suggestions with the
    /// query highlighted while typing, and rows with images. The host owns the data; the kit only
    /// renders what it is given and reports the taps.
    private static func instantSearch(typing: Bool, images: Bool) -> PersonalizationInstantSearch {
        let search = PersonalizationInstantSearch()
        search.placeholder = "want to buy..."
        search.cancelText = "Cancel"
        search.showImages = images
        search.imageLoader = { view, suggestion in DemoImageLoader.shared.load(suggestion.imageUrl, into: view) }
        search.categoriesLabel = typing ? "Category" : "Popular category"
        search.productsLabel = typing ? "Products" : "Frequently searched"
        if typing {
            search.query = "boots"
            search.setSuggestions(["winter", "mens", "kids", "for outdoor", "womens", "low", "black", "orange"])
            search.setCategories([
                PersonalizationInstantSearch.Suggestion(id: "c1", title: "Womens boots"),
                PersonalizationInstantSearch.Suggestion(id: "c2", title: "Mens boots"),
                PersonalizationInstantSearch.Suggestion(id: "c3", title: "Kids boots")
            ])
            search.setProducts([
                PersonalizationInstantSearch.Suggestion(id: "p1", title: "winter womens boots"),
                PersonalizationInstantSearch.Suggestion(id: "p2", title: "boots for mens"),
                PersonalizationInstantSearch.Suggestion(id: "p3", title: "winter boots for mens"),
                PersonalizationInstantSearch.Suggestion(id: "p4", title: "kids winter boots")
            ])
        } else {
            search.recentLabel = "Recent searches"
            search.clearText = "Clear"
            search.moreText = "more"
            search.setRecentSearches(["mens winter boots", "kids shoes", "bag", "accessories", "black boots"])
            search.setCategories([
                // The design gives categories pictures too. Photos other than the three products
                // below, so the two sections do not repeat each other.
                PersonalizationInstantSearch.Suggestion(id: "c1", title: "Running shoes", subtitle: "Shoes", imageUrl: DemoProducts.image("sneakers")),
                PersonalizationInstantSearch.Suggestion(id: "c2", title: "Running apparel", subtitle: "Clothing", imageUrl: DemoProducts.image("jacket")),
                PersonalizationInstantSearch.Suggestion(id: "c3", title: "Trail gear", subtitle: "Outdoor", imageUrl: DemoProducts.image("watch"))
            ])
            search.setProducts(DemoProducts.all.prefix(images ? 3 : 5).map {
                PersonalizationInstantSearch.Suggestion(id: $0.id, title: $0.name, subtitle: $0.price, imageUrl: $0.imageUrl)
            })
        }
        return search
    }

    /// The filters screen with the sections from the design file; toggles and ranges update its own state.
    private static func filters() -> PersonalizationFilters {
        let filters = PersonalizationFilters()
        filters.text = "Filters"
        filters.resetText = "Reset"
        filters.applyText = "Apply"
        let colors = ["All", "Black", "White", "Red", "Light blue", "Green", "Yellow", "Brown", "Grey", "Pink"]
        let ratings = ["All", "5 stars", "4+ stars", "3+ stars"]
        filters.setSections([
            .range(id: "size", title: "Size", fromLabel: "From", toLabel: "to", from: "42", to: "43", select: true),
            .options(
                id: "colors", title: "Colors",
                options: colors.enumerated().map { PersonalizationFilters.Option(id: $1.lowercased(), label: $1, checked: $0 == 1) },
                showMoreText: "Show more", showLessText: "Show less"
            ),
            .range(id: "price", title: "Price (USD)", fromLabel: "From", toLabel: "to", from: "50", to: "500"),
            .options(
                id: "rating", title: "Rating",
                options: ratings.enumerated().map { PersonalizationFilters.Option(id: $1, label: $1, checked: $0 == 1) }
            )
        ])
        return filters
    }

    /// The catalogue as a host would wire it: the category title (title + view switch, as on the
    /// CatalogGrid page) sits in the header slot and drives the grid/list switch, "load more"
    /// appends a page after a short simulated delay. The search results title with back, filters
    /// and sort belongs to the search flow — see the Search segment. The catalogue normally
    /// scrolls itself; inside the showcase's scrolling column it is switched off and lays out whole.
    private static func catalog() -> PersonalizationCatalog {
        let catalog = PersonalizationCatalog()
        catalog.isScrollEnabled = false
        let header = PersonalizationTitle(text: "Sneakers")
        let views = buttonGroup(size: .md)
        views.onSelected = { [weak catalog] index in
            catalog?.layout = index == 0 ? .grid : .list
        }
        header.trailing = views
        var shown = Array(DemoProducts.all.prefix(4))
        func render() {
            catalog.products = shown
            catalog.setCount(prefix: "Showing", shown: shown.count, separator: "of", total: DemoProducts.total)
        }
        catalog.header = header
        catalog.imageLoader = DemoProducts.imageLoader
        catalog.loadMoreText = "Load more"
        catalog.onLoadMore = { [weak catalog] in
            catalog?.isLoading = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let page = DemoProducts.all.dropFirst(shown.count % DemoProducts.all.count).prefix(4)
                shown += page.map { $0.copy(id: "\($0.id)-\(shown.count)") }
                catalog?.isLoading = false
                render()
            }
        }
        render()
        return catalog
    }

    /// Empty results: the same header, the empty state in place of the grid, nothing below.
    private static func catalogEmpty() -> UIView {
        let catalog = PersonalizationCatalog()
        catalog.isScrollEnabled = false
        // Across the screen, as on the page: the title has its own side paddings, the rest the catalog's.
        catalog.contentInset = UIEdgeInsets(top: 0, left: PersonalizationSpacing.paddingX, bottom: 0, right: PersonalizationSpacing.paddingX)
        catalog.header = searchResultsTitle(count: 0)
        catalog.emptyText = "No results for your request."
        catalog.products = []
        return fullWidth(catalog)
    }
}

// MARK: - Fixtures

private enum DemoIcons {
    static let all: [UIImage?] = [
        PersonalizationIcons.angleDown, PersonalizationIcons.angleUp, PersonalizationIcons.angleRight,
        PersonalizationIcons.angleLargeDown, PersonalizationIcons.angleLargeUp,
        PersonalizationIcons.angleLargeLeft, PersonalizationIcons.angleLargeRight,
        PersonalizationIcons.arrowLeft, PersonalizationIcons.arrowRight, PersonalizationIcons.arrowOutUpRight,
        PersonalizationIcons.arrowToTopBar, PersonalizationIcons.arrowRotateCw, PersonalizationIcons.arrowsUpDown,
        PersonalizationIcons.cross, PersonalizationIcons.crossLarge, PersonalizationIcons.minusLarge,
        PersonalizationIcons.plusLarge, PersonalizationIcons.checkLarge, PersonalizationIcons.checkCircle,
        PersonalizationIcons.checkRosette, PersonalizationIcons.checkRosetteFill, PersonalizationIcons.checkShield, PersonalizationIcons.rosette,
        PersonalizationIcons.exclamationCircle, PersonalizationIcons.star, PersonalizationIcons.starFill,
        PersonalizationIcons.heart, PersonalizationIcons.heartFill, PersonalizationIcons.shoppingCart,
        PersonalizationIcons.bags, PersonalizationIcons.userHexagon, PersonalizationIcons.envelope,
        PersonalizationIcons.messageCenter, PersonalizationIcons.messageLeftCheck, PersonalizationIcons.penPaper,
        PersonalizationIcons.trashCanAlt, PersonalizationIcons.trashCanAltFill, PersonalizationIcons.logOut,
        PersonalizationIcons.eyeSlash, PersonalizationIcons.copy, PersonalizationIcons.share,
        PersonalizationIcons.equalizerHorizontal, PersonalizationIcons.grid2x2, PersonalizationIcons.grid2x2Fill,
        PersonalizationIcons.list, PersonalizationIcons.listFill, PersonalizationIcons.magnifier,
        PersonalizationIcons.spacingMd, PersonalizationIcons.speaker, PersonalizationIcons.speakerOff
    ]
}

/// Loyalty card fixtures. The artwork is the demo's own (asset catalogue): brand art does not
/// ship in the SDK.
private enum DemoLoyalty {
    static let logo = "uikit-loyalty-logo"
    static let stripe = "asset://uikit-loyalty-stripe"
    static let emblem = "asset://uikit-loyalty-emblem"
    static let code = "2000012345678"
    /// #0087E8 — Semantic/Info in the design file; the kit has no such token, the host passes it.
    static let brandBlue = UIColor(red: 0, green: 0x87 / 255.0, blue: 0xE8 / 255.0, alpha: 1)
}

/// The toast exhibit: the pill as the design file draws it, and two buttons that run the
/// presenter over the whole screen — at the bottom and at the top edge.
private final class ToastExhibit: UIStackView {

    init() {
        super.init(frame: .zero)
        axis = .vertical
        alignment = .leading
        spacing = 12

        let bottom = PersonalizationButton(text: "Show at the bottom", size: .md, view: .secondary)
        bottom.addTarget(self, action: #selector(showBottom), for: .touchUpInside)
        let top = PersonalizationButton(text: "Show at the top", size: .md, view: .secondary)
        top.addTarget(self, action: #selector(showTop), for: .touchUpInside)
        let buttons = UIStackView(arrangedSubviews: [bottom, top])
        buttons.spacing = 8

        addArrangedSubview(PersonalizationToast(text: "Copied"))
        addArrangedSubview(buttons)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func showBottom() {
        PersonalizationToast.show("Copied")
    }

    @objc private func showTop() {
        PersonalizationToast.show("Code copied to clipboard", position: .top)
    }
}

/// Static products for the exhibits. Strings arrive formatted — that is the kit's contract.
private enum DemoProducts {
    static let total = 128

    static let imageLoader: (UIImageView, PersonalizationProduct) -> Void = { view, product in
        DemoImageLoader.shared.load(product.imageUrl, into: view)
    }

    /// Photos ship with the app (asset catalogue): the showcase must not depend on the network.
    static func image(_ seed: String) -> String { "asset://uikit-\(seed)" }

    /// Stand-in artwork for the in-app popup exhibits.
    static let popupImage = image("jacket")

    static let all: [PersonalizationProduct] = [
        PersonalizationProduct(id: "1", name: "Air Zoom Pegasus 41 running shoes", price: "$140", imageUrl: image("pegasus"), brand: "Nike", ratingValue: "4.7", reviews: 128, oldPrice: "$165", discount: "-15%", actionText: "Add to cart"),
        PersonalizationProduct(id: "2", name: "Wireless over-ear headphones", price: "$299", imageUrl: image("headphones"), brand: "Sony", ratingValue: "4.8", reviews: 2140, actionText: "Add to cart"),
        PersonalizationProduct(id: "3", name: "Everyday backpack 20 L", price: "$89", imageUrl: image("backpack"), brand: "Peak Design", ratingValue: "4.6", reviews: 412, oldPrice: "$110", discount: "-19%", actionText: "Add to cart"),
        PersonalizationProduct(id: "4", name: "Trail running jacket", price: "$175", imageUrl: image("jacket"), brand: "Salomon", ratingValue: "4.5", reviews: 77, actionText: "Add to cart"),
        PersonalizationProduct(id: "5", name: "Polarized sunglasses", price: "$120", imageUrl: image("sunglasses"), brand: "Oakley", ratingValue: "4.4", reviews: 305, oldPrice: "$150", discount: "-20%", actionText: "Add to cart"),
        PersonalizationProduct(id: "6", name: "Insulated bottle 750 ml", price: "$35", imageUrl: image("bottle"), brand: "Hydro Flask", ratingValue: "4.9", reviews: 980, actionText: "Add to cart"),
        PersonalizationProduct(id: "7", name: "GPS running watch", price: "$449", imageUrl: image("watch"), brand: "Garmin", ratingValue: "4.7", reviews: 1532, actionText: "Add to cart"),
        PersonalizationProduct(id: "8", name: "Court sneakers", price: "$95", imageUrl: image("sneakers"), brand: "Adidas", ratingValue: "4.3", reviews: 64, oldPrice: "$120", discount: "-21%", actionText: "Add to cart")
    ]
}

private extension PersonalizationProduct {
    func copy(id: String) -> PersonalizationProduct {
        PersonalizationProduct(
            id: id, name: name, price: price, imageUrl: imageUrl, brand: brand, ratingValue: ratingValue,
            reviews: reviews, oldPrice: oldPrice, discount: discount, actionText: actionText
        )
    }
}

/// The smallest possible image loader: URLSession plus an in-memory cache. The kit hands the host
/// an `UIImageView` and stays out of networking; a real app would plug in its own library here.
final class DemoImageLoader {
    static let shared = DemoImageLoader()

    private let cache = NSCache<NSString, UIImage>()
    /// The URL each image view is waiting for, so a late response cannot overwrite a newer request.
    private var pending: [ObjectIdentifier: URL] = [:]

    func load(_ urlString: String?, into imageView: UIImageView) {
        imageView.image = nil
        guard let urlString, let url = URL(string: urlString) else {
            pending[ObjectIdentifier(imageView)] = nil
            return
        }
        // Bundled photos: `asset://<name>` resolves in the asset catalogue, no request. A data
        // asset (the sample GIF) shows its first frame, as the kit does for every cover.
        if url.scheme == "asset", let host = url.host {
            pending[ObjectIdentifier(imageView)] = nil
            imageView.image = UIImage(named: host) ?? NSDataAsset(name: host).flatMap { UIImage(data: $0.data) }
            return
        }
        if let cached = cache.object(forKey: urlString as NSString) {
            imageView.image = cached
            return
        }
        pending[ObjectIdentifier(imageView)] = url
        URLSession.shared.dataTask(with: url) { [weak self, weak imageView] data, _, _ in
            guard let self, let data, let image = UIImage(data: data) else { return }
            self.cache.setObject(image, forKey: urlString as NSString)
            DispatchQueue.main.async {
                guard let imageView, self.pending[ObjectIdentifier(imageView)] == url else { return }
                self.pending[ObjectIdentifier(imageView)] = nil
                imageView.image = image
            }
        }.resume()
    }
}
