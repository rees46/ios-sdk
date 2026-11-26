import UIKit
import REES46

/// The cart: the shop's header, the title with a back button, "Select all" with the trash of the
/// selected lines, then a kit cart item for each line of `Shop.cart`. While something is selected,
/// the kit's cart bar is pinned to the bottom with the total of the selected lines and "Check out";
/// the list scrolls so its last row rises above the bar. An empty cart shows the kit's state with
/// "Continue shopping" instead.
///
/// The screen only shows the store and hands it the taps: the store sends the cart events. The heart
/// of a row is the demo's favorites (`Shop.favorites`). "Buy" and "Check out" are the simplified
/// purchase: the order goes out and "Order placed" takes the cart's place on the stack.
final class ShopCartViewController: UIViewController {

    private let cart = Shop.cart
    private let favorites = Shop.favorites

    private let topBlock = UIStackView()
    private let titleRow = PersonalizationTitle(text: "Cart")
    private let backButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.angleLargeLeft)
    private let selectRow = UIStackView()
    private let selectAll = PersonalizationCheckboxWithLabel(text: "Select all", size: .md)
    private let removeSelectedButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.trashCanAlt)
    private let scroll = UIScrollView()
    private let list = UIStackView()
    /// The rows by the id of their line: a change updates them in place, their images stay.
    private var rows: [String: PersonalizationCartItem] = [:]
    private let bar = PersonalizationCartBar(actionText: "Check out")
    private let emptyState = PersonalizationState(
        icon: PersonalizationIcons.shoppingCart,
        message: "There are no products in your cart yet.",
        actionText: "Continue shopping",
        theme: .neutral
    )
    private var observers: [NSObjectProtocol] = []

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensCart: false)
        setupTop(under: header)
        setupList()
        setupBar()
        setupEmpty()
        for (name, object) in [(ShopCartStore.didChange, cart as AnyObject), (ShopFavoritesStore.didChange, favorites as AnyObject)] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                self?.render()
            })
        }
        render()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DemoScreen.opened(DemoScreen.cart)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The last row rises above the bar; the scroll adds the bottom safe area by itself, and the
        // bar's height already holds it.
        let bottom = bar.isHidden ? 0 : max(0, bar.bounds.height - view.safeAreaInsets.bottom)
        if scroll.contentInset.bottom != bottom {
            scroll.contentInset.bottom = bottom
            scroll.verticalScrollIndicatorInsets.bottom = bottom
        }
    }

    // MARK: - Showing the store

    private func render() {
        let lines = cart.lines
        let isEmpty = lines.isEmpty
        selectRow.isHidden = isEmpty
        scroll.isHidden = isEmpty
        emptyState.isHidden = !isEmpty

        for (id, row) in rows where !lines.contains(where: { $0.id == id }) {
            row.removeFromSuperview()
            rows[id] = nil
        }
        for (index, line) in lines.enumerated() {
            let row = rows[line.id] ?? makeRow(for: line)
            rows[line.id] = row
            if list.arrangedSubviews.firstIndex(of: row) != index {
                list.insertArrangedSubview(row, at: index)
            }
            show(line, in: row)
        }

        switch cart.selection {
        case .all: selectAll.checkState = .checked
        case .some: selectAll.checkState = .indeterminate
        case .none: selectAll.checkState = .unchecked
        }
        removeSelectedButton.isEnabled = cart.selection != .none

        let units = cart.selectedUnits
        bar.isHidden = isEmpty || units == 0
        bar.caption = "Total for \(units) \(units == 1 ? "item" : "items"):"
        bar.total = ShopPriceFormat.text(cart.total, currency: cart.currency)
        bar.oldTotal = cart.oldTotal.map { ShopPriceFormat.text($0, currency: cart.currency) }
        view.setNeedsLayout()
    }

    private func makeRow(for line: ShopCartLine) -> PersonalizationCartItem {
        let row = PersonalizationCartItem()
        let id = line.id
        row.minQuantity = 1
        row.maxQuantity = nil
        row.actionText = "Buy"
        DemoImageLoader.shared.load(line.imageUrl, into: row.image.imageView)
        row.onSelectedChange = { [weak self] selected in self?.cart.setSelected(selected, of: id) }
        row.onFavoriteChange = { [weak self] favorite in self?.favorites.set(favorite, for: id) }
        row.onRemove = { [weak self] in self?.cart.remove(id) }
        row.onQuantityChange = { [weak self] quantity in self?.cart.setQuantity(quantity, of: id) }
        row.onAction = { [weak self] in self?.buy([id]) }
        row.onTap = { [weak self] in self?.openShopProduct(id) }
        return row
    }

    private func show(_ line: ShopCartLine, in row: PersonalizationCartItem) {
        row.price = line.priceText
        // The snapshot keeps an old price only when it is above the price.
        row.oldPrice = line.oldPriceText == line.priceText ? nil : line.oldPriceText
        row.name = line.name
        row.selected = line.selected
        row.isFavorite = favorites.contains(line.id)
        row.quantity = line.quantity
    }

    // MARK: - Actions

    /// The simplified purchase: the order goes out, the lines leave the cart, and "Order placed"
    /// takes the cart's place — back from it goes to Home.
    private func buy(_ ids: [String]) {
        guard cart.purchase(ids) != nil, let stack = navigationController else { return }
        let root = stack.viewControllers.first.map { [$0] } ?? []
        stack.setViewControllers(root + [ShopOrderPlacedViewController()], animated: true)
    }

    @objc private func backTapped() {
        navigationController?.popViewController(animated: true)
    }

    @objc private func selectAllTapped() {
        cart.toggleSelectAll()
        // The checkbox toggles itself on a tap; the store decides.
        render()
    }

    @objc private func removeSelectedTapped() {
        cart.removeSelected()
    }

    @objc private func checkoutTapped() {
        buy(cart.selectedLines.map(\.id))
    }
}

