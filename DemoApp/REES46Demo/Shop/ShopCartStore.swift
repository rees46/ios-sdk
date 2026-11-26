import Foundation
import REES46

/// One line of the demo shop's cart: a snapshot of the product taken when it was added — the cart
/// screen shows these texts and never asks for the product again — with how many and whether the
/// line is selected for the purchase.
struct ShopCartLine: Codable, Equatable {
    var id: String
    var name: String
    var imageUrl: String?
    /// The price of one, for the sums, and its text as the card showed it.
    var price: Double
    var priceText: String
    /// The old price of one and its text; `nil` when the product has none.
    var oldPrice: Double?
    var oldPriceText: String?
    /// The shop's currency of the product, for the sums.
    var currency: String?
    var quantity: Int
    var selected: Bool
}

/// A product as the cart takes it from a card or a page: the numbers and the texts of the card.
struct ShopCartProduct: Equatable {
    var id: String
    var name: String
    var imageUrl: String?
    var price: Double
    var priceText: String
    var oldPrice: Double?
    var oldPriceText: String?
    var currency: String?
}

/// The events of the cart and of the favorites. In the app — the SDK's public tracking calls
/// (`ShopSDKEvents`), in the tests — a fake that records them.
protocol ShopCartEvents: AnyObject {
    func addToCart(_ item: TrackingItem)
    func syncCart(_ items: [TrackingItem])
    func removeFromCart(_ id: String)
    func purchase(_ request: PurchaseTrackingRequest)
    func addToFavorites(_ id: String)
    func removeFromFavorites(_ id: String)
}

/// The cart on the server and its products, for the restore at launch.
protocol ShopCartRemote {
    /// The lines of the server's cart: product id and quantity.
    func cart(_ done: @escaping (Result<[(id: String, quantity: Int)], Error>) -> Void)
    /// The product by its id; `nil` when there is none or the call failed.
    func product(_ id: String, _ done: @escaping (ShopCartProduct?) -> Void)
}

/// The demo shop's cart: the lines, their selection and quantities, kept in `UserDefaults` as JSON
/// between launches. Every change is posted as `didChange` — the header's counter and the cart
/// screen follow it on every screen — and sends its cart event:
/// - a new line — `addToCart` with quantity 1 and the price;
/// - one more of a line, a new quantity — `syncCart` with all the lines;
/// - the trash of one line — `removeFromCart`;
/// - removing the selected lines, a purchase — `syncCart` with what is left, `[]` when nothing.
///
/// Used on the main thread only.
final class ShopCartStore {

    static let key = "demo_shop_cart"
    static let didChange = Notification.Name("ShopCartStore.didChange")

    /// Whether the lines are all, some or none selected: the "Select all" checkbox.
    enum Selection: Equatable {
        case all, some, none
    }

    private(set) var lines: [ShopCartLine] = []

    private let defaults: UserDefaults
    private let events: ShopCartEvents
    private var restoreStarted = false

    init(defaults: UserDefaults = .standard, events: ShopCartEvents) {
        self.defaults = defaults
        self.events = events
        lines = Self.load(from: defaults)
    }

    // MARK: - Changes

    /// Adds one of the product: a new line, selected, or one more of the line it already has.
    func add(_ product: ShopCartProduct) {
        if let index = lines.firstIndex(where: { $0.id == product.id }) {
            lines[index].quantity += 1
            changed()
            events.syncCart(trackingItems(lines))
        } else {
            lines.append(ShopCartLine(
                id: product.id, name: product.name, imageUrl: product.imageUrl,
                price: product.price, priceText: product.priceText,
                oldPrice: product.oldPrice, oldPriceText: product.oldPriceText,
                currency: product.currency, quantity: 1, selected: true
            ))
            changed()
            events.addToCart(TrackingItem(id: product.id, quantity: 1, price: product.price))
        }
    }

