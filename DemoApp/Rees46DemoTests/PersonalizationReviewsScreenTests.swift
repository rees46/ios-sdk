import XCTest
@testable import REES46

/// The reviews of the account over a scripted loader of the host: the first load, its error and retry, no
/// reviews, the row of the waiting products, the pages with "Load more", the second show, late answers, the
/// photos and the layout. Nothing reaches a server.
final class PersonalizationReviewsScreenTests: XCTestCase {

    private struct Failed: Error {}

    private var window: UIWindow!
    private var screen: PersonalizationReviewsScreen!
    private var reported: [String] = []
    private var errors: [Error] = []
    private var toasts: [String] = []
    private var viewers: [PersonalizationReviewPhotoViewer] = []
    private var pending: [(page: Int, answer: CheckedContinuation<PersonalizationReviewsPage, Error>)] = []
    private var asked: [Int] = []

    override func setUp() {
        super.setUp()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        screen = PersonalizationReviewsScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.showToast = { [weak self] text in self?.toasts.append(text) }
        screen.presentViewer = { [weak self] viewer in self?.viewers.append(viewer) }
        screen.onError = { [weak self] error in self?.errors.append(error) }
        screen.imageLoader = { _, _ in }
        screen.loader = scripted()
    }

    override func tearDown() {
        pending.forEach { $0.answer.resume(throwing: CancellationError()) }
        pending = []
        screen = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func scripted() -> (Int) async throws -> PersonalizationReviewsPage {
        { @MainActor [weak self] page in
            try await withCheckedThrowingContinuation { continuation in
                guard let self else { return continuation.resume(throwing: CancellationError()) }
                self.asked.append(page)
                self.pending.append((page, continuation))
            }
        }
    }

    private func open() {
        screen.attach(FakeSDK(shopId: "reviews-screen-tests"))
        window.addSubview(screen)
        window.layoutIfNeeded()
        waitForALoad()
    }

    private func showAgain() {
        screen.removeFromSuperview()
        window.addSubview(screen)
        window.layoutIfNeeded()
        waitForALoad()
    }

    private func waitForALoad(_ count: Int = 1, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(spin(until: { self.pending.count >= count }), "the loader was not asked", file: file, line: line)
    }

    private func answer(_ page: PersonalizationReviewsPage, at index: Int = 0) {
        guard pending.indices.contains(index) else { return XCTFail("no load waits") }
        pending.remove(at: index).answer.resume(returning: page)
        pause()
    }

    private func fail() {
        guard !pending.isEmpty else { return XCTFail("no load waits") }
        pending.removeFirst().answer.resume(throwing: Failed())
        pause()
    }

    private func pause() {
        spin(until: { false }, seconds: 0.08)
        window.layoutIfNeeded()
    }

    private func loadMore() {
        screen.loadMoreButton.sendActions(for: .touchUpInside)
        waitForALoad()
    }

    private func review(_ id: String, rating: Int = 5, status: String? = nil, photos: Int = 0) -> PersonalizationReviewRecord {
        PersonalizationReviewRecord(
            id: id, name: "Product \(id)", brand: "Brand", imageUrl: "https://stub.invalid/\(id).png", rating: rating,
            date: "19 September 2025", time: "10:35", recommendation: "I recommend this product",
            sections: [.init(title: "Advantages", text: "Light")],
            photos: (0..<photos).map { .url("https://stub.invalid/photo-\($0).png") }, statusText: status, status: .warning
        )
    }

    private func page(_ ids: [String], hasMore: Bool = false, total: Int? = nil, waiting: Int = 0) -> PersonalizationReviewsPage {
        PersonalizationReviewsPage(reviews: ids.map { review($0) }, hasMore: hasMore, total: total, waitingCount: waiting)
    }

    private var ids: [String]? { screen.reviews?.map(\.id) }

    private func shows(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let shown = current, shown !== screen {
            if shown.isHidden { return false }
            current = shown.superview
        }
        return true
    }

    private func frame(_ view: UIView) -> CGRect { KitTest.frame(view, in: screen) }

    // MARK: - The first load

    func testTheLoaderThenTheReviewsByTheLayout() throws {
        screen.onWaitingClick = {}
        open()
        XCTAssertEqual(asked, [1])
        XCTAssertTrue(shows(screen.loaderRow))
        XCTAssertFalse(shows(screen.listBox))
        XCTAssertFalse(shows(screen.waitingRow), "the number is not known yet")

        answer(page(["a", "b"], hasMore: true, total: 55, waiting: 33))
        XCTAssertFalse(shows(screen.stateArea))
        let title = frame(screen.title)
        let card = frame(screen.waitingCard)
        XCTAssertEqual(card, CGRect(x: 16, y: title.maxY + 16, width: 370, height: 58))
        XCTAssertEqual(frame(screen.waitingCard.item), card.insetBy(dx: 17, dy: 13), "336x32 inside")
        assertColor(UIColor(cgColor: try XCTUnwrap(screen.waitingCard.layer.borderColor)), PersonalizationColor.lineGeneric.resolvedColor(with: screen.traitCollection))
        XCTAssertEqual(screen.waitingCard.item.badge, "33")
        XCTAssertEqual(screen.waitingCard.item.text, "Waiting for your reviews")

        let subtitle = frame(screen.listTitle)
        XCTAssertEqual(subtitle.minY, card.maxY + 16, accuracy: 0.5)
        XCTAssertEqual(subtitle.height, 32, accuracy: 0.5)
        assertText(screen.listTitle, 20, 32, .semibold, PersonalizationColor.textPrimary)
        let views = screen.reviewViews.map(frame)
        XCTAssertEqual(views[0].minY, subtitle.maxY + 12, accuracy: 0.5)
        XCTAssertEqual([views[0].minX, views[0].width], [16, 370])
        let divider = try XCTUnwrap(KitTest.visible(ReviewsDivider.self, in: screen).first)
        XCTAssertEqual(frame(divider), CGRect(x: 16, y: views[0].maxY + 12, width: 370, height: 1))
        assertColor(divider.backgroundColor, PersonalizationColor.lineGeneric)
        XCTAssertEqual(views[1].minY, views[0].maxY + 25, accuracy: 0.5)
        XCTAssertEqual(KitTest.visible(ReviewsDivider.self, in: screen).count, 1, "only between the reviews")

        XCTAssertTrue(shows(screen.count))
        XCTAssertTrue(KitTest.texts(in: screen.count).joined(separator: " ").contains("55"))
        XCTAssertEqual(frame(screen.count).minY, views[1].maxY + 32, accuracy: 0.5)
        let button = frame(screen.loadMoreButton)
        XCTAssertEqual(button.minY, frame(screen.count).maxY + 16, accuracy: 0.5)
        XCTAssertEqual([button.minX, button.width, button.height], [16, 370, 40])
    }

    func testAReviewShowsEverythingTheHostGave() {
        open()
        answer(PersonalizationReviewsPage(reviews: [review("a", rating: 3, status: "On moderation", photos: 2), review("b")]))
        let view = screen.reviewViews[0]
        let texts = KitTest.texts(in: view)
        for text in ["Brand", "Product a", "19 September 2025 | 10:35", "I recommend this product", "Advantages", "Light", "On moderation"] {
            XCTAssertTrue(texts.contains(text), text)
        }
        XCTAssertEqual(view.rating, 3)
        XCTAssertEqual(view.status, .warning)
        XCTAssertEqual(view.photos.count, 2)
        XCTAssertNil(screen.reviewViews[1].statusText)
        XCTAssertFalse(shows(screen.count), "the host gave no total")
        XCTAssertFalse(shows(screen.loadMoreButton))
    }

    func testAFailedFirstLoadIsAnErrorWithARetry() {
        open()
        fail()
        XCTAssertTrue(shows(screen.errorState))
        XCTAssertEqual(screen.errorState.message, "Could not load the reviews.")
        XCTAssertEqual(errors.count, 1)
        XCTAssertTrue(toasts.isEmpty)
        screen.errorState.onAction?()
        waitForALoad()
        XCTAssertTrue(shows(screen.loaderRow))
        answer(page(["a"]))
        XCTAssertFalse(shows(screen.stateArea))
        XCTAssertEqual(ids, ["a"])
    }

    func testNoReviewsAreTheStateWithTheWayToTheShop() {
        var started = 0
        open()
        answer(page([]))
        XCTAssertTrue(shows(screen.emptyState))
        XCTAssertEqual(screen.emptyState.message, "You have not left any reviews yet.")
        XCTAssertNil(screen.emptyState.actionText, "no handler, no button")
        XCTAssertFalse(shows(screen.listTitle))
        screen.onStartShopping = { started += 1 }
        XCTAssertEqual(screen.emptyState.actionText, "Start shopping")
        screen.emptyState.onAction?()
        XCTAssertEqual(started, 1)
    }

    func testOnlyWaitingProductsAreTheRowOverTheStateWithoutAButton() {
        var opened = 0
        screen.onWaitingClick = { opened += 1 }
        screen.onStartShopping = {}
        open()
        answer(page([], waiting: 3))
        XCTAssertTrue(shows(screen.waitingRow))
        XCTAssertTrue(shows(screen.emptyState))
        XCTAssertNil(screen.emptyState.actionText)
        XCTAssertFalse(shows(screen.listTitle))
        // The whole card is the button, its edge too.
        let edge = screen.waitingCard.hitTest(CGPoint(x: 3, y: 4), with: nil)
        XCTAssertTrue(edge === screen.waitingCard.item)
        screen.waitingCard.item.sendActions(for: .touchUpInside)
        XCTAssertEqual(opened, 1)
    }

    func testTheWaitingRowNeedsANumberAndAHandler() {
        open()
        answer(page(["a"], waiting: 2))
        XCTAssertFalse(shows(screen.waitingRow), "no handler")
        screen.onWaitingClick = {}
        XCTAssertTrue(shows(screen.waitingRow))
        showAgain()
        answer(page(["a"], waiting: 0))
        XCTAssertFalse(shows(screen.waitingRow), "nothing waits")
    }

    // MARK: - The pages

    func testThePagesAreAddedWithoutRepeatsAndAnEmptyOneIsTheEnd() {
        open()
        answer(page(["a", "b", "a"], hasMore: true, total: 4, waiting: 2))
        XCTAssertEqual(ids, ["a", "b"])
        let first = screen.reviewViews[0]
        loadMore()
        XCTAssertFalse(screen.loadMoreButton.isEnabled)
        XCTAssertTrue(screen.isLoadingMore)
        answer(page(["b", "c"], hasMore: true, total: 4, waiting: 9))
        XCTAssertEqual(ids, ["a", "b", "c"])
        XCTAssertTrue(screen.reviewViews[0] === first, "the shown reviews are not made again")
        XCTAssertEqual(screen.waitingCount, 2, "of page 1 only")
        XCTAssertTrue(screen.loadMoreButton.isEnabled)
        loadMore()
        answer(page([], hasMore: true, total: 4))
        XCTAssertFalse(screen.hasMore)
        XCTAssertFalse(shows(screen.loadMoreButton))
        XCTAssertEqual(asked, [1, 2, 3])
    }

    func testTwoTapsAreOneRequest() {
        open()
        answer(page(["a"], hasMore: true))
        loadMore()
        screen.loadMoreButton.sendActions(for: .touchUpInside)
        pause()
        XCTAssertEqual(asked, [1, 2])
    }

    func testAFailedPageLeavesTheListAndTheButton() {
        open()
        answer(page(["a"], hasMore: true))
        loadMore()
        fail()
        XCTAssertEqual(ids, ["a"])
        XCTAssertTrue(screen.loadMoreButton.isEnabled)
        XCTAssertEqual(toasts, ["Could not load more reviews. Try again."])
        XCTAssertEqual(errors.count, 1)
        loadMore()
        answer(page(["b"]))
        XCTAssertEqual(asked, [1, 2, 2], "the same page again")
        XCTAssertEqual(ids, ["a", "b"])
    }

    // MARK: - The second show

    func testTheSameReviewsKeepThePagesAndTakeTheNumbers() {
        screen.onWaitingClick = {}
        open()
        answer(page(["a", "b"], hasMore: true, total: 4, waiting: 3))
        loadMore()
        answer(page(["c", "d"], hasMore: false, total: 4))
        let views = screen.reviewViews
        showAgain()
        XCTAssertTrue(shows(screen.listBox), "the list stays while it loads")
        answer(page(["a", "b"], hasMore: true, total: 5, waiting: 1))
        XCTAssertEqual(ids, ["a", "b", "c", "d"])
        XCTAssertTrue(zip(views, screen.reviewViews).allSatisfy { $0 === $1 })
        XCTAssertFalse(screen.hasMore, "the pages are as they were")
        XCTAssertEqual(screen.total, 5)
        XCTAssertEqual(screen.waitingCard.item.badge, "1")
    }

    func testChangedReviewsStartTheListAnew() {
        open()
        answer(page(["a", "b"], hasMore: true))
        loadMore()
        answer(page(["c"], hasMore: false))
        showAgain()
        answer(page(["new", "a"], hasMore: true))
        XCTAssertEqual(ids, ["new", "a"])
        XCTAssertTrue(screen.hasMore)
        loadMore()
        XCTAssertEqual(asked.last, 2)
        answer(page([]))

        showAgain()
        answer(PersonalizationReviewsPage(reviews: [review("new", status: "Published"), review("a")]))
        XCTAssertEqual(screen.reviewViews[0].statusText, "Published", "the same id with another status is a change")
    }

    func testAFailedSecondLoadIsForTheHostOnly() {
        open()
        answer(page(["a"]))
        showAgain()
        fail()
        XCTAssertEqual(ids, ["a"])
        XCTAssertTrue(shows(screen.listBox))
        XCTAssertEqual(errors.count, 1)
        XCTAssertTrue(toasts.isEmpty)
    }

    // MARK: - Late answers

    func testAnOvertakenLoadIsDropped() {
        open()
        screen.removeFromSuperview()
        window.addSubview(screen)
        waitForALoad(2)
        answer(page(["new"]), at: 1)
        answer(page(["old"]))
        XCTAssertEqual(ids, ["new"])
    }

    func testAPageOfTheOldListIsDropped() {
        open()
        answer(page(["a"], hasMore: true))
        loadMore()
        screen.removeFromSuperview()
        window.addSubview(screen)
        waitForALoad(2)
        answer(page(["new"], hasMore: true), at: 1)
        XCTAssertFalse(screen.isLoadingMore)
        answer(page(["b"]))
        XCTAssertEqual(ids, ["new"])
        XCTAssertTrue(screen.hasMore)
    }

    func testAPageThatFailsAfterTheScreenWasLeftShowsNoToast() {
        open()
        answer(page(["a"], hasMore: true))
        loadMore()
        screen.removeFromSuperview()
        fail()
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertTrue(screen.loadMoreButton.isEnabled)
    }

    func testTheScreenIsFreedWhileItLoads() {
        weak var freed: PersonalizationReviewsScreen?
        autoreleasepool {
            open()
            freed = screen
            screen.removeFromSuperview()
            screen = PersonalizationReviewsScreen()
        }
        XCTAssertTrue(spin(until: { freed == nil }))
    }

    // MARK: - Taps

    func testAPhotoOpensTheViewerWithoutRemoval() {
        open()
        answer(PersonalizationReviewsPage(reviews: [review("a", photos: 3)]))
        let tiles = KitTest.visible(PersonalizationReviewPhotos.Tile.self, in: screen.reviewViews[0])
        tiles[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(viewers.map(\.selectedIndex), [1])
        XCTAssertEqual(viewers.first?.photos.count, 3)
        XCTAssertNil(viewers.first?.onRemove)
        XCTAssertEqual(asked, [1])
    }

    func testThePhotosCloseWithTheScreenAndWithTheirReview() {
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        screen.attach(FakeSDK(shopId: "reviews-screen-tests"))
        root.view.addSubview(screen)
        waitForALoad()
        let list = PersonalizationReviewsPage(reviews: [review("a", photos: 2), review("b", photos: 1)])
        answer(list)
        screen.presentViewer = { viewer in
            // As the kit does: the screen stays in the window under it.
            viewer.modalPresentationStyle = .overFullScreen
            root.present(viewer, animated: false)
        }
        func openPhotos() {
            screen.reviewViews[0].onPhotoTap?(1)
            XCTAssertTrue(spin(until: { root.presentedViewController is PersonalizationReviewPhotoViewer }))
        }

        openPhotos()
        screen.reload()
        waitForALoad()
        answer(list)
        XCTAssertNotNil(root.presentedViewController, "the review is still here")
        screen.reload()
        waitForALoad()
        answer(page(["b"]))
        XCTAssertTrue(spin(until: { root.presentedViewController == nil }), "the review is gone")

        screen.reload()
        waitForALoad()
        answer(list)
        openPhotos()
        screen.removeFromSuperview()
        XCTAssertTrue(spin(until: { root.presentedViewController == nil }))
        root.view.addSubview(screen)
        waitForALoad()
        answer(list)
        XCTAssertNil(root.presentedViewController, "it does not open again")
    }

    func testAViewerThatClosesDoesNotTakeTheSheetOfTheHost() {
        let root = UIViewController()
        let sheet = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        sheet.view.addSubview(screen)
        root.present(sheet, animated: false)
        waitForALoad()
        answer(PersonalizationReviewsPage(reviews: [review("a", photos: 1)]))
        screen.presentViewer = { viewer in
            viewer.modalPresentationStyle = .overFullScreen
            sheet.present(viewer, animated: false)
        }
        screen.reviewViews[0].onPhotoTap?(0)
        XCTAssertTrue(spin(until: { sheet.presentedViewController?.isBeingPresented == false }))
        screen.reload()
        waitForALoad()
        let viewer = sheet.presentedViewController as? PersonalizationReviewPhotoViewer
        viewer?.close()
        XCTAssertEqual(viewer?.isBeingDismissed, true)
        answer(page(["b"]))
        XCTAssertTrue(spin(until: { sheet.presentedViewController == nil }))
        spin(until: { false }, seconds: 0.6)
        XCTAssertTrue(root.presentedViewController === sheet, "the sheet of the host is closed too")
    }

    func testAReloadIsForAShownScreenAndKeepsTheList() {
        screen.reload()
        pause()
        XCTAssertTrue(asked.isEmpty, "it loads on its show")
        open()
        answer(page(["a"], waiting: 2))
        screen.reload()
        waitForALoad()
        XCTAssertEqual(asked, [1, 1])
        XCTAssertEqual(ids, ["a"], "the list stays meanwhile")
        XCTAssertTrue(shows(screen.listBox))
        // One more while it loads: the newer answer counts, the older one is not waited for.
        screen.reload()
        waitForALoad(2)
        answer(page(["b", "a"], waiting: 1), at: 1)
        XCTAssertEqual(ids, ["b", "a"])
        XCTAssertEqual(screen.waitingCount, 1)
        answer(page(["a"], waiting: 2))
        XCTAssertEqual(ids, ["b", "a"])
        screen.removeFromSuperview()
        screen.reload()
        pause()
        XCTAssertEqual(asked.count, 3)
    }

    func testAProductIsAButtonOnlyWithAHandler() {
        open()
        answer(page(["a", "b"]))
        XCTAssertNil(screen.reviewViews[1].product.onTap)
        var tapped: [String] = []
        screen.onProductClick = { tapped.append($0.id) }
        screen.reviewViews[1].product.sendActions(for: .touchUpInside)
        XCTAssertEqual(tapped, ["b"])
    }

    // MARK: - The screen's code and the scroll

    func testTheCodeGoesOutOnEveryShowButNotWithoutAName() {
        open()
        XCTAssertEqual(reported, ["reviews"])
        answer(page(["a"]))
        showAgain()
        XCTAssertEqual(reported, ["reviews", "reviews"])
        screen.screenName = nil
        showAgain()
        XCTAssertEqual(reported.count, 2)
    }

    func testACancelledBackSwipeIsNotAShow() {
        let transition = FakeTransition()
        screen.attach(FakeSDK(shopId: "reviews-screen-tests"))
        screen.shows.transition = { _ in transition }
        window.addSubview(screen)
        transition.cancel()
        pause()
        XCTAssertTrue(asked.isEmpty)
        XCTAssertTrue(reported.isEmpty)
    }

    func testWithoutAScrollOfItsOwnTheHeightIsTheContents() {
        screen.isScrollEnabled = false
        screen.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(screen)
        NSLayoutConstraint.activate([
            screen.topAnchor.constraint(equalTo: window.topAnchor),
            screen.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            screen.widthAnchor.constraint(equalToConstant: 402)
        ])
        waitForALoad()
        answer(page((0..<6).map(String.init)))
        XCTAssertEqual(screen.bounds.height, screen.scroll.contentSize.height, accuracy: 0.5)
        XCTAssertGreaterThan(screen.bounds.height, 874)
    }
}
