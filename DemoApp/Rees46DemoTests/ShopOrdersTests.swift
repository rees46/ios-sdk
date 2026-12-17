import XCTest
import REES46

/// The demo shop's orders (`ShopOrders.swift`, compiled into this target as well): the device's
/// history of the orders its cart placed — kept, read back and cleared — the purchase that records
/// one, a placed order as the kit's order, and "Repeat" that puts its lines back into the cart.
/// Fakes only: no SDK, no server.
final class ShopOrdersTests: XCTestCase {

    private let suite = "ShopOrdersTests"
    private var defaults: UserDefaults!
    private var events: OrderEvents!
    private let utc = TimeZone(identifier: "UTC") ?? .current
    /// 2026-12-17 10:00:00 UTC.
    private let date = Date(timeIntervalSince1970: 1_797_501_600)

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        events = OrderEvents()
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = nil
        events = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func line(_ id: String, price: Double, quantity: Int = 1) -> ShopCartLine {
        ShopCartLine(
            id: id, name: "Product \(id)", imageUrl: "https://example.com/\(id).jpg", price: price,
            priceText: ShopPriceFormat.text(price, currency: "₽"), oldPrice: nil, oldPriceText: nil, currency: "₽",
            quantity: quantity, selected: true
        )
    }

    private func product(_ id: String, price: Double) -> ShopCartProduct {
        line(id, price: price).cartProduct
    }

    private func placed(_ id: String, _ lines: [ShopCartLine], at date: Date? = nil) -> ShopPlacedOrder {
        ShopPlacedOrder(id: id, date: date ?? self.date, lines: lines)
    }

    // MARK: - The history

    func testAnOrderIsKeptBetweenLaunchesNewestFirst() {
        let history = ShopOrderHistory(defaults: defaults)
        XCTAssertTrue(history.orders.isEmpty)
        history.add(placed("demo-1", [line("1", price: 100)]))
        history.add(placed("demo-2", [line("2", price: 50, quantity: 3)]))
        XCTAssertEqual(history.orders.map(\.id), ["demo-2", "demo-1"])

        let relaunched = ShopOrderHistory(defaults: defaults)
        XCTAssertEqual(relaunched.orders, history.orders)
        XCTAssertEqual(relaunched.order(id: "demo-2")?.lines.first?.quantity, 3)
        XCTAssertNil(relaunched.order(id: "missing"))
    }

    func testTheSameIdReplacesTheOrderAndAnEmptyIdIsNone() {
        let history = ShopOrderHistory(defaults: defaults)
        history.add(placed("demo-1", [line("1", price: 100)]))
        history.add(placed("demo-2", [line("2", price: 100)]))
        history.add(placed("demo-1", [line("3", price: 100)]))
        history.add(placed("", [line("4", price: 100)]))
        XCTAssertEqual(history.orders.map(\.id), ["demo-1", "demo-2"])
        XCTAssertEqual(history.order(id: "demo-1")?.lines.map(\.id), ["3"])
    }

    func testClearTakesEveryOrderAway() {
        let history = ShopOrderHistory(defaults: defaults)
        history.add(placed("demo-1", [line("1", price: 100)]))
        history.clear()
        XCTAssertTrue(history.orders.isEmpty)
        XCTAssertNil(defaults.object(forKey: ShopOrderHistory.key))
        XCTAssertTrue(ShopOrderHistory(defaults: defaults).orders.isEmpty)
    }

    func testTheHistoryIsAJsonStringInTheDefaults() throws {
        let history = ShopOrderHistory(defaults: defaults)
        history.add(placed("demo-1", [line("1", price: 100)]))
        let json = try XCTUnwrap(defaults.string(forKey: ShopOrderHistory.key))
        let list = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
        XCTAssertEqual(list.first?["id"] as? String, "demo-1")
    }

    func testAValueThatDoesNotReadStartsAnEmptyHistory() {
        defaults.set("not json", forKey: ShopOrderHistory.key)
        XCTAssertTrue(ShopOrderHistory(defaults: defaults).orders.isEmpty)
        XCTAssertNil(defaults.object(forKey: ShopOrderHistory.key), "the broken value goes")

        defaults.set(42, forKey: ShopOrderHistory.key)
        XCTAssertTrue(ShopOrderHistory(defaults: defaults).orders.isEmpty)
    }

