import XCTest
@testable import REES46

/// The order's details and the kit's totals: the title from the number or the id and the host's
/// format, the status heading, the products and their taps, the totals, the buttons only with their
/// handlers and no panel without one, the layout of the panel, the height without a scroll of its own
/// and the screen's code for popups v3. Nothing reaches a server: the order comes from the test.
final class PersonalizationOrderScreenTests: XCTestCase {

    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var screen: PersonalizationOrderScreen!
    private var reported: [String] = []

    override func setUp() {
        super.setUp()
        // Never shown: the screen lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        sdk = FakeSDK(shopId: "order-screen-tests")
        reported = []
        screen = PersonalizationOrderScreen(order: Self.received)
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
    }

    override func tearDown() {
        screen = nil
        sdk = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private static let totals = PersonalizationOrderTotals(
        title: "2 items",
        rows: [
            .init(label: "Subtotal", value: "2 000 ₽"),
            .init(label: "Discount", value: "−500 ₽"),
            .init(label: "Delivery", value: "250 ₽", note: "Courier:")
        ],
        total: .init(label: "Paid", value: "1 750 ₽")
    )

    private static let received = PersonalizationOrder(
        id: "order-345", number: "345", statusText: "Received on September 30", delivery: "Courier", status: .success, finished: true,
        items: [
            PersonalizationOrderItem(id: "a", name: "Jacket", price: "500 ₽", quantity: 2),
            PersonalizationOrderItem(id: "b", name: "Bottle", price: "1 000 ₽")
        ],
        totals: totals,
        actionText: "Rate products"
    )

    private func open() {
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func shows(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let shown = current, shown !== screen {
            if shown.isHidden { return false }
            current = shown.superview
        }
        return true
    }

    private var shownButtons: [String] {
        [screen.repeatButton, screen.returnButton, screen.cancelButton].filter { shows($0) }.map { $0.text ?? "" }
    }

    // MARK: - The title

    func testTheTitleIsTheNumberInTheFormat() {
        open()
        XCTAssertEqual(screen.title.text, "Order #345")
        screen.titleFormat = "Заказ № %@"
        XCTAssertEqual(screen.title.text, "Заказ № 345")
        screen.titleFormat = "Order %s"
        XCTAssertEqual(screen.title.text, "Order 345")
        screen.titleFormat = "Order"
        XCTAssertEqual(screen.title.text, "Order", "a format without the number is as it is")
        screen.titleFormat = nil
        XCTAssertEqual(screen.title.text, "Order #345")
        XCTAssertEqual(screen.titleFormat, "Order #%@")
    }

    func testWithoutANumberTheTitleHasTheId() {
        var order = Self.received
        order.number = nil
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order), "Order #order-345")
        order.number = ""
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order), "Order #order-345")
        order.number = "7"
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order, format: "№%@ (%@)"), "№7 (%@)", "only the first token")
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order, format: "%d %@"), "%d 7", "a foreign format does not crash")
        XCTAssertEqual(PersonalizationOrderScreen.title(of: order, format: ""), "Order #7")
    }

    func testTheBackArrowOnlyWithAHandler() {
        XCTAssertFalse(screen.title.showBack)
        var back = 0
        screen.onBack = { back += 1 }
        XCTAssertTrue(screen.title.showBack)
        screen.title.onBack?()
        XCTAssertEqual(back, 1)
    }

    // MARK: - The order

    func testTheHeadingShowsTheStatus() {
        open()
        XCTAssertEqual(screen.heading.titleLabel.attributedText?.string, "Received on September 30")
        XCTAssertEqual(screen.heading.deliveryLabel.attributedText?.string, "Courier")
        assertText(screen.heading.titleLabel, 20, 28, .semibold, PersonalizationColor.textPrimary)
        assertText(screen.heading.deliveryLabel, 16, 20, .regular, PersonalizationColor.textHint)
        assertColor(screen.heading.bar.backgroundColor, PersonalizationColor.semanticSuccess)
        XCTAssertEqual(screen.heading.bar.bounds.width, 4)

        var order = Self.received
        order.delivery = nil
        order.status = .warning
        screen.order = order
        XCTAssertTrue(screen.heading.deliveryLabel.isHidden)
        assertColor(screen.heading.bar.backgroundColor, PersonalizationColor.semanticWarning)
    }

    func testTheProductsShowTheirPricesAndQuantities() {
        open()
        let products = screen.ribbon.products
        XCTAssertEqual(products.map(\.price), ["500 ₽", "1 000 ₽"])
        XCTAssertEqual(products.map(\.quantityText), ["2 pcs", "1 pc"])
        screen.quantityText = { "×\($0)" }
        XCTAssertEqual(screen.ribbon.products.map(\.quantityText), ["×2", "×1"])
    }

    func testTheRibbonGoesFromEdgeToEdgeAndTheProductsStartAtTheMargin() throws {
        open()
        let ribbon = KitTest.frame(screen.ribbon, in: screen)
        XCTAssertEqual(ribbon.minX, 0, accuracy: 0.5)
        XCTAssertEqual(ribbon.width, 390, accuracy: 0.5)
        let first = try XCTUnwrap(screen.ribbon.products.first)
        XCTAssertEqual(KitTest.frame(first, in: screen).minX, 16, accuracy: 0.5)
        let heading = KitTest.frame(screen.heading, in: screen)
        XCTAssertEqual(heading.minX, 16, accuracy: 0.5)
        XCTAssertEqual(ribbon.minY - heading.maxY, 16, accuracy: 0.5)
    }

    func testAProductIsTappableOnlyWithAHandler() {
        open()
        XCTAssertTrue(screen.ribbon.products.allSatisfy { $0.onTap == nil })
        var tapped: [String] = []
        screen.onProductClick = { order, item in tapped.append("\(order.id)/\(item.id)") }
        screen.ribbon.products[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(tapped, ["order-345/b"])
        screen.onProductClick = nil
        XCTAssertTrue(screen.ribbon.products.allSatisfy { $0.onTap == nil })
    }

    func testTheHostsImageLoaderGetsThePictures() {
        var urls: [String] = []
        let screen = PersonalizationOrderScreen()
        screen.imageLoader = { _, url in urls.append(url) }
        var order = Self.received
        order.items[0].imageUrl = "https://example.com/a.jpg"
        screen.order = order
        XCTAssertEqual(urls, ["https://example.com/a.jpg"], "an item without a picture asks for none")
    }

    func testTheTotalsAreTheOrders() {
        open()
        XCTAssertEqual(screen.totalsView.totals, Self.totals)
        XCTAssertTrue(shows(screen.totalsView))
        var order = Self.received
        order.totals = nil
        screen.order = order
        XCTAssertFalse(shows(screen.totalsView))
    }

    func testWithoutAnOrderTheScreenIsEmpty() {
        screen.onRepeat = { _ in }
        screen.order = nil
        open()
        XCTAssertNil(screen.title.text)
        XCTAssertFalse(shows(screen.body))
        XCTAssertTrue(screen.panel.isHidden, "no button without an order")
    }

    // MARK: - The buttons

    func testAButtonOnlyWithItsHandlerAndNoPanelWithoutOne() {
        open()
        XCTAssertTrue(screen.panel.isHidden)
        XCTAssertTrue(shownButtons.isEmpty)

        screen.onRepeat = { _ in }
        XCTAssertFalse(screen.panel.isHidden)
        XCTAssertEqual(shownButtons, ["Repeat"])
        screen.onReturn = { _ in }
        XCTAssertEqual(shownButtons, ["Repeat", "Return"])
        screen.onCancel = { _ in }
        XCTAssertEqual(shownButtons, ["Repeat", "Return", "Cancel"])
        screen.onRepeat = nil
        screen.onReturn = nil
        XCTAssertEqual(shownButtons, ["Cancel"])
        screen.onCancel = nil
        XCTAssertTrue(screen.panel.isHidden)
    }

    func testTheButtonsGiveTheOrder() {
        var calls: [String] = []
        screen.onRepeat = { calls.append("repeat \($0.id)") }
        screen.onReturn = { calls.append("return \($0.id)") }
        screen.onCancel = { calls.append("cancel \($0.id)") }
        open()
        for button in [screen.repeatButton, screen.returnButton, screen.cancelButton] {
            button.sendActions(for: .touchUpInside)
        }
        XCTAssertEqual(calls, ["repeat order-345", "return order-345", "cancel order-345"])
    }

    func testTheButtonTextsAreTheHosts() {
        screen.onRepeat = { _ in }
        screen.onReturn = { _ in }
        screen.onCancel = { _ in }
        screen.repeatText = "Повторить"
        screen.returnText = "Вернуть"
        screen.cancelText = "Отменить"
        XCTAssertEqual(shownButtons, ["Повторить", "Вернуть", "Отменить"])
        screen.repeatText = ""
        screen.returnText = nil
        XCTAssertEqual(shownButtons, ["Repeat", "Return", "Отменить"])
    }

    func testTheButtonsShareThePanelAboveTheSafeArea() {
        screen.onRepeat = { _ in }
        screen.onReturn = { _ in }
        // A home indicator's inset at the bottom: the buttons stand above it, the panel goes on under it.
        let host = UIViewController()
        host.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 0)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        screen.attach(sdk)
        host.view.addSubview(screen)
        window.layoutIfNeeded()
        let inset = screen.safeAreaInsets.bottom
        XCTAssertGreaterThanOrEqual(inset, 34, "the inset reaches the screen")

        let repeatFrame = KitTest.frame(screen.repeatButton, in: screen)
        let returnFrame = KitTest.frame(screen.returnButton, in: screen)
        XCTAssertEqual(repeatFrame.minX, 16, accuracy: 0.5)
        XCTAssertEqual(returnFrame.maxX, 390 - 16, accuracy: 0.5)
        XCTAssertEqual(returnFrame.minX - repeatFrame.maxX, 16, accuracy: 0.5)
        XCTAssertEqual(repeatFrame.width, returnFrame.width, accuracy: 0.5)
        let panel = KitTest.frame(screen.panel, in: screen)
        XCTAssertEqual(panel.maxY, 844, accuracy: 0.5, "the panel goes down to the bottom edge")
        XCTAssertEqual(repeatFrame.minY - panel.minY, 16, accuracy: 0.5)
        XCTAssertEqual(repeatFrame.maxY, 844 - inset - 16, accuracy: 0.5, "16 above the safe area")
        XCTAssertEqual(screen.safeAreaLayoutGuide.layoutFrame.maxY - repeatFrame.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(screen.scroll, in: screen).maxY, panel.minY, accuracy: 0.5, "the content never goes under the panel")
    }

    func testThreeButtonsFitAt360And402WithTheIconNextToTheText() throws {
        for width in [CGFloat(360), 402] {
            let screen = PersonalizationOrderScreen(order: Self.received)
            screen.screenName = nil
            screen.onRepeat = { _ in }
            screen.onReturn = { _ in }
            screen.onCancel = { _ in }
            screen.frame = CGRect(x: 0, y: 0, width: width, height: 844)
            let window = UIWindow(frame: screen.frame)
            window.addSubview(screen)
            window.layoutIfNeeded()

            let buttons = [screen.repeatButton, screen.returnButton, screen.cancelButton]
            let frames = buttons.map { KitTest.frame($0, in: screen) }
            XCTAssertEqual(frames[0].minX, 16, accuracy: 0.5, "\(width)")
            XCTAssertEqual(frames[2].maxX, width - 16, accuracy: 0.5, "\(width)")
            XCTAssertEqual(frames[1].minX - frames[0].maxX, 16, accuracy: 0.5, "\(width)")
            XCTAssertEqual(frames[2].minX - frames[1].maxX, 16, accuracy: 0.5, "\(width)")
            for (button, frame) in zip(buttons, frames) {
                XCTAssertEqual(frame.width, frames[0].width, accuracy: 0.5, "\(width): equal widths")
                let icon = try XCTUnwrap(KitTest.visible(UIImageView.self, in: button).first { $0.image != nil })
                let label = try XCTUnwrap(KitTest.visible(UILabel.self, in: button).first)
                let iconFrame = KitTest.frame(icon, in: screen)
                let labelFrame = KitTest.frame(label, in: screen)
                XCTAssertEqual(labelFrame.minX - iconFrame.maxX, 8, accuracy: 0.5, "\(width) \(button.text ?? ""): next to the text")
                XCTAssertGreaterThanOrEqual(iconFrame.minX, frame.minX + 12 - 0.5, "\(width) \(button.text ?? "")")
                XCTAssertLessThanOrEqual(labelFrame.maxX, frame.maxX - 16 + 0.5, "\(width) \(button.text ?? ""): inside the button")
                XCTAssertEqual(label.lineBreakMode, .byTruncatingTail)
                XCTAssertEqual(label.numberOfLines, 1)
            }
        }
    }

    func testWithoutAScrollOfItsOwnTheHeightIsTheContentAndThePanel() {
        screen.onRepeat = { _ in }
        screen.onCancel = { _ in }
        screen.isScrollEnabled = false
        screen.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(screen)
        NSLayoutConstraint.activate([
            screen.topAnchor.constraint(equalTo: window.topAnchor),
            screen.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            screen.widthAnchor.constraint(equalToConstant: 390)
        ])
        window.layoutIfNeeded()
        XCTAssertFalse(screen.scroll.isScrollEnabled)
        let panel = KitTest.frame(screen.panel, in: screen)
        XCTAssertEqual(screen.scroll.bounds.height, screen.scroll.contentSize.height, accuracy: 0.5)
        XCTAssertEqual(screen.bounds.height, screen.scroll.contentSize.height + panel.height, accuracy: 0.5)
        XCTAssertEqual(panel.height, 16 + screen.repeatButton.bounds.height + 16, accuracy: 0.5)
        XCTAssertLessThan(screen.bounds.height, 844)
    }

    // MARK: - Popups v3

    func testTheScreenNameGoesOnEveryShow() {
        open()
        XCTAssertEqual(reported, ["order"])
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(reported, ["order", "order"])
    }

    func testAScreenNameOfTheHostOrNone() {
        screen.screenName = "order-details"
        open()
        XCTAssertEqual(reported, ["order-details"])
        screen.removeFromSuperview()
        screen.screenName = nil
        window.addSubview(screen)
        XCTAssertEqual(reported, ["order-details"])
    }

    func testTheDefaultScreenNameIsOrder() {
        XCTAssertEqual(PersonalizationOrderScreen().screenName, "order")
        XCTAssertEqual(PersonalizationOrderScreen.defaultScreenName, "order")
    }

    func testAShowInTheMiddleOfATransitionWaitsForItsEndAndACancelledOneIsNone() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open()
        XCTAssertTrue(reported.isEmpty)
        transition.finish()
        XCTAssertEqual(reported, ["order"])

        screen.removeFromSuperview()
        let swipe = FakeTransition()
        screen.shows.transition = { _ in swipe }
        window.addSubview(screen)
        swipe.cancel()
        XCTAssertEqual(reported, ["order"], "a back swipe let go is no show")
    }
}

