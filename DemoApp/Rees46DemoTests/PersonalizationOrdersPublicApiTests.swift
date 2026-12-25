import XCTest
import REES46

/// The account's orders as an app sees them. This file imports the SDK without `@testable`: it
/// compiles only while everything a host fills — the orders and their totals, the loader, the
/// handlers, the texts, the instance, the screens' codes and the totals component — stays public.
/// Nothing reaches a server.
final class PersonalizationOrdersPublicApiTests: XCTestCase {

    func testTheModelsWithEveryFieldAndTheirDefaults() {
        let item = PersonalizationOrderItem(id: "1", name: "Jacket", price: "500 ₽", imageUrl: "https://example.com/1.jpg", quantity: 2)
        let bare = PersonalizationOrderItem(id: "2", price: "1 ₽")
        XCTAssertNil(bare.name)
        XCTAssertNil(bare.imageUrl)
        XCTAssertEqual(bare.quantity, 1)

        let totals = PersonalizationOrderTotals(
            title: "2 items",
            rows: [PersonalizationOrderTotals.Row(label: "Delivery", value: "Free", note: "Courier:")],
            total: PersonalizationOrderTotals.Row(label: "To pay", value: "500 ₽")
        )
        XCTAssertNil(PersonalizationOrderTotals.Row(label: "Subtotal", value: "1 ₽").note)
        let tones: [PersonalizationOrderTotals.Tone] = [.neutral, .success, .warning, .danger]
        let toned = tones.map { PersonalizationOrderTotals.Row(label: "Discount", value: "−500 ₽", note: nil, tone: $0) }
        XCTAssertEqual(toned.map(\.tone), tones)
        XCTAssertEqual(PersonalizationOrderTotals.Row(label: "Subtotal", value: "1 ₽").tone, .neutral)
        let empty = PersonalizationOrderTotals()
        XCTAssertNil(empty.title)
        XCTAssertTrue(empty.rows.isEmpty)
        XCTAssertNil(empty.total)

        var order = PersonalizationOrder(
            id: "id-1", number: "345", statusText: "Received on September 30", delivery: "Courier", status: .success,
            finished: true, items: [item, bare], totals: totals, actionText: "Rate products"
        )
        order.statusText = "Cancelled"
        XCTAssertEqual(order.items.count, 2)
        let minimal = PersonalizationOrder(id: "id-2", statusText: "Being assembled")
        XCTAssertNil(minimal.number)
        XCTAssertNil(minimal.delivery)
        XCTAssertEqual(minimal.status, .neutral)
        XCTAssertFalse(minimal.finished)
        XCTAssertTrue(minimal.items.isEmpty)
        XCTAssertNil(minimal.totals)
        XCTAssertNil(minimal.actionText)
        XCTAssertNotEqual(order, minimal)
    }

    func testTheDefaultsAreTheSameOnEveryPlatform() {
        let list = PersonalizationOrdersScreen()
        XCTAssertEqual(list.screenName, "orders")
        XCTAssertEqual(PersonalizationOrdersScreen.defaultScreenName, "orders")
        XCTAssertEqual(
            [list.titleText, list.currentText, list.finishedText, list.noCurrentText, list.noFinishedText,
             list.emptyText, list.startShoppingText, list.errorText, list.retryText],
            ["Orders", "Current", "Finished", "No current orders", "No finished orders",
             "You haven't ordered anything yet.", "Place an order", "Could not load the orders.", "Retry"]
        )
        XCTAssertEqual(list.quantityText(3), "3 pcs")
        XCTAssertEqual(list.selectedTab, .current)
        XCTAssertNil(list.orders)
        XCTAssertFalse(list.isLoading)
        XCTAssertNil(list.sdk)
        XCTAssertTrue(list.isScrollEnabled)

        let details = PersonalizationOrderScreen()
        XCTAssertEqual(details.screenName, "order")
        XCTAssertEqual(PersonalizationOrderScreen.defaultScreenName, "order")
        XCTAssertEqual([details.titleFormat, details.repeatText, details.returnText, details.cancelText], ["Order #%@", "Repeat", "Return", "Cancel"])
        XCTAssertNil(details.order)
        XCTAssertTrue(details.isScrollEnabled)
    }

    func testAHostFillsEveryInputOfTheList() {
        let screen = PersonalizationOrdersScreen(shopId: "orders-public")
        screen.shopId = "orders-public"
        screen.screenName = nil
        screen.loader = { [PersonalizationOrder(id: "1", statusText: "Placed")] }
        screen.titleText = "Заказы"
        screen.currentText = "Текущие"
        screen.finishedText = "Завершённые"
        screen.noCurrentText = "Нет текущих"
        screen.noFinishedText = "Нет завершённых"
        screen.emptyText = "Вы ещё ничего не заказывали"
        screen.startShoppingText = "За покупками"
        screen.errorText = "Ошибка"
        screen.retryText = "Повторить"
        screen.quantityText = { "\($0) шт." }
        screen.imageLoader = { _, _ in }
        screen.onBack = {}
        screen.onOrderClick = { _ in }
        screen.onProductClick = { _, _ in }
        screen.onOrderAction = { _ in }
        screen.onStartShopping = {}
        screen.onError = { _ in }
        screen.isScrollEnabled = false
        screen.title.text = "Мои заказы"
        screen.emptyState.message = "Пусто"
        screen.errorState.message = "Ошибка"
        screen.attach(FakeSDK(shopId: "orders-public"))
        XCTAssertNotNil(screen.sdk)
        let tab: PersonalizationOrdersScreen.Tab = .finished
        XCTAssertNotEqual(tab, screen.selectedTab)
    }

    func testAHostFillsEveryInputOfTheDetails() {
        let order = PersonalizationOrder(id: "1", number: "345", statusText: "Placed")
        let screen = PersonalizationOrderScreen(shopId: "orders-public", order: order)
        screen.shopId = "orders-public"
        screen.screenName = "order-details"
        screen.order = order
        screen.titleFormat = "Заказ №%@"
        screen.repeatText = "Повторить"
        screen.returnText = "Вернуть"
        screen.cancelText = "Отменить"
        screen.quantityText = { _ in nil }
        screen.imageLoader = { _, _ in }
        screen.onBack = {}
        screen.onProductClick = { _, _ in }
        screen.onRepeat = { _ in }
        screen.onReturn = { _ in }
        screen.onCancel = { _ in }
        screen.isScrollEnabled = false
        screen.attach(FakeSDK(shopId: "orders-public"))
        XCTAssertEqual(screen.title.text, "Заказ №345")
        XCTAssertEqual(screen.totalsView.totals, nil)
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order), "Order #345")
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order, format: "#%@"), "#345")
    }

    func testTheTotalsComponentAndTheTabsOfTheKit() {
        let totals = PersonalizationOrderTotalsView(totals: PersonalizationOrderTotals(total: .init(label: "To pay", value: "1 ₽")))
        totals.totals = nil
        XCTAssertNil(totals.totals)

        let tabs = PersonalizationButtonGroup(items: [.init(text: "Current"), .init(text: "Finished")], size: .md, view: .secondary)
        tabs.fillsWidth = true
        XCTAssertTrue(tabs.fillsWidth)
    }
}
