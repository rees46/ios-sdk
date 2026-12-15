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

extension ShopCartProduct {

    /// The line of a kit card when its product does not load: the card's texts as shown and the
    /// numbers read back from them. `nil` when the price text has no number.
    init?(card product: PersonalizationProduct) {
        guard let parsed = ShopPriceFormat.parse(product.price) else { return nil }
        let oldPrice = product.oldPrice.flatMap(ShopPriceFormat.parse)?.number
        let shownOld = oldPrice.flatMap { $0 > parsed.number ? $0 : nil }
        self.init(
            id: product.id,
            name: product.name,
            imageUrl: product.imageUrl,
            price: parsed.number,
            priceText: product.price,
            oldPrice: shownOld,
            oldPriceText: shownOld == nil ? nil : product.oldPrice,
            currency: parsed.currency
        )
    }
}

/// The events of the cart and of the favorites. In the app — the SDK's public tracking calls
/// (`ShopSDKEvents`), in the tests — a fake that records them.
protocol ShopCartEvents: AnyObject {
    /// `source` — the block the tap came from, when the add started there.
    func addToCart(_ item: TrackingItem, source: TrackingSource?)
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

/// The demo shop's cart: the lines, their selection and quantities, kept in `UserDefaults` as a
/// JSON string between launches. Every change is posted as `didChange` — the header's counter and
/// the cart screen follow it on every screen — and sends its cart event:
/// - a new line — `addToCart` with quantity 1 and the price;
/// - one more of a line, a new quantity — `syncCart` with all the lines;
/// - the trash of one line — `removeFromCart`;
/// - removing the selected lines, a purchase — `syncCart` with what is left, `[]` when nothing.
///
/// One line per id, never an empty id, quantities from 1 to 999 — whatever comes from the server
/// or from the storage. Used on the main thread only.
final class ShopCartStore {

    static let key = "demo_shop_cart"
    static let didChange = Notification.Name("ShopCartStore.didChange")
    /// The largest quantity of a line: the sums never overflow.
    static let maxQuantity = 999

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

    static func clamped(_ quantity: Int) -> Int {
        min(max(quantity, 1), maxQuantity)
    }

    // MARK: - Changes

    /// Adds one of the product: a new line, selected, or one more of the line it already has. A
    /// product without an id is not added.
    func add(_ product: ShopCartProduct, source: TrackingSource? = nil) {
        guard !product.id.isEmpty else { return }
        if let index = lines.firstIndex(where: { $0.id == product.id }) {
            lines[index].quantity = Self.clamped(lines[index].quantity + 1)
            changed()
            events.syncCart(trackingItems(lines))
        } else {
            lines.append(Self.line(product, quantity: 1))
            changed()
            events.addToCart(TrackingItem(id: product.id, quantity: 1, price: product.price), source: source)
        }
    }