/// The kit's totals of an order: the title, the rows with their notes, the total, the dividers and
/// what each part looks like.
final class PersonalizationOrderTotalsViewTests: XCTestCase {

    private let full = PersonalizationOrderTotals(
        title: "5 items",
        rows: [
            .init(label: "Subtotal", value: "27 350 ₽"),
            .init(label: "Bonuses", value: "−500"),
            .init(label: "Delivery", value: "Free", note: "Pickup point:")
        ],
        total: .init(label: "To pay", value: "25 000 ₽")
    )

    func testEveryPartInItsPlace() {
        let view = PersonalizationOrderTotalsView(totals: full)
        KitTest.fit(view, width: 358)
        XCTAssertEqual(view.titleLabel.attributedText?.string, "5 items")
        XCTAssertEqual(view.rowViews.map { $0.label.attributedText?.string }, ["Subtotal", "Bonuses", "Delivery"])
        XCTAssertEqual(view.rowViews.map { $0.value.attributedText?.string }, ["27 350 ₽", "−500", "Free"])
        XCTAssertEqual(view.rowViews.map(\.note.isHidden), [true, true, false])
        XCTAssertEqual(view.rowViews[2].note.attributedText?.string, "Pickup point:")
        XCTAssertEqual(view.totalRow.label.attributedText?.string, "To pay")
        XCTAssertEqual(view.totalRow.value.attributedText?.string, "25 000 ₽")
        XCTAssertFalse(view.topDivider.isHidden)
        XCTAssertFalse(view.bottomDivider.isHidden)

        let top = KitTest.frame(view.topDivider, in: view)
        let title = KitTest.frame(view.titleLabel, in: view)
        let bottom = KitTest.frame(view.bottomDivider, in: view)
        let total = KitTest.frame(view.totalRow, in: view)
        XCTAssertEqual(top.minY, 0)
        XCTAssertEqual(top.height, 1)
        XCTAssertEqual(title.minY - top.maxY, 8, accuracy: 0.5)
        XCTAssertEqual(total.minY - bottom.maxY, 8, accuracy: 0.5)
        XCTAssertEqual(total.maxY, view.bounds.height, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(view.rowViews[2].value, in: view).maxX, 358, accuracy: 0.5, "values at the right edge")
    }

