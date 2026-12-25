import Foundation
import REES46

/// One order placed in the demo's cart, as the device keeps it: the id the purchase went out with,
/// when, and the cart lines bought — their texts, prices, pictures and quantities.
struct ShopPlacedOrder: Codable, Equatable {
    var id: String
    var date: Date
    var lines: [ShopCartLine]
}

/// The demo's "shop backend" for the account's orders: the orders the demo's cart placed on this
/// device, newest first, kept in `UserDefaults` as a JSON string between launches.
///
/// The shop's own order history (`orders/by_user`) needs the shop's secret key, and the demo has no
/// real one in its configuration: it shows the orders it placed itself. They belong to the customer,
/// but the demo erases none of the customer's data — not its cart either — so nothing erases them.
/// One order per id; used on the main thread only.
final class ShopOrderHistory {

    static let key = "demo_shop_orders"

    private(set) var orders: [ShopPlacedOrder]

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        orders = Self.load(from: defaults)
    }

    /// A new order goes first; one with an id already kept replaces it.
    func add(_ order: ShopPlacedOrder) {
        guard !order.id.isEmpty else { return }
        orders.removeAll { $0.id == order.id }
        orders.insert(order, at: 0)
        save()
    }

    func order(id: String) -> ShopPlacedOrder? {
        orders.first { $0.id == id }
    }

    /// Every order goes.
    func clear() {
        orders = []
        defaults.removeObject(forKey: Self.key)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(orders), let json = String(data: data, encoding: .utf8) {
            defaults.set(json, forKey: Self.key)
        }
    }

    /// The kept orders. A value that is not a JSON list is dropped; so is each order that does not
    /// read, and a repeated id.
    private static func load(from defaults: UserDefaults) -> [ShopPlacedOrder] {
        guard let value = defaults.object(forKey: key) else { return [] }
        let data: Data?
        switch value {
        case let text as String: data = text.data(using: .utf8)
        case let bytes as Data: data = bytes
        default: data = nil
        }
        guard let data, let list = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else {
            print("[demo shop] the kept orders do not read: the history starts empty")
            defaults.removeObject(forKey: key)
            return []
        }
        var orders: [ShopPlacedOrder] = []
        for item in list {
            guard JSONSerialization.isValidJSONObject(item),
                  let itemData = try? JSONSerialization.data(withJSONObject: item),
                  let order = try? JSONDecoder().decode(ShopPlacedOrder.self, from: itemData),
                  !order.id.isEmpty else {
                print("[demo shop] a kept order does not read: it is dropped")
                continue
            }
            if !orders.contains(where: { $0.id == order.id }) { orders.append(order) }
        }
        return orders
    }
}

/// The account's orders of the demo: the device's history as the kit's orders, and "Repeat".
enum ShopOrders {

    static let history = ShopOrderHistory()

    /// How the demo's orders reach the customer; the purchase is simplified, so it is always this.
    static let delivery = "Courier"

    /// The orders screen's loader: the device's history. Read on the main thread, where the cart
    /// writes it.
    @MainActor
    static func load(_ history: ShopOrderHistory = ShopOrders.history) -> [PersonalizationOrder] {
        history.orders.map { order($0) }
    }

    /// A placed order as the kit shows it: the short number — the last 6 characters of its id, as on
    /// every demo ("Order #123456") — current, "Placed on <date>" in the info colour, by courier, the
    /// lines with their prices and pictures, and the totals — "N items", the subtotal, free delivery by
    /// courier in the success tone, "To pay".
    static func order(_ placed: ShopPlacedOrder, timeZone: TimeZone = .current) -> PersonalizationOrder {
        let units = placed.lines.reduce(0) { $0 + $1.quantity }
        let currency = placed.lines.lazy.compactMap(\.currency).first { !$0.isEmpty }
        let sum = ShopPriceFormat.text(placed.lines.reduce(0) { $0 + $1.price * Double($1.quantity) }, currency: currency)
        return PersonalizationOrder(
            id: placed.id,
            number: number(of: placed.id),
            statusText: "Placed on \(day(placed.date, timeZone: timeZone))",
            delivery: delivery,
            status: .info,
            finished: false,
            items: placed.lines.map {
                PersonalizationOrderItem(id: $0.id, name: $0.name, price: $0.priceText, imageUrl: $0.imageUrl, quantity: $0.quantity)
            },
            totals: PersonalizationOrderTotals(
                title: units == 1 ? "1 item" : "\(units) items",
                rows: [
                    .init(label: "Subtotal", value: sum),
                    .init(label: "Delivery", value: "Free", note: "\(delivery):", tone: .success)
                ],
                total: .init(label: "To pay", value: sum)
            )
        )
    }

    /// "Repeat": every line of the order goes into the cart with its quantity — the line as it was
    /// bought when the order is the device's, otherwise the item's texts with the price read back
    /// from its text (an item whose price has no number is skipped).
    static func repeatOrder(_ order: PersonalizationOrder, into cart: ShopCartStore, history: ShopOrderHistory = ShopOrders.history) {
        let placed = history.order(id: order.id)
        for item in order.items {
            let product = placed?.lines.first { $0.id == item.id }.map(\.cartProduct) ?? ShopCartProduct(orderItem: item)
            guard let product else {
                print("[demo shop] the price of \(item.id) has no number: not repeated")
                continue
            }
            cart.add(product, quantity: item.quantity)
        }
    }

    /// The order's number on the screens: the last 6 characters of the id.
    static func number(of id: String) -> String {
        String(id.suffix(6))
    }

    /// "December 17".
    static func day(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "MMMM d"
        return formatter.string(from: date)
    }
}

extension ShopCartLine {
    /// The line as the cart takes it again.
    var cartProduct: ShopCartProduct {
        ShopCartProduct(
            id: id, name: name, imageUrl: imageUrl, price: price, priceText: priceText,
            oldPrice: oldPrice, oldPriceText: oldPriceText, currency: currency
        )
    }
}

extension ShopCartProduct {
    /// An order's item without its cart line: its texts and the price read back from its text.
    init?(orderItem item: PersonalizationOrderItem) {
        guard !item.id.isEmpty, let parsed = ShopPriceFormat.parse(item.price) else { return nil }
        self.init(
            id: item.id, name: item.name ?? "", imageUrl: item.imageUrl, price: parsed.number,
            priceText: item.price, oldPrice: nil, oldPriceText: nil, currency: parsed.currency
        )
    }
}