    /// A new quantity of the line, from 1 to 999.
    func setQuantity(_ quantity: Int, of id: String) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        let quantity = Self.clamped(quantity)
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
    /// and their sum rounded to cents; then `navigate` — the screen of the order comes in while the
    /// lines are still there — and only then the lines leave the cart and `syncCart` sends what is
    /// left. Returns the order id, `nil` when none of the lines is in the cart.
    @discardableResult
    func purchase(_ ids: [String], at date: Date = Date(), navigate: (() -> Void)? = nil) -> String? {
        let bought = lines.filter { ids.contains($0.id) }
        guard !bought.isEmpty else { return nil }
        let orderId = "demo-\(Int64((date.timeIntervalSince1970 * 1000).rounded()))"
        events.purchase(PurchaseTrackingRequest(
            orderId: orderId,
            orderPrice: (Self.sum(bought) * 100).rounded() / 100,
            items: bought.map { PurchaseItemRequest(id: $0.id, amount: $0.quantity, price: $0.price) }
        ))
        navigate?()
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

    private static func line(_ product: ShopCartProduct, quantity: Int, selected: Bool = true) -> ShopCartLine {
        ShopCartLine(
            id: product.id, name: product.name, imageUrl: product.imageUrl,
            price: product.price, priceText: product.priceText,
            oldPrice: product.oldPrice, oldPriceText: product.oldPriceText,
            currency: product.currency, quantity: clamped(quantity), selected: selected
        )
    }

    /// One line per id, the quantities of the same id summed; no empty ids.
    private static func merged(_ lines: [ShopCartLine]) -> [ShopCartLine] {
        var result: [ShopCartLine] = []
        for line in lines where !line.id.isEmpty {
            if let index = result.firstIndex(where: { $0.id == line.id }) {
                result[index].quantity = clamped(result[index].quantity + line.quantity)
            } else {
                var line = line
                line.quantity = clamped(line.quantity)
                result.append(line)
            }
        }
        return result
    }

    // MARK: - Restore

    /// Once per launch: when the stored cart is empty, the lines of the server's cart with their
    /// products, asked in parallel; an item without a product or with a failed call is skipped, and
    /// the same id twice is one line with the quantities summed. The lines come selected, with the
    /// server's quantities, and send no events. A product added meanwhile keeps its own line; the
    /// server's others are appended after it. A failure is logged and changes nothing.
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
                case .success(let items):
                    var quantities: [(id: String, quantity: Int)] = []
                    for item in items where !item.id.isEmpty {
                        if let index = quantities.firstIndex(where: { $0.id == item.id }) {
                            quantities[index].quantity += max(1, item.quantity)
                        } else {
                            quantities.append((item.id, max(1, item.quantity)))
                        }
                    }
                    guard !quantities.isEmpty else { completion?(); return }
                    self.restore(quantities, from: remote, completion: completion)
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
                    if var product {
                        // The line keeps the cart's id, whatever id the product answers with.
                        product.id = item.id
                        found[index] = Self.line(product, quantity: item.quantity)
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { [weak self] in
            defer { completion?() }
            guard let self else { return }
            let restored = found.keys.sorted().compactMap { found[$0] }
                .filter { line in !self.lines.contains { $0.id == line.id } }
            guard !restored.isEmpty else { return }
            self.lines += restored
            self.changed()
        }
    }

    private static func onMain(_ body: @escaping () -> Void) {
        if Thread.isMainThread { body() } else { DispatchQueue.main.async(execute: body) }
    }

    // MARK: - Storage

    private func changed() {
        if let data = try? JSONEncoder().encode(lines), let json = String(data: data, encoding: .utf8) {
            defaults.set(json, forKey: Self.key)
        }
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    /// The stored lines. A value that is not a JSON list is dropped; so is each line that does not
    /// read; the rest are merged by id.
    private static func load(from defaults: UserDefaults) -> [ShopCartLine] {
        guard let value = defaults.object(forKey: key) else { return [] }
        let data: Data?
        switch value {
        case let text as String: data = text.data(using: .utf8)
        case let bytes as Data: data = bytes
        default: data = nil
        }
        guard let data, let list = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else {
            print("[demo shop] the stored cart does not read: it starts empty")
            defaults.removeObject(forKey: key)
            return []
        }
        let lines = list.compactMap { item -> ShopCartLine? in
            guard JSONSerialization.isValidJSONObject(item),
                  let itemData = try? JSONSerialization.data(withJSONObject: item),
                  let line = try? JSONDecoder().decode(ShopCartLine.self, from: itemData) else {
                print("[demo shop] a stored cart line does not read: it is dropped")
                return nil
            }
            return line
        }
        return merged(lines)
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
        let value = defaults.object(forKey: Self.key)
        let data = (value as? String)?.data(using: .utf8) ?? (value as? Data)
        if let data, let list = (try? JSONSerialization.jsonObject(with: data)) as? [Any] {
            ids = Set(list.compactMap { $0 as? String }.filter { !$0.isEmpty })
        } else {
            if value != nil {
                print("[demo shop] the stored favorites do not read: they start empty")
                defaults.removeObject(forKey: Self.key)
            }
            ids = []
        }
    }

    func contains(_ id: String) -> Bool { ids.contains(id) }

    func set(_ favorite: Bool, for id: String) {
        guard !id.isEmpty, ids.contains(id) != favorite else { return }
        if favorite { ids.insert(id) } else { ids.remove(id) }
        if let data = try? JSONEncoder().encode(ids.sorted()), let json = String(data: data, encoding: .utf8) {
            defaults.set(json, forKey: Self.key)
        }
        NotificationCenter.default.post(name: Self.didChange, object: self)
        if favorite { events.addToFavorites(id) } else { events.removeFromFavorites(id) }
    }
}

/// A quantity typed into a row's field: held while the field is edited and committed once, clamped,
/// when the editing ends — one cart event instead of one per keystroke. `+` and `−` outside the
/// editing go to the store at once.
final class ShopQuantityEditing {

    private(set) var editingId: String?
    private var typed: Int?

    /// The field of the line `id` took the focus.
    func began(_ id: String) {
        editingId = id
        typed = nil
    }

    /// A new quantity of the line `id`: held while its field is edited (`true`), otherwise the
    /// caller sends it at once (`false`).
    func hold(_ quantity: Int, of id: String) -> Bool {
        guard editingId == id else { return false }
        typed = quantity
        return true
    }

    /// The editing ended: the held quantity goes to the store.
    func ended(committingTo cart: ShopCartStore) {
        defer { editingId = nil; typed = nil }
        guard let id = editingId, let typed else { return }
        cart.setQuantity(typed, of: id)
    }
}

/// "Add to cart" of a recommender card asks for the product first: a repeat tap on the same product
/// while its answer is pending adds nothing.
final class ShopPendingAdds {

    private var ids: Set<String> = []

    /// `false` — the product is already on its way.
    func begin(_ id: String) -> Bool {
        ids.insert(id).inserted
    }

    func end(_ id: String) {
        ids.remove(id)
    }
}

/// The bottom of the cart's list: the bar hides while the keyboard is up, and the list keeps its
/// last row above whichever of the two covers it. The scroll adds the bottom safe area itself.
enum ShopCartLayout {

    static func barShown(selectedUnits: Int, keyboardUp: Bool) -> Bool {
        selectedUnits > 0 && !keyboardUp
    }

    /// The scroll's own bottom inset over its automatic safe-area one.
    static func listInset(barHeight: CGFloat, barShown: Bool, keyboardOverlap: CGFloat, safeArea: CGFloat) -> CGFloat {
        if keyboardOverlap > 0 { return max(0, keyboardOverlap - safeArea) }
        return barShown ? max(0, barHeight - safeArea) : 0
    }
}

/// The restore through the SDK's app methods, with the calls given as closures so the tests run it
/// on fakes. A product's answer is found, missing (no product, an empty id) or failed (an error),
/// each logged in its own way; the last two are skipped.
struct ShopCartRemoteAdapter<Product>: ShopCartRemote {

    enum Outcome {
        case found(Product), missing, failed(Error)
    }

    let cartItems: (@escaping (Result<[CartItem], SdkError>) -> Void) -> Void
    let productInfo: (String, @escaping (Result<Product, SdkError>) -> Void) -> Void
    let productId: (Product) -> String
    let cartProduct: (Product) -> ShopCartProduct

    static func outcome(_ result: Result<Product, SdkError>, id: (Product) -> String) -> Outcome {
        switch result {
        case .success(let product) where !id(product).isEmpty: return .found(product)
        case .success: return .missing
        case .failure(let error): return .failed(error)
        }
    }

    func cart(_ done: @escaping (Result<[(id: String, quantity: Int)], Error>) -> Void) {
        cartItems { result in
            done(result.map { items in items.map { (id: $0.productId, quantity: $0.quantity) } }.mapError { $0 })
        }
    }

    func product(_ id: String, _ done: @escaping (ShopCartProduct?) -> Void) {
        productInfo(id) { result in
            switch Self.outcome(result, id: productId) {
            case .found(let product):
                done(cartProduct(product))
            case .missing:
                print("[demo shop] the product \(id) of the server's cart is not in the shop: skipped")
                done(nil)
            case .failed(let error):
                print("[demo shop] the product \(id) of the server's cart did not load (\(error)): skipped")
                done(nil)
            }
        }
    }
}

/// Sums and prices without a formatted text, in one way on all four demos: thousands grouped with a
/// non-breaking space, a whole number without decimals and any other with exactly two after ".",
/// then a non-breaking space and the currency — "203 960 ₽".
enum ShopPriceFormat {

    static let space = "\u{00A0}"

    static func text(_ value: Double, currency: String?) -> String {
        let cents = (value * 100).rounded()
        let whole = cents.truncatingRemainder(dividingBy: 100) == 0
        let formatter = whole ? wholeFormatter : centsFormatter
        let number = formatter.string(from: NSNumber(value: whole ? cents / 100 : value)) ?? "\(value)"
        guard let currency, !currency.isEmpty else { return number }
        return number + space + currency
    }

    /// The old price's text, whenever the old price is above the price: `oldprice_formatted` when the
    /// answer has it, otherwise the number in this format. `products/get` sends `oldprice` alone, as a
    /// string, which the SDK reads as a number.
    static func oldPriceText(_ old: Double?, formatted: String?, price: Double, currency: String?) -> String? {
        guard let old, old > price else { return nil }
        if let formatted, !formatted.isEmpty { return formatted }
        return text(old, currency: currency)
    }

    /// The price of a card read back from its text, one algorithm on all four demos:
    /// - the number is the first run of digits joined by separators — spaces (also U+00A0, U+202F,
    ///   U+2009, U+2007), "," and "." between digits;
    /// - a "," or "." followed by exactly one or two digits at the end of the run is the decimal mark,
    ///   every other separator groups thousands;
    /// - the currency is the token right after the number, or else the one right before it: a symbol,
    ///   or letters with their own trailing dot ("руб.", "kr."); words such as "от" are not one.
    /// `nil` without digits or for a number that is not finite.
    static func parse(_ text: String) -> (number: Double, currency: String?)? {
        let chars = Array(text)
        guard let start = chars.firstIndex(where: isDigit) else { return nil }
        var end = start
        while end < chars.count {
            if isDigit(chars[end]) {
                end += 1
            } else if separators.contains(chars[end]), end + 1 < chars.count, isDigit(chars[end + 1]) {
                end += 1
            } else {
                break
            }
        }
        let run = Array(chars[start..<end])
        var decimalMark: Int?
        if let mark = run.lastIndex(where: { $0 == "," || $0 == "." }) {
            let after = run.count - mark - 1
            if (1...2).contains(after) { decimalMark = mark }
        }
        var digits = ""
        for (index, char) in run.enumerated() {
            if isDigit(char) {
                digits.append(char)
            } else if index == decimalMark {
                digits.append(".")
            }
        }
        guard let number = Double(digits), number.isFinite else { return nil }
        let currency = token(after: end, in: chars) ?? token(before: start, in: chars)
        return (number, currency)
    }

    private static let separators: Set<Character> = [" ", "\u{00A0}", "\u{202F}", "\u{2009}", "\u{2007}", ",", "."]

    private static func isDigit(_ char: Character) -> Bool {
        char.isASCII && char.isNumber
    }

    private static func isSpace(_ char: Character) -> Bool {
        char.isWhitespace || char == "\u{00A0}" || char == "\u{202F}" || char == "\u{2009}" || char == "\u{2007}"
    }

    private static func isSymbol(_ char: Character) -> Bool {
        !char.isLetter && !isDigit(char) && !isSpace(char) && char != "," && char != "."
    }

    /// The token that starts at `index` after spaces, when it is a currency.
    private static func token(after index: Int, in chars: [Character]) -> String? {
        var start = index
        while start < chars.count, isSpace(chars[start]) { start += 1 }
        guard start < chars.count else { return nil }
        var end = start
        if isSymbol(chars[start]) {
            while end < chars.count, isSymbol(chars[end]) { end += 1 }
            return String(chars[start..<end])
        }
        guard chars[start].isLetter else { return nil }
        while end < chars.count, chars[end].isLetter { end += 1 }
        guard end < chars.count, chars[end] == "." else { return nil }
        return String(chars[start...end])
    }

    /// The token that ends right before `index`, past spaces, when it is a currency.
    private static func token(before index: Int, in chars: [Character]) -> String? {
        var end = index
        while end > 0, isSpace(chars[end - 1]) { end -= 1 }
        guard end > 0 else { return nil }
        var start = end
        if isSymbol(chars[end - 1]) {
            while start > 0, isSymbol(chars[start - 1]) { start -= 1 }
            return String(chars[start..<end])
        }
        guard chars[end - 1] == ".", end - 1 > 0, chars[end - 2].isLetter else { return nil }
        start = end - 1
        while start > 0, chars[start - 1].isLetter { start -= 1 }
        return String(chars[start..<end])
    }

    private static func formatter(fraction: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSize = 3
        formatter.groupingSeparator = space
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = fraction
        formatter.maximumFractionDigits = fraction
        return formatter
    }

    private static let wholeFormatter = formatter(fraction: 0)
    private static let centsFormatter = formatter(fraction: 2)
}