    func testAnOrderThatDoesNotReadIsDroppedAndTheOthersStay() throws {
        let good = try JSONEncoder().encode([placed("demo-1", [line("1", price: 100)])])
        var list = try XCTUnwrap(JSONSerialization.jsonObject(with: good) as? [Any])
        list.append(["id": "demo-2"])
        list.append("text")
        list.append(list[0])
        let data = try JSONSerialization.data(withJSONObject: list)
        defaults.set(String(data: data, encoding: .utf8), forKey: ShopOrderHistory.key)

        let history = ShopOrderHistory(defaults: defaults)
        XCTAssertEqual(history.orders.map(\.id), ["demo-1"], "one order per id")
    }

    // MARK: - The purchase records the order

    func testAPurchaseRecordsTheBoughtLines() throws {
        let history = ShopOrderHistory(defaults: defaults)
        let cart = ShopCartStore(defaults: defaults, events: events, history: history)
        cart.add(product("1", price: 100), quantity: 2)
        cart.add(product("2", price: 50))
        cart.add(product("3", price: 10))

        let orderId = try XCTUnwrap(cart.purchase(["1", "3"], at: date))
        XCTAssertEqual(orderId, "demo-1797501600000")
        let order = try XCTUnwrap(history.order(id: orderId))
        XCTAssertEqual(order.date, date)
        XCTAssertEqual(order.lines.map(\.id), ["1", "3"])
        XCTAssertEqual(order.lines.map(\.quantity), [2, 1])
        XCTAssertEqual(order.lines.first?.priceText, "100\u{00A0}₽")
        XCTAssertEqual(cart.lines.map(\.id), ["2"], "the bought lines leave the cart")

        XCTAssertNil(cart.purchase(["missing"]))
        XCTAssertEqual(history.orders.count, 1, "no order for nothing bought")
    }

    func testTheOrderIsInTheHistoryWhenTheOrderScreenComesIn() {
        let history = ShopOrderHistory(defaults: defaults)
        let cart = ShopCartStore(defaults: defaults, events: events, history: history)
        cart.add(product("1", price: 100))
        var keptWhenNavigating: [String] = []
        cart.purchase(["1"], at: date) { keptWhenNavigating = history.orders.map(\.id) }
        XCTAssertEqual(keptWhenNavigating, ["demo-1797501600000"])
    }

    func testACartWithoutAHistoryRecordsNothing() {
        let cart = ShopCartStore(defaults: defaults, events: events)
        cart.add(product("1", price: 100))
        XCTAssertNotNil(cart.purchase(["1"], at: date))
        XCTAssertTrue(ShopOrderHistory(defaults: defaults).orders.isEmpty)
    }

    func testAddingSeveralSendsOneEventWithTheQuantity() {
        let cart = ShopCartStore(defaults: defaults, events: events)
        cart.add(product("1", price: 100), quantity: 3)
        cart.add(product("1", price: 100), quantity: 2)
        cart.add(product("2", price: 10), quantity: 5_000)
        cart.add(product("3", price: 10), quantity: 0)
        XCTAssertEqual(cart.lines.map(\.quantity), [5, 999])
        XCTAssertEqual(events.log, ["cart 1 x3", "sync 1 x5", "cart 2 x999"])
    }

    // MARK: - A placed order as the kit's order

