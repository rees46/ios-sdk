import UIKit
import REES46

/// Shop home: the shop's header with the cart, then a row of the search field and the popups menu,
/// the stories bar, the recommender carousel and the top-level categories, one column under the
/// header. The popups menu shows a popup v3 of `DemoPopups` by hand.
///
/// The search is the shop's `ShopSearchBar`, shown unfocused: a tap on its field opens its panel in
/// place, and the popups menu and the rest of Home step aside; "Cancel" or a submitted phrase brings
/// them back. The header stays. A product tapped in a story opens its page by the id the stories
/// callbacks carry. On launch Home asks the server for the cart once, when the stored one is empty.
/// The hearts of the recommender carousel are the kit's favorites (`ShopFavorites`).
final class ShopHomeViewController: UIViewController {

    private let scroll = UIScrollView()
    private let popupsButton = ShopRoundButton.popups()
    private let searchBar = ShopSearchBar()
    /// The row of the search field and the popups menu.
    private var searchRow = UIView()
    /// On stories API v3: slides with a link get "Share", which hands out the demo's own scheme.
    private let stories = PersonalizationStories(
        code: Shop.storiesCode,
        shopId: AppEnvironments.shopId,
        apiV3Domain: DemoStoriesLinks.apiV3Domain
    )
    private let recommender = PersonalizationRecommenderBlock(code: Shop.blockCode, shopId: AppEnvironments.shopId)
    private let categories = ShopCategoriesSection()
    /// Rows hidden while the search panel is open.
    private var browseRows: [UIView] = []
    /// The last story tap opened a product: its link stays with the shop, not the SDK.
    private var storyProductOpened = false
    private var sdkHandle: Cancellable?
    private var favorites: ShopFavoritesFollower?

    deinit {
        sdkHandle?.cancel()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Shop"
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        setupSearch()
        setupPopups()
        setupBlocks()
        setupLayout()
        sdkHandle = Shop.withSDK { [weak self] sdk in self?.categories.load(with: sdk) }
        Shop.restoreCart()
        ShopFavorites.forgetLegacyStore()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DemoScreen.opened(DemoScreen.home)
    }

    private func setupSearch() {
        searchBar.host = self
        searchBar.onSearchingChanged = { [weak self] searching in self?.showSearch(searching) }
    }

    private func setupPopups() {
        popupsButton.menuItems = DemoPopups.manual.map { popup in
            (title: popup.title, action: { DemoPopups.show(popup.id) })
        }
        // iOS 13 has no menus on controls: there the button shows the same items as an action sheet.
        if #available(iOS 14.0, *) { return }
        popupsButton.addTarget(self, action: #selector(popupsTapped), for: .touchUpInside)
    }

    @objc private func popupsTapped() {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        for popup in DemoPopups.manual {
            sheet.addAction(UIAlertAction(title: popup.title, style: .default) { _ in DemoPopups.show(popup.id) })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        sheet.popoverPresentationController?.sourceView = popupsButton
        sheet.popoverPresentationController?.sourceRect = popupsButton.bounds
        present(sheet, animated: true)
    }

    private func showSearch(_ searching: Bool) {
        // The field takes the whole row with its "Cancel"; the popups menu comes back with Home.
        popupsButton.isHidden = searching
        browseRows.forEach { $0.isHidden = searching }
        scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: false)
    }

    private func setupBlocks() {
        // The covers start at the page margin; the column sets the gaps above and below the bar.
        stories.bar.contentInsets = UIEdgeInsets(
            top: 0, left: PersonalizationSpacing.paddingX, bottom: 0, right: PersonalizationSpacing.paddingX
        )
        stories.promoCopiedText = "Code copied"
        stories.shareUrlTransform = DemoStoriesLinks.appSchemeLink
        stories.hostViewController = self
        stories.communicationDelegate = self

        recommender.actionText = Shop.actionText
        recommender.onProductTap = { [weak self] product in self?.openShopProduct(product.id) }
        recommender.onProductAction = { [weak self] product in
            Shop.addToCart(recommended: product, source: self?.recommender.trackingSource, from: self)
        }
        recommender.onFavoriteChange = { product, favorite in ShopFavorites.set(product, favorite: favorite) }
        favorites = ShopFavoritesFollower { [weak self] ids in self?.recommender.favoriteIds = ids }

        categories.onSelect = { [weak self] item in self?.openShopCategory(id: item.id, name: item.name) }
    }
}

// MARK: - Layout

private extension ShopHomeViewController {

