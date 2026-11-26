import XCTest
import REES46

/// The demo shop's cart and favorites (`ShopCartStore`, `ShopFavoritesStore`, compiled into this
/// target as well): the lines and their sums, the storage, the events each change sends, the
/// purchase and the restore from the server. Fakes only: no SDK, no server.
final class ShopCartStoreTests: XCTestCase {

    private var defaults: UserDefaults!
    private var events: FakeEvents!
    private let suite = "ShopCartStoreTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        events = FakeEvents()
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = nil
        events = nil
        super.tearDown()
    }

    private func store() -> ShopCartStore {
        ShopCartStore(defaults: defaults, events: events)
    }

    private func product(_ id: String, price: Double, old: Double? = nil) -> ShopCartProduct {
        ShopCartProduct(
            id: id, name: "Product \(id)", imageUrl: "https://example.com/\(id).jpg",
            price: price, priceText: ShopPriceFormat.text(price, currency: "₽"),
            oldPrice: old, oldPriceText: old.map { ShopPriceFormat.text($0, currency: "₽") }, currency: "₽"
        )
    }

    // MARK: - Lines

    func testANewProductIsANewSelectedLineOfOneAndTheSameProductAddsOne() {
        let cart = store()
        cart.add(product("1", price: 100))
        XCTAssertEqual(cart.lines.map(\.quantity), [1])
        XCTAssertEqual(cart.lines.first?.selected, true)
        XCTAssertEqual(cart.lines.first?.priceText, "100\u{00A0}₽")
        XCTAssertEqual(cart.lines.first?.imageUrl, "https://example.com/1.jpg")
        cart.add(product("1", price: 100))
        cart.add(product("2", price: 50))
        XCTAssertEqual(cart.lines.map(\.id), ["1", "2"])
        XCTAssertEqual(cart.lines.map(\.quantity), [2, 1])
        XCTAssertEqual(cart.totalUnits, 3)
    }

    func testTheQuantityIsOneOrMore() {
        let cart = store()
        cart.add(product("1", price: 100))
        cart.setQuantity(5, of: "1")
        XCTAssertEqual(cart.lines.first?.quantity, 5)
        cart.setQuantity(0, of: "1")
        XCTAssertEqual(cart.lines.first?.quantity, 1)
        cart.setQuantity(3, of: "missing")
        XCTAssertEqual(cart.totalUnits, 1)
    }

    func testRemovingOneLineAndTheSelectedLines() {
        let cart = store()
        for id in ["1", "2", "3"] { cart.add(product(id, price: 10)) }
        cart.remove("2")
        XCTAssertEqual(cart.lines.map(\.id), ["1", "3"])
        cart.setSelected(false, of: "3")
        cart.removeSelected()
        XCTAssertEqual(cart.lines.map(\.id), ["3"])
        cart.removeSelected()
        XCTAssertEqual(cart.lines.map(\.id), ["3"], "nothing selected — nothing goes")
    }

    func testSelectAllIsCheckedSomeOrNoneAndItsTapSelectsAllUnlessAllAre() {
        let cart = store()
        XCTAssertEqual(cart.selection, .none)
        for id in ["1", "2"] { cart.add(product(id, price: 10)) }
        XCTAssertEqual(cart.selection, .all)
        cart.toggleSelectAll()
        XCTAssertEqual(cart.selection, .none)
        XCTAssertEqual(cart.lines.map(\.selected), [false, false])
        cart.setSelected(true, of: "2")
        XCTAssertEqual(cart.selection, .some)
        cart.toggleSelectAll()
        XCTAssertEqual(cart.selection, .all)
    }

    // MARK: - Sums

    func testTheTotalsCountTheSelectedLinesOnly() {
        let cart = store()
        cart.add(product("1", price: 100, old: 150))
        cart.add(product("2", price: 30))
        cart.add(product("3", price: 1000, old: 1200))
        cart.setQuantity(2, of: "1")
        cart.setQuantity(3, of: "2")
        cart.setSelected(false, of: "3")
        XCTAssertEqual(cart.selectedUnits, 5)
        XCTAssertEqual(cart.totalUnits, 6, "the header counts every line")
        XCTAssertEqual(cart.total, 2 * 100 + 3 * 30)
        XCTAssertEqual(cart.oldTotal, 2 * 150 + 3 * 30)
        cart.setSelected(false, of: "1")
        XCTAssertNil(cart.oldTotal, "no old price — no old total")
        XCTAssertEqual(cart.currency, "₽")
    }

    /// One rule on the four demos: thousands with a non-breaking space, whole numbers without
    /// decimals and others with exactly two after ".", a non-breaking space before the currency.
    func testSumsAreGroupedWithNonBreakingSpacesAndTwoDecimalsWhenNotWhole() {
        let nbsp = "\u{00A0}"
        XCTAssertEqual(ShopPriceFormat.text(203_960, currency: "₽"), "203\(nbsp)960\(nbsp)₽")
        XCTAssertEqual(ShopPriceFormat.text(1_190_900, currency: "₽"), "1\(nbsp)190\(nbsp)900\(nbsp)₽")
        XCTAssertEqual(ShopPriceFormat.text(99.5, currency: "$"), "99.50\(nbsp)$")
        XCTAssertEqual(ShopPriceFormat.text(1234.567, currency: "$"), "1\(nbsp)234.57\(nbsp)$")
        XCTAssertEqual(ShopPriceFormat.text(99_990.0, currency: "₽"), "99\(nbsp)990\(nbsp)₽")
        XCTAssertEqual(ShopPriceFormat.text(12, currency: nil), "12")
        XCTAssertEqual(ShopPriceFormat.text(0, currency: ""), "0")
    }

    /// The old price shows whenever it is above the price; without `oldprice_formatted` (as
    /// `products/get` sends it) its text is the number in the shop's format.
    func testTheOldPriceShowsWithoutItsFormattedText() {
        XCTAssertEqual(ShopPriceFormat.oldPriceText(99_990, formatted: nil, price: 69_990, currency: "₽"), "99\u{00A0}990\u{00A0}₽")
        XCTAssertEqual(ShopPriceFormat.oldPriceText(99_990, formatted: "99 990 ₽", price: 69_990, currency: "₽"), "99 990 ₽")
        XCTAssertNil(ShopPriceFormat.oldPriceText(69_990, formatted: "69 990 ₽", price: 69_990, currency: "₽"))
        XCTAssertNil(ShopPriceFormat.oldPriceText(0, formatted: nil, price: 69_990, currency: "₽"))
        XCTAssertNil(ShopPriceFormat.oldPriceText(nil, formatted: "1 ₽", price: 69_990, currency: "₽"))
    }

    /// A recommender product that does not load goes in as its card: the texts as shown, the
    /// numbers read from them.
    func testACardWithoutItsProductIsALineOfItsTexts() {
        let card = PersonalizationProduct(
            id: "284730", name: "AirPods 4", price: "69 990 ₽", imageUrl: "https://example.com/a.jpg", oldPrice: "99 990 ₽"
        )
        let line = ShopCartProduct(card: card)
        XCTAssertEqual(line, ShopCartProduct(
            id: "284730", name: "AirPods 4", imageUrl: "https://example.com/a.jpg",
            price: 69_990, priceText: "69 990 ₽", oldPrice: 99_990, oldPriceText: "99 990 ₽", currency: "₽"
        ))
        let cart = store()
        cart.add(line)
        XCTAssertEqual(cart.oldTotal, 99_990)
        XCTAssertNil(ShopCartProduct(card: PersonalizationProduct(id: "1", name: "A", price: "10 ₽", oldPrice: "5 ₽")).oldPriceText)
    }

    /// A card's price text as the fallback of a recommender product: the number and the currency.
    func testThePriceOfACardTextIsReadBack() {
        XCTAssertEqual(ShopPriceFormat.number(in: "69 990 ₽"), 69_990)
        XCTAssertEqual(ShopPriceFormat.number(in: "69\u{00A0}990\u{00A0}₽"), 69_990)
        XCTAssertEqual(ShopPriceFormat.number(in: "1 299,99 ₽"), 1299.99)
        XCTAssertEqual(ShopPriceFormat.number(in: "$1,299.5"), 1299.5)
        XCTAssertEqual(ShopPriceFormat.number(in: "1.234.567 €"), 1_234_567)
        XCTAssertEqual(ShopPriceFormat.number(in: "99990.0"), 99_990)
        XCTAssertNil(ShopPriceFormat.number(in: "Free"))
        XCTAssertEqual(ShopPriceFormat.currency(in: "69 990 ₽"), "₽")
        XCTAssertEqual(ShopPriceFormat.currency(in: "$1,299.5"), "$")
        XCTAssertNil(ShopPriceFormat.currency(in: "1 000"))
    }

    // MARK: - Storage

    func testTheCartSurvivesALaunchAndACorruptValueIsAnEmptyCart() {
        let cart = store()
        cart.add(product("1", price: 100, old: 120))
        cart.add(product("2", price: 50))
        cart.setSelected(false, of: "2")
        cart.setQuantity(4, of: "1")
        XCTAssertEqual(store().lines, cart.lines)

        defaults.set(Data("not json".utf8), forKey: ShopCartStore.key)
        XCTAssertEqual(store().lines, [])
        defaults.set("a string", forKey: ShopCartStore.key)
        XCTAssertEqual(store().lines, [])
    }

    func testTheFavoritesSurviveALaunchAndSendTheirEvents() {
        let favorites = ShopFavoritesStore(defaults: defaults, events: events)
        favorites.set(true, for: "1")
        favorites.set(true, for: "1")
        favorites.set(true, for: "2")
        favorites.set(false, for: "2")
        XCTAssertEqual(ShopFavoritesStore(defaults: defaults, events: events).ids, ["1"])
        XCTAssertEqual(events.log, ["wish 1", "wish 2", "remove_wish 2"])
        defaults.set(Data("{".utf8), forKey: ShopFavoritesStore.key)
        XCTAssertEqual(ShopFavoritesStore(defaults: defaults, events: events).ids, [])
    }

    // MARK: - Events

    func testEachChangeSendsItsCartEvent() {
        let cart = store()
        cart.add(product("1", price: 100))
        cart.add(product("2", price: 50))
        cart.add(product("1", price: 100))
        cart.setQuantity(5, of: "2")
        cart.setSelected(false, of: "2")
        cart.toggleSelectAll()
        cart.remove("1")
        cart.removeSelected()
        XCTAssertEqual(events.log, [
            "cart 1 x1 @100",
            "cart 2 x1 @50",
            "sync 1 x2 @100, 2 x1 @50",
            "sync 1 x2 @100, 2 x5 @50",
            "remove 1",
            "sync "
        ], "selection sends nothing; the last removal leaves an empty cart")
    }

    // MARK: - Purchase

    func testThePurchaseSendsTheOrderThenTheRemainingCart() throws {
        let cart = store()
        cart.add(product("1", price: 100))
        cart.add(product("2", price: 50))
        cart.add(product("3", price: 7))
        cart.setQuantity(2, of: "1")
        events.log = []
        let date = Date(timeIntervalSince1970: 1_790_000_000.123)
        let orderId = cart.purchase(["1", "3"], at: date)
        XCTAssertEqual(orderId, "demo-1790000000123")
        let order = try XCTUnwrap(events.orders.first)
        XCTAssertEqual(order.orderId, "demo-1790000000123")
        XCTAssertEqual(order.orderPrice, 207)
        XCTAssertEqual(order.items.map(\.id), ["1", "3"])
        XCTAssertEqual(order.items.map(\.amount), [2, 1])
        XCTAssertEqual(order.items.map(\.price), [100, 7])
        XCTAssertEqual(cart.lines.map(\.id), ["2"])
        XCTAssertEqual(events.log, ["purchase demo-1790000000123", "sync 2 x1 @50"])

        events.log = []
        cart.purchase(["2"], at: date)
        XCTAssertEqual(events.log.last, "sync ", "nothing left — an empty cart")
        XCTAssertNil(cart.purchase(["2"]), "nothing to buy")
    }

    // MARK: - Restore

    func testAnEmptyCartIsRestoredFromTheServerWithoutEvents() {
        let remote = FakeRemote()
        remote.items = .success([(id: "1", quantity: 3), (id: "2", quantity: 1), (id: "3", quantity: 2), (id: "4", quantity: 1)])
        remote.products = ["1": product("1", price: 100), "3": product("3", price: 30), "4": nil]
        remote.failing = ["4"]
        let cart = store()
        let done = expectation(description: "restored")
        cart.restoreIfEmpty(from: remote) { done.fulfill() }
        wait(for: [done], timeout: 2)
        XCTAssertEqual(cart.lines.map(\.id), ["1", "3"], "a missing product and a failed call are skipped")
        XCTAssertEqual(cart.lines.map(\.quantity), [3, 2])
        XCTAssertTrue(cart.lines.allSatisfy(\.selected))
        XCTAssertEqual(events.log, [])
        XCTAssertEqual(store().lines.map(\.id), ["1", "3"], "and stored")

        cart.remove("1")
        cart.remove("3")
        let again = expectation(description: "once per launch")
        cart.restoreIfEmpty(from: remote) { again.fulfill() }
        wait(for: [again], timeout: 2)
        XCTAssertEqual(cart.lines, [])
        XCTAssertEqual(remote.cartCalls, 1)
    }

    func testAStoredCartIsNotRestoredAndAFailureChangesNothing() {
        let remote = FakeRemote()
        remote.items = .success([(id: "9", quantity: 1)])
        remote.products = ["9": product("9", price: 9)]
        let cart = store()
        cart.add(product("1", price: 1))
        let kept = expectation(description: "kept")
        cart.restoreIfEmpty(from: remote) { kept.fulfill() }
        wait(for: [kept], timeout: 2)
        XCTAssertEqual(cart.lines.map(\.id), ["1"])
        XCTAssertEqual(remote.cartCalls, 0)

        let failing = FakeRemote()
        failing.items = .failure(NSError(domain: "test", code: 1))
        let empty = ShopCartStore(defaults: UserDefaults(suiteName: suite + ".empty")!, events: events)
        let failed = expectation(description: "failed")
        empty.restoreIfEmpty(from: failing) { failed.fulfill() }
        wait(for: [failed], timeout: 2)
        XCTAssertEqual(empty.lines, [])
        UserDefaults().removePersistentDomain(forName: suite + ".empty")
    }

    func testAProductAddedWhileTheCartIsRestoredWins() {
        let remote = FakeRemote()
        remote.items = .success([(id: "9", quantity: 1)])
        remote.products = ["9": product("9", price: 9)]
        remote.deferProducts = true
        let cart = store()
        let done = expectation(description: "restored")
        cart.restoreIfEmpty(from: remote) { done.fulfill() }
        cart.add(product("1", price: 1))
        remote.release()
        wait(for: [done], timeout: 2)
        XCTAssertEqual(cart.lines.map(\.id), ["1"])
    }
}