    func testTheLook() {
        let view = PersonalizationOrderTotalsView(totals: full)
        KitTest.fit(view, width: 358)
        assertText(view.titleLabel, 18, 28, .semibold, PersonalizationColor.textPrimary)
        assertText(view.rowViews[0].label, 18, 28, .regular, PersonalizationColor.textPrimary)
        assertText(view.rowViews[0].value, 18, 28, .semibold, PersonalizationColor.textPrimary)
        assertText(view.rowViews[2].note, 18, 28, .regular, PersonalizationColor.textHint)
        assertText(view.totalRow.label, 18, 28, .semibold, PersonalizationColor.textPrimary)
        assertText(view.totalRow.value, 18, 28, .semibold, PersonalizationColor.textPrimary)
        assertColor(view.topDivider.backgroundColor, PersonalizationColor.lineGeneric)
        assertColor(view.bottomDivider.backgroundColor, PersonalizationColor.lineGeneric)
    }

    func testTheToneColoursTheValueOnly() {
        let view = PersonalizationOrderTotalsView(totals: PersonalizationOrderTotals(
            rows: [
                .init(label: "Subtotal", value: "2 000 ₽"),
                .init(label: "Discount", value: "−500 ₽", tone: .success),
                .init(label: "Bonuses", value: "−500", tone: .warning),
                .init(label: "Refund", value: "−1 ₽", tone: .danger),
                .init(label: "Delivery", value: "Free", note: "Courier:", tone: .success)
            ],
            total: .init(label: "Paid", value: "1 250 ₽", tone: .success)
        ))
        KitTest.fit(view, width: 358)
        let tokens = [
            PersonalizationColor.textPrimary, PersonalizationColor.semanticSuccess, PersonalizationColor.semanticWarning,
            PersonalizationColor.semanticDanger, PersonalizationColor.semanticSuccess
        ]
        for (row, token) in zip(view.rowViews, tokens) {
            assertText(row.value, 18, 28, .semibold, token)
            assertText(row.label, 18, 28, .regular, PersonalizationColor.textPrimary)
        }
        assertText(view.rowViews[4].note, 18, 28, .regular, PersonalizationColor.textHint)
        assertText(view.totalRow.value, 18, 28, .semibold, PersonalizationColor.semanticSuccess)
        assertText(view.totalRow.label, 18, 28, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(PersonalizationOrderTotals.Row(label: "Subtotal", value: "1 ₽").tone, .neutral, "neutral by default")
    }

    func testATotalAloneHasOnlyTheTopDivider() {
        let view = PersonalizationOrderTotalsView(totals: PersonalizationOrderTotals(total: .init(label: "To pay", value: "100 ₽")))
        XCTAssertFalse(view.topDivider.isHidden)
        XCTAssertTrue(view.titleLabel.isHidden)
        XCTAssertTrue(view.bottomDivider.isHidden, "nothing above the total to divide")
        XCTAssertFalse(view.totalRow.isHidden)
    }

    func testRowsWithoutATotalHaveNoBottomDivider() {
        let view = PersonalizationOrderTotalsView(totals: PersonalizationOrderTotals(rows: [.init(label: "Subtotal", value: "100 ₽")]))
        XCTAssertFalse(view.topDivider.isHidden)
        XCTAssertTrue(view.titleLabel.isHidden)
        XCTAssertTrue(view.bottomDivider.isHidden)
        XCTAssertTrue(view.totalRow.isHidden)
    }

    func testNoTotalsNothingShown() {
        let view = PersonalizationOrderTotalsView()
        XCTAssertEqual(KitTest.fit(view, width: 358).height, 0)
        XCTAssertTrue([view.topDivider, view.titleLabel, view.bottomDivider, view.totalRow].allSatisfy(\.isHidden))
        view.totals = full
        XCTAssertEqual(view.rowViews.count, 3)
        view.totals = PersonalizationOrderTotals()
        XCTAssertTrue(view.rowViews.isEmpty)
        XCTAssertTrue(view.topDivider.isHidden)
    }

    func testARowReadsAsOne() {
        let view = PersonalizationOrderTotalsView(totals: full)
        XCTAssertTrue(view.rowViews[2].isAccessibilityElement)
        XCTAssertEqual(view.rowViews[2].accessibilityLabel, "Delivery, Pickup point:, Free")
        XCTAssertEqual(view.totalRow.accessibilityLabel, "To pay, 25 000 ₽")
    }

    func testALongLabelWrapsAndTheValueKeepsItsWidth() {
        let view = PersonalizationOrderTotalsView(totals: PersonalizationOrderTotals(rows: [
            .init(label: "Bonuses written off by the loyalty programme of the shop", value: "−12 500 ₽")
        ]))
        KitTest.fit(view, width: 200)
        let row = view.rowViews[0]
        XCTAssertEqual(row.value.bounds.width, row.value.intrinsicContentSize.width, accuracy: 0.5, "the value is never cut")
        XCTAssertEqual(row.label.bounds.width + 8 + row.value.bounds.width, 200, accuracy: 0.5, "the label takes what is left")
    }

    func testALongValueWrapsAtTheRightAndNothingGoesOut() {
        let view = PersonalizationOrderTotalsView(totals: PersonalizationOrderTotals(rows: [
            .init(label: "Delivery", value: "Free of charge, same day", note: "Courier:", tone: .success),
            .init(label: "Delivery", value: "Free with promo code WINTER-2026"),
            .init(label: "Bonuses written off by the programme", value: "−12 500 bonus points of the shop")
        ]))
        KitTest.fit(view, width: 328)
        for (index, row) in view.rowViews.enumerated() {
            let label = KitTest.frame(row.label, in: view)
            let value = KitTest.frame(row.value, in: view)
            XCTAssertGreaterThanOrEqual(label.minX, -0.5, "\(index)")
            XCTAssertLessThanOrEqual(value.maxX, 328 + 0.5, "\(index): the value stays in the row")
            XCTAssertEqual(value.maxX, 328, accuracy: 0.5, "\(index): at the right edge")
            XCTAssertGreaterThan(value.height, 28 + 0.5, "\(index): the value wraps")
            XCTAssertEqual(row.value.numberOfLines, 0)
            let paragraph = row.value.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
            XCTAssertEqual(paragraph?.alignment, .right, "\(index): its lines at the right")
            XCTAssertEqual(row.bounds.height, max(label.height, value.height), accuracy: 0.5, "\(index): the row holds it")
            if row.note.isHidden {
                XCTAssertEqual(value.minX - label.maxX, 8, accuracy: 0.5, "\(index)")
            } else {
                let note = KitTest.frame(row.note, in: view)
                XCTAssertEqual(note.minX - label.maxX, 8, accuracy: 0.5)
                XCTAssertEqual(value.minX - note.maxX, 8, accuracy: 0.5)
                XCTAssertEqual(note.width, row.note.intrinsicContentSize.width, accuracy: 0.5, "the note is not cut")
            }
        }
        for label in view.rowViews[0...1].map(\.label) {
            let own = label.sizeThatFits(CGSize(width: 1000, height: 1000)).width
            XCTAssertGreaterThanOrEqual(label.bounds.width, own - 0.5, "a short label stays whole")
            XCTAssertEqual(label.bounds.height, 28, accuracy: 0.5, "on one line")
        }
        // Both long: they share the row — the label at least its half, the value about the other half
        // (as wide as its longest line).
        let both = view.rowViews[2]
        XCTAssertGreaterThanOrEqual(both.label.bounds.width, 160 - 0.5, "both long: they share the row")
        XCTAssertGreaterThan(both.value.bounds.width, 140)
        XCTAssertGreaterThan(both.label.bounds.height, 28 + 0.5, "the label wraps too")
    }
}