    func setupLayout() {
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric)
        // From the search the cart and the favorites open with the search closed: keyboard down,
        // panel gone, and Home is back without it on the way back.
        header.header.onCart = { [weak self] in
            guard let self else { return }
            if self.searchBar.isSearching { self.searchBar.close() }
            self.openShopCart()
        }
        header.header.onAccount = { [weak self] in
            guard let self else { return }
            if self.searchBar.isSearching { self.searchBar.close() }
            self.openShopFavorites()
        }
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .onDrag
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        // The field fills the row and the popups menu stands at its end, 8 apart, centred on the
        // field while its panel is closed; while searching the menu is hidden.
        let searchStack = UIStackView(arrangedSubviews: [searchBar, popupsButton])
        searchStack.axis = .horizontal
        searchStack.alignment = .center
        searchStack.spacing = PersonalizationSpacing.md  // 8
        searchRow = searchStack.shopInset()

        // The widgets hide themselves when they have nothing to show; Home hides their rows
        // instead, so leaving the search never brings back a block that hid itself.
        let storiesRow = stories.shopInset(horizontal: 0)
        // The carousel has its own paddings of 16 and runs from edge to edge.
        let recommenderRow = recommender.shopInset(horizontal: 0)
        let categoriesRow = categories.shopInset()
        browseRows = [storiesRow, recommenderRow, categoriesRow]

        let column = UIStackView(arrangedSubviews: [searchRow] + browseRows)
        column.axis = .vertical
        // A hidden row takes its gap along: the gap of the row before it stays.
        column.setCustomSpacing(PersonalizationSpacing.lg, after: searchRow)         // 12
        // 24 between the rows; the carousel brings 16 of them as its own padding.
        column.setCustomSpacing(PersonalizationSpacing.md, after: storiesRow)        // 8
        column.setCustomSpacing(PersonalizationSpacing.md, after: recommenderRow)    // 8
        column.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(column)
        NSLayoutConstraint.activate([
            // The header ends with its own 8 below its row.
            column.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            column.bottomAnchor.constraint(
                equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -PersonalizationSpacing.xl4
            ),
            column.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            column.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])
    }
}

// MARK: - Stories

/// The stories callbacks of the SDK: a tapped product comes with its id — the product element, the
/// slide button of a product slide, a carousel card — and opens its page here. The viewer is closed
/// by then; the SDK asks next whether to open the product's link itself, and the shop declines.
/// The game link of a slide's button opens the game here too (see `DemoGame`). Other links (a button
/// to a web page) the SDK opens.
extension ShopHomeViewController: StoriesCommunicationProtocol {

    func receiveIosLink(text: String) {}

    func receiveSelectedProductData(products: StoriesElement) {
        openStoryProduct(products.productId)
    }

    func receiveSelectedCarouselProductData(products: StoriesProduct) {
        openStoryProduct(products.id)
    }

    /// A copied promo code: nothing to open.
    func receiveSelectedPromocodeProductData(promoCodeSlide: StoriesPromoCodeElement) {}

    func shouldOpenLinkBySdk(url: String) -> Bool {
        defer { storyProductOpened = false }
        if storyProductOpened { return false }
        return !DemoGame.open(url)
    }

    private func openStoryProduct(_ id: String?) {
        storyProductOpened = !(id ?? "").isEmpty
        if let id, storyProductOpened { openShopProduct(id) }
    }
}