// MARK: - Fakes

private final class FakeEvents: ShopCartEvents {
    var log: [String] = []
    var orders: [PurchaseTrackingRequest] = []

    private func text(_ item: TrackingItem) -> String {
        "\(item.id) x\(item.quantity) @\(item.price.map { String(format: "%g", $0) } ?? "-")"
    }

    func addToCart(_ item: TrackingItem) { log.append("cart " + text(item)) }
    func syncCart(_ items: [TrackingItem]) { log.append("sync " + items.map(text).joined(separator: ", ")) }
    func removeFromCart(_ id: String) { log.append("remove \(id)") }
    func purchase(_ request: PurchaseTrackingRequest) {
        orders.append(request)
        log.append("purchase \(request.orderId)")
    }
    func addToFavorites(_ id: String) { log.append("wish \(id)") }
    func removeFromFavorites(_ id: String) { log.append("remove_wish \(id)") }
}

private final class FakeRemote: ShopCartRemote {
    var items: Result<[(id: String, quantity: Int)], Error> = .success([])
    var products: [String: ShopCartProduct?] = [:]
    var failing: Set<String> = []
    var deferProducts = false
    var cartCalls = 0
    private var pending: [() -> Void] = []

    func cart(_ done: @escaping (Result<[(id: String, quantity: Int)], Error>) -> Void) {
        cartCalls += 1
        let items = self.items
        // From another queue, the way the SDK may answer.
        DispatchQueue.global().async { done(items) }
    }

    func product(_ id: String, _ done: @escaping (ShopCartProduct?) -> Void) {
        let answer = failing.contains(id) ? nil : (products[id] ?? nil)
        let call = { DispatchQueue.global().async { done(answer) } }
        if deferProducts { pending.append(call) } else { call() }
    }

    func release() {
        // The product calls are made once the cart has answered.
        let deadline = Date().addingTimeInterval(1)
        while pending.isEmpty, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        pending.forEach { $0() }
        pending = []
    }
}