    /// A new quantity of the line, at least 1.
    func setQuantity(_ quantity: Int, of id: String) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        let quantity = max(1, quantity)
        guard lines[index].quantity != quantity else { return }
        lines[index].quantity = quantity
        changed()
        events.syncCart(trackingItems(lines))
    }

    func setSelected(_ selected: Bool, of id: String) {
        guard let index = lines.firstIndex(where: { $0.id == id }), lines[index].selected != selected else { return }
        lines[index].selected = selected
        changed()
    }

    /// "Select all": everything selected — nothing is; otherwise everything is.
    func toggleSelectAll() {
        let select = selection != .all
        guard lines.contains(where: { $0.selected != select }) else { return }
        for index in lines.indices { lines[index].selected = select }
        changed()
    }

    /// The trash of one line.
    func remove(_ id: String) {
        guard lines.contains(where: { $0.id == id }) else { return }
        lines.removeAll { $0.id == id }
        changed()
        events.removeFromCart(id)
    }

    /// The trash of the title: the selected lines go.
    func removeSelected() {
        guard lines.contains(where: \.selected) else { return }
        lines.removeAll(where: \.selected)
        changed()
        events.syncCart(trackingItems(lines))
    }

    /// The simplified purchase of the lines `ids`: `purchase` with an order id of the demo, the lines
    /// and their sum; then the lines leave the cart and `syncCart` sends what is left. Returns the
    /// order id, `nil` when none of the lines is in the cart.
    @discardableResult
    func purchase(_ ids: [String], at date: Date = Date()) -> String? {
        let bought = lines.filter { ids.contains($0.id) }
        guard !bought.isEmpty else { return nil }
        let orderId = "demo-\(Int64((date.timeIntervalSince1970 * 1000).rounded()))"
        events.purchase(PurchaseTrackingRequest(
            orderId: orderId,
            orderPrice: Self.sum(bought),
            items: bought.map { PurchaseItemRequest(id: $0.id, amount: $0.quantity, price: $0.price) }
        ))
        lines.removeAll { ids.contains($0.id) }
        changed()
        events.syncCart(trackingItems(lines))
        return orderId
    }

    // MARK: - Sums

    /// All the units in the cart, selected or not: the header's counter.
    var totalUnits: Int { lines.reduce(0) { $0 + $1.quantity } }

    var selectedLines: [ShopCartLine] { lines.filter(\.selected) }

    /// The units of the selected lines: "Total for N items".
    var selectedUnits: Int { selectedLines.reduce(0) { $0 + $1.quantity } }

    /// Σ price × quantity of the selected lines.
    var total: Double { Self.sum(selectedLines) }

    /// Σ (old price or price) × quantity of the selected lines; `nil` when it is not above the total.
    var oldTotal: Double? {
        let old = selectedLines.reduce(0) { $0 + ($1.oldPrice ?? $1.price) * Double($1.quantity) }
        return old > total + 0.000_001 ? old : nil
    }

    /// The shop's currency, from the lines.
    var currency: String? {
        (selectedLines + lines).lazy.compactMap(\.currency).first { !$0.isEmpty }
    }

    var selection: Selection {
        let selected = lines.filter(\.selected).count
        if selected == 0 { return .none }
        return selected == lines.count ? .all : .some
    }

    private static func sum(_ lines: [ShopCartLine]) -> Double {
        lines.reduce(0) { $0 + $1.price * Double($1.quantity) }
    }

    private func trackingItems(_ lines: [ShopCartLine]) -> [TrackingItem] {
        lines.map { TrackingItem(id: $0.id, quantity: $0.quantity, price: $0.price) }
    }

    // MARK: - Restore

    /// Once per launch: when the stored cart is empty, the lines of the server's cart with their
    /// products, asked in parallel; an item without a product or with a failed call is skipped.
    /// The lines come selected, with the server's quantities, and send no events. A failure is
    /// logged and changes nothing; so does an answer that comes after something was added.
    func restoreIfEmpty(from remote: ShopCartRemote, completion: (() -> Void)? = nil) {
        guard !restoreStarted else { completion?(); return }
        restoreStarted = true
        guard lines.isEmpty else { completion?(); return }
        remote.cart { [weak self] result in
            Self.onMain {
                guard let self else { return }
                switch result {
                case .failure(let error):
                    print("[demo shop] the cart was not restored: \(error)")
                    completion?()
                case .success(let items) where items.isEmpty:
                    completion?()
                case .success(let items):
                    self.restore(items, from: remote, completion: completion)
                }
            }
        }
    }

    private func restore(_ items: [(id: String, quantity: Int)], from remote: ShopCartRemote, completion: (() -> Void)?) {
        var found: [Int: ShopCartLine] = [:]
        let group = DispatchGroup()
        for (index, item) in items.enumerated() {
            group.enter()
            remote.product(item.id) { product in
                Self.onMain {
                    if let product {
                        found[index] = ShopCartLine(
                            id: product.id, name: product.name, imageUrl: product.imageUrl,
                            price: product.price, priceText: product.priceText,
                            oldPrice: product.oldPrice, oldPriceText: product.oldPriceText,
                            currency: product.currency, quantity: max(1, item.quantity), selected: true
                        )
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { [weak self] in
            defer { completion?() }
            guard let self else { return }
            guard self.lines.isEmpty else {
                print("[demo shop] the cart changed while it was restored: the server's lines are dropped")
                return
            }
            let restored = found.keys.sorted().compactMap { found[$0] }
            guard !restored.isEmpty else { return }
            self.lines = restored
            self.changed()
        }
    }

    private static func onMain(_ body: @escaping () -> Void) {
        if Thread.isMainThread { body() } else { DispatchQueue.main.async(execute: body) }
    }

    // MARK: - Storage

    private func changed() {
        if let data = try? JSONEncoder().encode(lines) {
            defaults.set(data, forKey: Self.key)
        }
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    /// The stored lines; a value that does not read — none.
    private static func load(from defaults: UserDefaults) -> [ShopCartLine] {
        guard let data = defaults.data(forKey: key) else { return [] }
        guard let lines = try? JSONDecoder().decode([ShopCartLine].self, from: data) else {
            print("[demo shop] the stored cart does not read: it starts empty")
            defaults.removeObject(forKey: key)
            return []
        }
        return lines
    }
}

/// The demo shop's favorites: product ids, kept the way the cart is. Turning the heart on sends
/// `addToFavorites`, off — `removeFromFavorites`.
final class ShopFavoritesStore {

    static let key = "demo_shop_favorites"
    static let didChange = Notification.Name("ShopFavoritesStore.didChange")

    private(set) var ids: Set<String>

    private let defaults: UserDefaults
    private let events: ShopCartEvents

    init(defaults: UserDefaults = .standard, events: ShopCartEvents) {
        self.defaults = defaults
        self.events = events
        if let data = defaults.data(forKey: Self.key), let stored = try? JSONDecoder().decode([String].self, from: data) {
            ids = Set(stored)
        } else {
            if defaults.object(forKey: Self.key) != nil {
                print("[demo shop] the stored favorites do not read: they start empty")
                defaults.removeObject(forKey: Self.key)
            }
            ids = []
        }
    }

    func contains(_ id: String) -> Bool { ids.contains(id) }

    func set(_ favorite: Bool, for id: String) {
        guard ids.contains(id) != favorite else { return }
        if favorite { ids.insert(id) } else { ids.remove(id) }
        if let data = try? JSONEncoder().encode(ids.sorted()) {
            defaults.set(data, forKey: Self.key)
        }
        NotificationCenter.default.post(name: Self.didChange, object: self)
        if favorite { events.addToFavorites(id) } else { events.removeFromFavorites(id) }
    }
}

/// Sums in the shop's way, for a price without `price_formatted`: the number with its grouping by
/// three, up to two decimals, then the currency — "8 450 ₽".
enum ShopPriceFormat {

    static func text(_ value: Double, currency: String?) -> String {
        let number = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        guard let currency, !currency.isEmpty else { return number }
        return number + " " + currency
    }

    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSize = 3
        formatter.groupingSeparator = " "
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter
    }()
}
