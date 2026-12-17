import XCTest
@testable import REES46

/// The orders screen over a scripted loader of the host: the loader while the first load goes, the
/// tabs split by `finished`, the default tab, an empty tab, no orders at all, a failed load and its
/// retry, a load on every show that keeps the list, a failed refresh, the callbacks, the cards'
/// button, the quantity badge, the tabs at the full width, the height without a scroll of its own,
/// the screen's code for popups v3 and the shows in the middle of a transition. Nothing reaches a
/// server: the orders come from the test.
final class PersonalizationOrdersScreenTests: XCTestCase {

    private struct LoadFailed: Error {}

    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var screen: PersonalizationOrdersScreen!
    private var reported: [String] = []
    private var errors: [Error] = []
    /// The loads the host's loader was asked for, waiting for the test's answer.
    private var pending: [CheckedContinuation<[PersonalizationOrder], Error>] = []
    private var calls = 0

    override func setUp() {
        super.setUp()
        // Never shown: the screen lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        sdk = FakeSDK(shopId: "orders-screen-tests")
        reported = []
        errors = []
        pending = []
        calls = 0
        screen = PersonalizationOrdersScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.onError = { [weak self] error in self?.errors.append(error) }
        screen.loader = scriptedLoader()
    }

    override func tearDown() {
        // A load left waiting ends: its task must not hang.
        pending.forEach { $0.resume(throwing: CancellationError()) }
        pending = []
        screen = nil
        sdk = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// Each call waits for `answer(_:)` or `fail()`.
    private func scriptedLoader() -> () async throws -> [PersonalizationOrder] {
        { @MainActor [weak self] in
            try await withCheckedThrowingContinuation { continuation in
                guard let self else { return continuation.resume(returning: []) }
                self.calls += 1
                self.pending.append(continuation)
            }
        }
    }

    /// An explicit instance and the screen on the window: one show.
    private func open() {
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
        waitForTheLoader()
    }

    /// The loader starts in a task of the main actor: the run loop takes it there.
    private func waitForTheLoader(_ count: Int = 1) {
        XCTAssertTrue(spin(until: { self.pending.count >= count }), "the loader was not asked")
    }

    /// The oldest waiting load answers; the screen takes the answer on the main actor.
    private func answer(_ orders: [PersonalizationOrder]) {
        guard !pending.isEmpty else { return XCTFail("no load waits") }
        pending.removeFirst().resume(returning: orders)
        settle()
    }

    private func fail() {
        guard !pending.isEmpty else { return XCTFail("no load waits") }
        pending.removeFirst().resume(throwing: LoadFailed())
        settle()
    }

    private func settle() {
        spin(until: { !self.screen.isLoading }, seconds: 2)
        window.layoutIfNeeded()
    }

    /// The screen goes out of the window and back: a new show.
    private func showAgain() {
        screen.removeFromSuperview()
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func order(_ id: String, finished: Bool = false, items: Int = 1, actionText: String? = nil) -> PersonalizationOrder {
        PersonalizationOrder(
            id: id, number: id, statusText: "Status \(id)", delivery: "Courier", status: finished ? .success : .info, finished: finished,
            items: (0..<items).map { PersonalizationOrderItem(id: "\(id)-\($0)", price: "\($0 + 1)00 ₽", quantity: $0 + 1) },
            actionText: actionText
        )
    }

    private var shownCards: [PersonalizationOrderCard] {
        KitTest.visible(PersonalizationOrderCard.self, in: screen)
    }

    private var shownTitles: [String?] {
        shownCards.map(\.title)
    }

    private var segments: [UIControl] {
        KitTest.views(UIControl.self, in: screen.tabs)
    }

    private func tapTab(_ index: Int) {
        segments[index].sendActions(for: .touchUpInside)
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

    private var showsList: Bool { shows(screen.listBox) && shows(screen.tabs) }
    private var showsLoader: Bool { shows(screen.loaderRow) }
    private var showsError: Bool { shows(screen.errorState) }
    private var showsEmpty: Bool { shows(screen.emptyState) }

    // MARK: - The first load

    func testTheLoaderWhileTheFirstLoadGoesThenTheTabsSplitByFinished() {
        open()
        XCTAssertEqual(calls, 1)
        XCTAssertTrue(screen.isLoading)
        XCTAssertTrue(showsLoader)
        XCTAssertFalse(showsList)
        XCTAssertFalse(showsError)
        XCTAssertFalse(showsEmpty)

        answer([order("1"), order("2", finished: true), order("3")])
        XCTAssertFalse(screen.isLoading)
        XCTAssertFalse(showsLoader)
        XCTAssertTrue(showsList)
        XCTAssertEqual(screen.selectedTab, .current)
        XCTAssertEqual(shownTitles, ["Status 1", "Status 3"], "the host's order")
        XCTAssertEqual(screen.orders?.map(\.id), ["1", "2", "3"])

        tapTab(1)
        XCTAssertEqual(screen.selectedTab, .finished)
        XCTAssertEqual(shownTitles, ["Status 2"])
        tapTab(0)
        XCTAssertEqual(shownTitles, ["Status 1", "Status 3"])
    }

    func testWithoutCurrentOrdersTheFinishedTabOpens() {
        open()
        answer([order("1", finished: true), order("2", finished: true)])
        XCTAssertEqual(screen.selectedTab, .finished)
        XCTAssertEqual(screen.tabs.selectedIndex, 1)
        XCTAssertEqual(shownTitles, ["Status 1", "Status 2"])
    }

    func testAnEmptyTabShowsItsTextAndKeepsTheTabs() {
        open()
        answer([order("1")])
        tapTab(1)
        XCTAssertTrue(showsList)
        XCTAssertTrue(shownCards.isEmpty)
        XCTAssertTrue(shows(screen.tabEmpty))
        XCTAssertEqual(screen.tabEmpty.message, "No finished orders")

        screen.noFinishedText = "Нет завершённых"
        XCTAssertEqual(screen.tabEmpty.message, "Нет завершённых")
        screen.noFinishedText = ""
        XCTAssertEqual(screen.tabEmpty.message, "No finished orders", "an empty text is the default")
    }

    func testAnEmptyTabIsAHintTextInTheMiddleOfTheListArea() {
        open()
        answer([order("1")])
        tapTab(1)
        assertText(screen.tabEmpty.label, 18, 28, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(screen.tabEmpty.label.attributedText?.string, "No finished orders")
        XCTAssertTrue(KitTest.visible(UIImageView.self, in: screen.tabEmpty).isEmpty, "no icon")
        XCTAssertTrue(KitTest.visible(UIControl.self, in: screen.tabEmpty).isEmpty, "no button")
        let area = KitTest.frame(screen.tabEmpty, in: screen)
        let text = KitTest.frame(screen.tabEmpty.label, in: screen)
        XCTAssertEqual(text.midY, area.midY, accuracy: 0.5, "in the middle of the list area")
        XCTAssertEqual(text.minX, 16, accuracy: 0.5)
        XCTAssertEqual(text.width, 390 - 32, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(screen.tabEmpty, in: screen.page).maxY, screen.page.bounds.height - 16, accuracy: 0.5, "it fills what is left of the page")
        XCTAssertEqual(screen.page.bounds.height, screen.scroll.safeAreaLayoutGuide.layoutFrame.height, accuracy: 1, "and the page the visible height")
    }

    func testAnEmptyCurrentTabHasItsOwnText() {
        screen.noCurrentText = "Нет текущих"
        open()
        answer([order("1", finished: true)])
        tapTab(0)
        XCTAssertTrue(shownCards.isEmpty)
        XCTAssertEqual(screen.tabEmpty.message, "Нет текущих")
    }

    func testNoOrdersAtAllShowTheStateWithoutTabs() {
        open()
        answer([])
        XCTAssertTrue(showsEmpty)
        XCTAssertFalse(showsList)
        XCTAssertEqual(screen.emptyState.message, "You haven't ordered anything yet.")
        XCTAssertNil(screen.emptyState.actionText, "no button without a handler")
        XCTAssertTrue(KitTest.visible(PersonalizationButton.self, in: screen.emptyState).isEmpty)

        var started = 0
        screen.onStartShopping = { started += 1 }
        window.layoutIfNeeded()
        let button = KitTest.visible(PersonalizationButton.self, in: screen.emptyState).first
        XCTAssertEqual(button?.text, "Place an order")
        button?.sendActions(for: .touchUpInside)
        XCTAssertEqual(started, 1)

        screen.startShoppingText = "За покупками"
        XCTAssertEqual(screen.emptyState.actionText, "За покупками")
        screen.onStartShopping = nil
        XCTAssertNil(screen.emptyState.actionText)
    }

    func testTheEmptyStateFillsTheHeightUnderTheTitle() {
        open()
        answer([])
        XCTAssertGreaterThan(screen.stateArea.bounds.height, 500, "the state is centred in what is left of the screen")
        XCTAssertEqual(screen.page.bounds.height, screen.scroll.safeAreaLayoutGuide.layoutFrame.height, accuracy: 1)
    }

    // MARK: - Errors

    func testAFailedFirstLoadShowsTheErrorAndRetryLoadsAgain() {
        open()
        fail()
        XCTAssertTrue(showsError)
        XCTAssertFalse(showsLoader)
        XCTAssertFalse(showsList)
        XCTAssertEqual(errors.count, 1)
        XCTAssertTrue(errors.first is LoadFailed, "the host's own error")
        XCTAssertEqual(screen.errorState.message, "Could not load the orders.")
        XCTAssertEqual(screen.errorState.actionText, "Retry")

        let retry = KitTest.visible(PersonalizationButton.self, in: screen.errorState).first
        XCTAssertEqual(retry?.text, "Retry")
        retry?.sendActions(for: .touchUpInside)
        waitForTheLoader()
        XCTAssertEqual(calls, 2)
        window.layoutIfNeeded()
        XCTAssertTrue(showsLoader)
        XCTAssertFalse(showsError)

        answer([order("1")])
        XCTAssertTrue(showsList)
        XCTAssertEqual(shownTitles, ["Status 1"])
        XCTAssertEqual(errors.count, 1)
    }

    func testAShowAfterAFailedFirstLoadIsARetryWithTheLoader() {
        open()
        fail()
        XCTAssertTrue(showsError)
        showAgain()
        waitForTheLoader()
        XCTAssertEqual(calls, 2)
        XCTAssertTrue(showsLoader, "no list: the loader while it goes")
        XCTAssertFalse(showsError)
        answer([order("1")])
        XCTAssertTrue(showsList)
        XCTAssertEqual(errors.count, 1)
    }

    func testTheErrorTextsAreTheHosts() {
        screen.errorText = "Не удалось загрузить заказы"
        screen.retryText = "Повторить"
        open()
        fail()
        XCTAssertEqual(screen.errorState.message, "Не удалось загрузить заказы")
        XCTAssertEqual(KitTest.visible(PersonalizationButton.self, in: screen.errorState).first?.text, "Повторить")
        screen.retryText = nil
        XCTAssertEqual(screen.errorState.actionText, "Retry")
    }

    // MARK: - Every show loads again

    func testEveryShowLoadsAgainAndTheListStaysWhileItGoes() {
        open()
        answer([order("1")])
        showAgain()
        waitForTheLoader()
        XCTAssertEqual(calls, 2)
        XCTAssertTrue(screen.isLoading)
        XCTAssertTrue(showsList, "the list stays on the screen")
        XCTAssertFalse(showsLoader)
        XCTAssertEqual(shownTitles, ["Status 1"])

        answer([order("1"), order("2")])
        XCTAssertEqual(shownTitles, ["Status 1", "Status 2"])
    }

    func testAFailedRefreshKeepsTheListAndCallsOnError() {
        open()
        answer([order("1")])
        showAgain()
        waitForTheLoader()
        fail()
        XCTAssertTrue(showsList)
        XCTAssertFalse(showsError)
        XCTAssertEqual(shownTitles, ["Status 1"])
        XCTAssertEqual(errors.count, 1)
    }

    func testAnAnswerOfAnEarlierLoadIsDropped() {
        open()
        showAgain()
        waitForTheLoader(2)
        pending.removeFirst().resume(returning: [order("old")])
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        XCTAssertTrue(screen.isLoading, "the later load still goes")
        XCTAssertNil(screen.orders)
        answer([order("new")])
        XCTAssertEqual(screen.orders?.map(\.id), ["new"])
        XCTAssertEqual(shownTitles, ["Status new"])
    }

    func testTheUsersTabStaysOverTheNextLoads() {
        open()
        answer([order("1"), order("2", finished: true)])
        tapTab(1)
        showAgain()
        waitForTheLoader()
        answer([order("1"), order("2", finished: true), order("3")])
        XCTAssertEqual(screen.selectedTab, .finished)
        XCTAssertEqual(shownTitles, ["Status 2"])
    }

    func testWithoutTheUsersChoiceEveryLoadPicksTheTab() {
        open()
        answer([order("1", finished: true)])
        XCTAssertEqual(screen.selectedTab, .finished)
        showAgain()
        waitForTheLoader()
        answer([order("1", finished: true), order("2")])
        XCTAssertEqual(screen.selectedTab, .current)
        XCTAssertEqual(shownTitles, ["Status 2"])
    }

    func testWithoutALoaderNothingLoadsAndALoaderSetOnTheScreenLoadsAtOnce() {
        screen.loader = nil
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
        XCTAssertFalse(screen.isLoading)
        XCTAssertTrue(showsLoader, "nothing is loaded: the loader, not «no orders»")
        XCTAssertFalse(showsEmpty)
        XCTAssertFalse(showsList)

        screen.loader = scriptedLoader()
        waitForTheLoader()
        XCTAssertEqual(calls, 1)
        answer([order("1")])
        XCTAssertEqual(shownTitles, ["Status 1"])
    }

    func testALoaderSetAfterTheShowGivesAFirstLoadWithTheErrorAndRetry() {
        screen.loader = nil
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()

        screen.loader = scriptedLoader()
        waitForTheLoader()
        window.layoutIfNeeded()
        XCTAssertTrue(showsLoader)
        XCTAssertFalse(showsEmpty)
        fail()
        XCTAssertTrue(showsError, "its failure is the error of a first load")
        XCTAssertFalse(showsEmpty)
        XCTAssertFalse(showsLoader)
        XCTAssertEqual(errors.count, 1)
        let retry = KitTest.visible(PersonalizationButton.self, in: screen.errorState).first
        XCTAssertEqual(retry?.text, "Retry")
        retry?.sendActions(for: .touchUpInside)
        waitForTheLoader()
        XCTAssertEqual(calls, 2)
    }

    func testALoaderSetAgainOverTheListWaitsForTheNextShow() {
        open()
        answer([order("1")])
        // The host sets its loader in viewDidAppear: the list is there, no second load now.
        screen.loader = scriptedLoader()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(calls, 1)
        XCTAssertFalse(screen.isLoading)
        XCTAssertEqual(shownTitles, ["Status 1"])

        showAgain()
        waitForTheLoader()
        XCTAssertEqual(calls, 2, "the next show loads")
        answer([order("1"), order("2")])
        XCTAssertEqual(shownTitles, ["Status 1", "Status 2"])
    }

    func testALoaderSetWhileTheShowsLoadGoesStartsNoOther() {
        open()
        screen.loader = scriptedLoader()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(calls, 1, "the show's load goes on")
        answer([order("1")])
        XCTAssertFalse(screen.isLoading)
        XCTAssertEqual(shownTitles, ["Status 1"])
    }

    func testAnInstanceAttachedOnTheScreenReportsButDoesNotLoadAgain() {
        open()
        answer([order("1")])
        screen.attach(FakeSDK(shopId: "orders-screen-tests-2"))
        XCTAssertEqual(reported, ["orders", "orders"])
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(calls, 1)
    }

    // MARK: - Cards and callbacks

    func testTheCardShowsTheOrder() throws {
        open()
        answer([order("1", items: 3)])
        let card = try XCTUnwrap(shownCards.first)
        XCTAssertEqual(card.title, "Status 1")
        XCTAssertEqual(card.delivery, "Courier")
        XCTAssertEqual(card.status, .info)
        XCTAssertEqual(card.products.map(\.price), ["100 ₽", "200 ₽", "300 ₽"])
        XCTAssertEqual(card.products.map(\.quantityText), ["1 pc", "2 pcs", "3 pcs"])
    }

    func testTheQuantityBadgeIsTheHosts() throws {
        XCTAssertEqual(PersonalizationOrdersScreen.defaultQuantityText(1), "1 pc")
        XCTAssertEqual(PersonalizationOrdersScreen.defaultQuantityText(5), "5 pcs")
        XCTAssertNil(PersonalizationOrdersScreen.defaultQuantityText(0))
        XCTAssertNil(PersonalizationOrdersScreen.defaultQuantityText(-1))

        screen.quantityText = { $0 > 1 ? "\($0) шт." : nil }
        open()
        answer([order("1", items: 2)])
        XCTAssertEqual(try XCTUnwrap(shownCards.first).products.map(\.quantityText), [nil, "2 шт."])
    }

    func testTheCallbacksGetTheOrderAndTheItem() throws {
        var clicked: [String] = []
        var products: [String] = []
        var actions: [String] = []
        screen.onOrderClick = { clicked.append($0.id) }
        screen.onProductClick = { order, item in products.append("\(order.id)/\(item.id)") }
        screen.onOrderAction = { actions.append($0.id) }
        open()
        answer([order("1", items: 2, actionText: "Rate products")])
        let card = try XCTUnwrap(shownCards.first)

        card.onTap?()
        card.onProductTap?(1)
        card.onProductTap?(5)
        let button = KitTest.visible(PersonalizationButton.self, in: card).first
        XCTAssertEqual(button?.text, "Rate products")
        button?.sendActions(for: .touchUpInside)

        XCTAssertEqual(clicked, ["1"])
        XCTAssertEqual(products, ["1/1-1"], "an index out of the items is nothing")
        XCTAssertEqual(actions, ["1"])
    }

    func testWithoutHandlersNothingIsTappable() throws {
        open()
        answer([order("1", items: 2, actionText: "Rate products")])
        let card = try XCTUnwrap(shownCards.first)
        XCTAssertNil(card.onTap)
        XCTAssertNil(card.onProductTap)
        XCTAssertTrue(KitTest.visible(PersonalizationButton.self, in: card).isEmpty, "actionText without onOrderAction is no button")
    }

    func testAHandlerSetAfterTheLoadReachesTheCards() throws {
        open()
        answer([order("1", actionText: "Rate products"), order("2")])
        var actions: [String] = []
        screen.onOrderAction = { actions.append($0.id) }
        window.layoutIfNeeded()
        let buttons = shownCards.map { KitTest.visible(PersonalizationButton.self, in: $0).map { $0.text ?? "" } }
        XCTAssertEqual(buttons, [["Rate products"], []], "an order without actionText has no button")
        KitTest.visible(PersonalizationButton.self, in: try XCTUnwrap(shownCards.first)).first?.sendActions(for: .touchUpInside)
        XCTAssertEqual(actions, ["1"])
    }

    func testTheSameListDoesNotRebuildTheCards() throws {
        open()
        answer([order("1")])
        let card = try XCTUnwrap(shownCards.first)
        showAgain()
        waitForTheLoader()
        answer([order("1")])
        XCTAssertTrue(shownCards.first === card, "the pictures do not load again")
    }

    func testTheHostsImageLoaderGetsThePictures() {
        var urls: [String] = []
        screen.imageLoader = { _, url in urls.append(url) }
        open()
        answer([PersonalizationOrder(
            id: "1", statusText: "Status",
            items: [
                PersonalizationOrderItem(id: "a", price: "1 ₽", imageUrl: "https://example.com/a.jpg"),
                PersonalizationOrderItem(id: "b", price: "2 ₽")
            ]
        )])
        XCTAssertEqual(urls, ["https://example.com/a.jpg"])
    }

    // MARK: - Texts and the look

    func testTheTextsAreTheHostsAndAnEmptyOneIsTheDefault() {
        XCTAssertEqual(screen.title.text, "Orders")
        XCTAssertEqual(segments.map(\.accessibilityLabel), ["Current", "Finished"])
        screen.titleText = "Заказы"
        screen.currentText = "Текущие"
        screen.finishedText = "Завершённые"
        XCTAssertEqual(screen.title.text, "Заказы")
        XCTAssertEqual(segments.map(\.accessibilityLabel), ["Текущие", "Завершённые"])
        screen.titleText = nil
        screen.currentText = ""
        XCTAssertEqual(screen.title.text, "Orders")
        XCTAssertEqual(screen.currentText, "Current")
        XCTAssertEqual(segments.map(\.accessibilityLabel), ["Current", "Завершённые"])
    }

    func testTheBackArrowOnlyWithAHandler() {
        XCTAssertFalse(screen.title.showBack)
        var back = 0
        screen.onBack = { back += 1 }
        XCTAssertTrue(screen.title.showBack)
        screen.title.onBack?()
        XCTAssertEqual(back, 1)
        screen.onBack = nil
        XCTAssertFalse(screen.title.showBack)
    }

    func testTheTabsShareTheFullWidthEqually() {
        screen.currentText = "Current"
        screen.finishedText = "Finished with a longer text"
        open()
        answer([order("1")])
        let group = KitTest.frame(screen.tabs, in: screen)
        XCTAssertEqual(group.minX, 16, accuracy: 0.5)
        XCTAssertEqual(group.width, 390 - 32, accuracy: 0.5)
        let widths = segments.map(\.bounds.width)
        XCTAssertEqual(widths.count, 2)
        XCTAssertEqual(widths[0], widths[1], accuracy: 0.5)
        XCTAssertGreaterThan(widths[0], 150)
    }

    func testTheCardsHaveTheMarginsAndTheStepOfTheLayout() {
        open()
        answer([order("1"), order("2")])
        let tabs = KitTest.frame(screen.tabs, in: screen)
        let first = KitTest.frame(shownCards[0], in: screen)
        let second = KitTest.frame(shownCards[1], in: screen)
        XCTAssertEqual(first.minY - tabs.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(second.minY - first.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(first.minX, 16, accuracy: 0.5)
        XCTAssertEqual(first.width, 390 - 32, accuracy: 0.5)
    }

    func testWithoutAScrollOfItsOwnTheHeightFollowsTheContent() {
        screen.isScrollEnabled = false
        screen.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(screen)
        NSLayoutConstraint.activate([
            screen.topAnchor.constraint(equalTo: window.topAnchor),
            screen.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            screen.widthAnchor.constraint(equalToConstant: 390)
        ])
        screen.attach(sdk)
        window.layoutIfNeeded()
        waitForTheLoader()
        answer([order("1"), order("2"), order("3", finished: true)])
        XCTAssertFalse(screen.scroll.isScrollEnabled)
        let bottom = KitTest.frame(shownCards[1], in: screen).maxY
        XCTAssertEqual(screen.bounds.height, bottom + 16, accuracy: 0.5, "the last card and the bottom margin")
        XCTAssertLessThan(screen.bounds.height, 844)
        XCTAssertEqual(screen.scroll.contentSize.height, screen.bounds.height, accuracy: 0.5)

        tapTab(1)
        let finished = KitTest.frame(shownCards[0], in: screen).maxY
        XCTAssertEqual(screen.bounds.height, finished + 16, accuracy: 0.5, "the height follows the tab")
    }

    // MARK: - Popups v3

    func testTheScreenNameGoesOnEveryShow() {
        open()
        XCTAssertEqual(reported, ["orders"])
        showAgain()
        XCTAssertEqual(reported, ["orders", "orders"])
    }

    func testAScreenNameOfTheHost() {
        screen.screenName = "my-orders"
        open()
        XCTAssertEqual(reported, ["my-orders"])
    }

    func testNoScreenNameNoReport() {
        screen.screenName = nil
        open()
        screen.screenName = "  "
        showAgain()
        waitForTheLoader(2)
        XCTAssertTrue(reported.isEmpty)
        XCTAssertEqual(calls, 2, "the orders load all the same")
    }

    func testNothingHappensBeforeTheScreenIsShown() {
        screen.attach(sdk)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(reported.isEmpty)
        XCTAssertEqual(calls, 0)
    }

    func testTheDefaultScreenNameIsOrders() {
        XCTAssertEqual(PersonalizationOrdersScreen().screenName, "orders")
        XCTAssertEqual(PersonalizationOrdersScreen.defaultScreenName, "orders")
    }

    // MARK: - A show in the middle of a view controller transition

    func testAShowInTheMiddleOfATransitionWaitsForItsEnd() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        screen.attach(sdk)
        window.addSubview(screen)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(reported.isEmpty, "not yet: the transition goes on")
        XCTAssertEqual(calls, 0)

        transition.finish()
        waitForTheLoader()
        XCTAssertEqual(reported, ["orders"])
        XCTAssertEqual(calls, 1)
    }

    func testACancelledBackSwipeIsNoShow() {
        open()
        answer([order("1")])
        screen.removeFromSuperview()

        // A back swipe from the details starts: the list goes into the window under them.
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        window.addSubview(screen)
        transition.cancel()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertEqual(reported, ["orders"], "no screenOpened for a screen the user never saw")
        XCTAssertEqual(calls, 1, "and no load")
    }

    func testAScreenThatLeftTheWindowBeforeTheEndIsNoShow() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        screen.attach(sdk)
        window.addSubview(screen)
        screen.removeFromSuperview()
        transition.finish()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(reported.isEmpty)
        XCTAssertEqual(calls, 0)
    }

    // MARK: - The tabs of the kit

    func testAButtonGroupThatFillsTheWidthSharesItEqually() {
        let group = PersonalizationButtonGroup(items: [.init(text: "A"), .init(text: "A much longer text")], size: .md, view: .secondary)
        XCTAssertFalse(group.fillsWidth, "by their content unless asked")
        KitTest.fit(group)
        let byContent = KitTest.views(UIControl.self, in: group).map(\.bounds.width)
        XCTAssertLessThan(byContent[0] + 20, byContent[1])

        let equal = PersonalizationButtonGroup(items: [.init(text: "A"), .init(text: "A much longer text")], size: .md, view: .secondary)
        equal.fillsWidth = true
        KitTest.fit(equal, width: 300)
        let widths = KitTest.views(UIControl.self, in: equal).map(\.bounds.width)
        XCTAssertEqual(widths[0], widths[1], accuracy: 0.5)
        XCTAssertEqual(widths[0] + widths[1] + 2 + 4, 300, accuracy: 0.5, "the insets 2 and the step 2")
    }
}