    func testAPlacedOrderAsTheKitShowsIt() {
        let order = ShopOrders.order(placed("demo-1797501600000", [line("1", price: 1_500, quantity: 2), line("2", price: 350)]), timeZone: utc)
        XCTAssertEqual(order.id, "demo-1797501600000")
        XCTAssertEqual(order.number, "600000", "the last 6 characters of the id, as on every demo")
        XCTAssertEqual(order.statusText, "Placed on December 17")
        XCTAssertEqual(order.delivery, "Courier")
        XCTAssertEqual(order.status, .info)
        XCTAssertFalse(order.finished)
        XCTAssertNil(order.actionText, "no \"Rate products\" in the demo")
        XCTAssertEqual(order.items, [
            PersonalizationOrderItem(id: "1", name: "Product 1", price: "1\u{00A0}500\u{00A0}₽", imageUrl: "https://example.com/1.jpg", quantity: 2),
            PersonalizationOrderItem(id: "2", name: "Product 2", price: "350\u{00A0}₽", imageUrl: "https://example.com/2.jpg", quantity: 1)
        ])
        XCTAssertEqual(order.totals, PersonalizationOrderTotals(
            title: "3 items",
            rows: [
                .init(label: "Subtotal", value: "3\u{00A0}350\u{00A0}₽"),
                .init(label: "Delivery", value: "Free", note: "Courier:", tone: .success)
            ],
            total: .init(label: "To pay", value: "3\u{00A0}350\u{00A0}₽")
        ))
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order), "Order #600000")
    }

    func testOneUnitIsOneItem() {
        let order = ShopOrders.order(placed("demo-1", [line("1", price: 10)]), timeZone: utc)
        XCTAssertEqual(order.totals?.title, "1 item")
    }

    func testTheLoaderGivesTheHistoryNewestFirst() {
        let history = ShopOrderHistory(defaults: defaults)
        history.add(placed("demo-1", [line("1", price: 10)]))
        history.add(placed("demo-2", [line("2", price: 10)]))
        let expectation = expectation(description: "loaded")
        _Concurrency.Task { @MainActor in
            XCTAssertEqual(ShopOrders.load(history).map(\.id), ["demo-2", "demo-1"])
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    func testTheNumberIsTheLastSixCharactersOfTheId() {
        XCTAssertEqual(ShopOrders.number(of: "demo-1797522999614"), "999614")
        XCTAssertEqual(ShopOrders.number(of: "42"), "42", "a short id is the whole number")
    }

    func testTheDayIsInEnglish() {
        XCTAssertEqual(ShopOrders.day(date, timeZone: utc), "December 17")
        XCTAssertEqual(ShopOrders.day(Date(timeIntervalSince1970: 0), timeZone: utc), "January 1")
    }

    // MARK: - Repeat

    func testRepeatPutsTheLinesIntoTheCartWithTheirQuantities() {
        let history = ShopOrderHistory(defaults: defaults)
        let placedOrder = placed("demo-1", [line("1", price: 1_500, quantity: 2), line("2", price: 350)])
        history.add(placedOrder)
        let cart = ShopCartStore(defaults: defaults, events: events)
        cart.add(product("2", price: 350))
        events.log = []

        ShopOrders.repeatOrder(ShopOrders.order(placedOrder, timeZone: utc), into: cart, history: history)
        XCTAssertEqual(cart.lines.map(\.id), ["2", "1"])
        XCTAssertEqual(cart.lines.map(\.quantity), [2, 2], "a line already in the cart gets more")
        XCTAssertEqual(cart.lines.last, line("1", price: 1_500, quantity: 2), "the line as it was bought")
        XCTAssertEqual(events.log, ["cart 1 x2", "sync 2 x2, 1 x2"])
    }

    func testRepeatOfAnOrderNotInTheHistoryReadsThePricesBack() {
        let history = ShopOrderHistory(defaults: defaults)
        let cart = ShopCartStore(defaults: defaults, events: events)
        let order = PersonalizationOrder(id: "elsewhere", statusText: "Received", items: [
            PersonalizationOrderItem(id: "1", name: "Jacket", price: "1 500 ₽", imageUrl: "https://example.com/1.jpg", quantity: 3),
            PersonalizationOrderItem(id: "2", name: "Gift", price: "free")
        ])
        ShopOrders.repeatOrder(order, into: cart, history: history)
        XCTAssertEqual(cart.lines.map(\.id), ["1"], "an item whose price has no number stays out")
        XCTAssertEqual(cart.lines.first?.quantity, 3)
        XCTAssertEqual(cart.lines.first?.price, 1_500)
        XCTAssertEqual(cart.lines.first?.priceText, "1 500 ₽")
        XCTAssertEqual(cart.lines.first?.currency, "₽")
        XCTAssertEqual(cart.lines.first?.name, "Jacket")
    }
}

// MARK: - Fakes

private final class OrderEvents: ShopCartEvents {
    var log: [String] = []

    private func text(_ item: TrackingItem) -> String {
        "\(item.id) x\(item.quantity)"
    }

    func addToCart(_ item: TrackingItem, source: TrackingSource?) { log.append("cart " + text(item)) }
    func syncCart(_ items: [TrackingItem]) { log.append("sync " + items.map(text).joined(separator: ", ")) }
    func removeFromCart(_ id: String) { log.append("remove \(id)") }
    func purchase(_ request: PurchaseTrackingRequest) { log.append("purchase \(request.orderId)") }
}