// MARK: - Layout

private extension ShopCartViewController {

    /// The title with the back button and, while there are lines, "Select all" with the trash: 40
    /// high each, 16 at the sides, 4 apart, like the kit's page titles.
    func setupTop(under header: UIView) {
        backButton.accessibilityLabel = "Back"
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        titleRow.leading = backButton

        selectAll.addTarget(self, action: #selector(selectAllTapped), for: .valueChanged)
        removeSelectedButton.accessibilityLabel = "Remove selected"
        removeSelectedButton.addTarget(self, action: #selector(removeSelectedTapped), for: .touchUpInside)
        selectRow.axis = .horizontal
        selectRow.alignment = .center
        selectRow.spacing = PersonalizationSpacing.sm  // 4
        selectRow.addArrangedSubview(selectAll)
        selectRow.addArrangedSubview(removeSelectedButton)
        selectRow.heightAnchor.constraint(equalToConstant: Self.rowHeight).isActive = true
        titleRow.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.rowHeight).isActive = true

        topBlock.axis = .vertical
        topBlock.spacing = PersonalizationSpacing.sm  // 4
        topBlock.addArrangedSubview(titleRow)
        topBlock.addArrangedSubview(selectRow)
        topBlock.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBlock)
        NSLayoutConstraint.activate([
            topBlock.topAnchor.constraint(equalTo: header.bottomAnchor),
            topBlock.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: PersonalizationSpacing.paddingX),
            topBlock.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -PersonalizationSpacing.paddingX)
        ])
    }

    /// The rows: 16 around the list and between the rows.
    func setupList() {
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(scroll, belowSubview: topBlock)
        list.axis = .vertical
        list.spacing = PersonalizationSpacing.xl  // 16
        list.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(list)
        let padding = PersonalizationSpacing.xl  // 16
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topBlock.bottomAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            list.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: padding),
            list.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -padding),
            list.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: padding),
            list.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -padding)
        ])
    }

    /// Pinned to the bottom over the list; its surface runs under the home indicator.
    func setupBar() {
        bar.onAction = { [weak self] in self?.checkoutTapped() }
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
    }

    /// The empty cart fills the rest of the screen.
    func setupEmpty() {
        emptyState.onAction = { [weak self] in self?.navigationController?.popToRootViewController(animated: true) }
        emptyState.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyState)
        NSLayoutConstraint.activate([
            emptyState.topAnchor.constraint(equalTo: topBlock.bottomAnchor),
            emptyState.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)
        ])
    }

    static let rowHeight: CGFloat = 40
}

/// "Order placed": the shop's header and the kit's state — the check in the success colour, the
/// thanks and "Continue shopping" back to Home. It takes the cart's place on the stack, so the swipe
/// back goes to Home as well.
final class ShopOrderPlacedViewController: UIViewController {

    private let state = PersonalizationState(
        icon: PersonalizationIcons.checkCircle,
        title: "Thank you for your order!",
        message: "Your order has been placed. We will check availability, pack it and hand it over for delivery.",
        actionText: "Continue shopping",
        theme: .success
    )

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric)
        state.onAction = { [weak self] in self?.navigationController?.popToRootViewController(animated: true) }
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: header.bottomAnchor),
            state.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            state.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DemoScreen.opened(DemoScreen.orderPlaced)
    }
}
