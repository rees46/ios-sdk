import XCTest
@testable import REES46

/// The groups' screen over a scripted loader of the host: the loader, the cards by the layout, no messages,
/// a failed load and its retry, a load on every show, "Mark all as read" — when its button is there, one call
/// at a time, the badges after a success and a failure, an answer after the screen was left — and the
/// screen's code for popups v3. Nothing reaches a server.
final class PersonalizationMessagesScreenTests: XCTestCase {

    private struct Failed: Error {}

    private var window: UIWindow!
    private var screen: PersonalizationMessagesScreen!
    private var reported: [String] = []
    private var errors: [Error] = []
    private var toasts: [String] = []
    private var pending: [CheckedContinuation<[PersonalizationInboxGroup], Error>] = []
    private var reading: [CheckedContinuation<Void, Error>] = []
    private var loads = 0
    private var reads = 0

    override func setUp() {
        super.setUp()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        screen = PersonalizationMessagesScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.showToast = { [weak self] text in self?.toasts.append(text) }
        screen.onError = { [weak self] error in self?.errors.append(error) }
        screen.loader = { @MainActor [weak self] in
            try await withCheckedThrowingContinuation { continuation in
                guard let self else { return continuation.resume(returning: []) }
                self.loads += 1
                self.pending.append(continuation)
            }
        }
    }

    override func tearDown() {
        pending.forEach { $0.resume(throwing: CancellationError()) }
        reading.forEach { $0.resume(throwing: CancellationError()) }
        pending = []
        reading = []
        screen = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func open() {
        screen.attach(FakeSDK(shopId: "messages-screen-tests"))
        window.addSubview(screen)
        window.layoutIfNeeded()
        waitForALoad()
    }

    private func waitForALoad(_ count: Int = 1) {
        XCTAssertTrue(spin(until: { self.pending.count >= count }), "the loader was not asked")
    }

    private func answer(_ groups: [PersonalizationInboxGroup]) {
        guard !pending.isEmpty else { return XCTFail("no load waits") }
        pending.removeFirst().resume(returning: groups)
        settle()
    }

    private func fail() {
        guard !pending.isEmpty else { return XCTFail("no load waits") }
        pending.removeFirst().resume(throwing: Failed())
        settle()
    }

    private func settle() {
        spin(until: { !self.screen.isLoading }, seconds: 2)
        window.layoutIfNeeded()
    }

    private func pause() {
        spin(until: { false }, seconds: 0.1)
        window.layoutIfNeeded()
    }

    private func showAgain() {
        screen.removeFromSuperview()
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func group(_ id: String, unread: Int = 0, details: String? = "Details", image: String? = nil) -> PersonalizationInboxGroup {
        PersonalizationInboxGroup(id: id, title: "Group \(id)", details: details, time: "Now", unreadCount: unread, imageUrl: image, avatarView: .info)
    }

    private func readsAll() {
        screen.onReadAll = { @MainActor [weak self] in
            try await withCheckedThrowingContinuation { continuation in
                guard let self else { return continuation.resume() }
                self.reads += 1
                self.reading.append(continuation)
            }
        }
        window.layoutIfNeeded()
    }

    private var readAll: PersonalizationButton? {
        KitTest.visible(PersonalizationButton.self, in: screen.title).first { $0 === screen.readAllButton }
    }

    private func tapReadAll() {
        readAll?.sendActions(for: .touchUpInside)
        XCTAssertTrue(spin(until: { !self.reading.isEmpty }), "onReadAll was not called")
    }

    private var badges: [Int] { screen.cards.map(\.unreadCount) }

    private func shows(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let shown = current, shown !== screen {
            if shown.isHidden { return false }
            current = shown.superview
        }
        return true
    }

    // MARK: - Loads

    func testTheLoaderThenTheCardsInTheHostsOrderByTheLayout() {
        open()
        XCTAssertEqual(loads, 1)
        XCTAssertTrue(shows(screen.loaderRow))
        XCTAssertFalse(shows(screen.listBox))

        answer([group("b", unread: 5, details: "One"), group("a"), group("c", unread: 2)])
        XCTAssertFalse(shows(screen.stateArea))
        XCTAssertEqual(screen.cards.map(\.title), ["Group b", "Group a", "Group c"])
        XCTAssertEqual(badges, [5, 0, 2])
        XCTAssertEqual(screen.cards[0].avatar.initials, "G", "the first letter of the title")
        XCTAssertEqual(screen.cards[0].avatar.view, .info)
        let frames = screen.cards.map { KitTest.frame($0, in: screen) }
        XCTAssertEqual(frames[0].minY - KitTest.frame(screen.title, in: screen).maxY, 16, accuracy: 0.5, "16 under the title")
        XCTAssertEqual(frames[0].minX, 16, accuracy: 0.5)
        XCTAssertEqual(frames[0].width, 370, accuracy: 0.5)
        XCTAssertEqual(frames[1].minY - frames[0].maxY, 8, accuracy: 0.5, "8 between the cards")
        XCTAssertEqual(screen.title.text, "Messages")
    }

    func testNoMessagesAreTheStateWithoutAButton() {
        open()
        answer([])
        XCTAssertTrue(shows(screen.emptyState))
        XCTAssertEqual(screen.emptyState.message, "You have no messages yet.")
        XCTAssertNotNil(screen.emptyState.icon)
        XCTAssertTrue(KitTest.visible(PersonalizationButton.self, in: screen.emptyState).isEmpty)
        XCTAssertFalse(shows(screen.listBox))
        XCTAssertGreaterThan(screen.stateArea.bounds.height, 500, "in the middle of what is left")
    }

    func testAFailedFirstLoadIsTheErrorAndRetryLoadsAgain() {
        open()
        fail()
        XCTAssertTrue(shows(screen.errorState))
        XCTAssertEqual(screen.errorState.message, "Could not load the messages.")
        XCTAssertEqual(errors.count, 1)
        KitTest.visible(PersonalizationButton.self, in: screen.errorState).first?.sendActions(for: .touchUpInside)
        waitForALoad()
        XCTAssertTrue(shows(screen.loaderRow))
        answer([group("a")])
        XCTAssertEqual(screen.cards.count, 1)
        XCTAssertFalse(shows(screen.errorState))
    }

    func testEveryShowLoadsAgainTheListStaysAndAFailureOnlyTellsTheHost() {
        open()
        answer([group("a", unread: 3)])
        let card = screen.cards[0]
        showAgain()
        waitForALoad()
        XCTAssertEqual(loads, 2)
        XCTAssertTrue(shows(screen.listBox))
        fail()
        XCTAssertTrue(shows(screen.listBox))
        XCTAssertEqual(errors.count, 1)

        showAgain()
        waitForALoad()
        answer([group("a", unread: 1)])
        XCTAssertEqual(badges, [1])
        XCTAssertTrue(screen.cards[0] === card, "the same group keeps its card")
    }

    func testAnAnswerOfAnEarlierLoadIsDropped() {
        open()
        showAgain()
        waitForALoad(2)
        pending.removeFirst().resume(returning: [group("old")])
        pause()
        XCTAssertNil(screen.groups)
        answer([group("new")])
        XCTAssertEqual(screen.groups?.map(\.id), ["new"])
    }

    func testAPictureLoadsOnceWhileTheGroupIsTheSame() {
        var urls: [String] = []
        screen.imageLoader = { _, url in urls.append(url) }
        open()
        answer([group("a", unread: 1, image: "https://example.com/a.png")])
        XCTAssertEqual(urls, ["https://example.com/a.png"])
        showAgain()
        waitForALoad()
        answer([group("a", image: "https://example.com/a.png")])
        XCTAssertEqual(urls.count, 1, "a new badge does not load the picture again")
        XCTAssertEqual(badges, [0])
    }

    func testAGroupIsTappedOnlyWithAHandler() {
        open()
        answer([group("a"), group("b")])
        XCTAssertNil(screen.cards[1].onTap)
        var tapped: [String] = []
        screen.onGroupClick = { tapped.append($0.id) }
        screen.cards[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(tapped, ["b"])
        XCTAssertEqual(screen.cards[1].accessibilityTraits, .button)
    }

    // MARK: - Mark all as read

    func testTheButtonIsThereOnlyWithAHandlerAndUnreadMessages() {
        open()
        answer([group("a", unread: 1)])
        XCTAssertNil(readAll, "no handler")
        readsAll()
        XCTAssertNotNil(readAll)
        XCTAssertEqual(readAll?.accessibilityLabel, "Mark all as read")
        let frame = KitTest.frame(screen.readAllButton, in: screen)
        XCTAssertEqual(frame.size, CGSize(width: 40, height: 40))
        XCTAssertEqual(frame.maxX, 386, accuracy: 0.5)
        showAgain()
        waitForALoad()
        answer([group("a")])
        XCTAssertNil(readAll, "nothing unread")
    }

    func testASuccessClearsTheBadgesAtOnceAndLoadsAgain() {
        readsAll()
        open()
        answer([group("a", unread: 5), group("b", unread: 1)])
        tapReadAll()
        XCTAssertTrue(screen.isReadingAll)
        XCTAssertEqual(readAll?.isEnabled, false)
        XCTAssertEqual(badges, [5, 1], "not before the answer")
        screen.readAllButton.sendActions(for: .touchUpInside)
        pause()
        XCTAssertEqual(reads, 1, "one call at a time")

        reading.removeFirst().resume()
        XCTAssertTrue(spin(until: { !self.screen.isReadingAll }))
        XCTAssertEqual(badges, [0, 0], "before the load answers")
        XCTAssertNil(readAll)
        waitForALoad()
        XCTAssertEqual(loads, 2)
        answer([group("a"), group("b", unread: 2)])
        XCTAssertEqual(badges, [0, 2])
        XCTAssertEqual(readAll?.isEnabled, true)
        XCTAssertTrue(toasts.isEmpty)
    }

    func testAnAnswerOfALoadBegunBeforeTheSuccessDoesNotBringTheBadgesBack() {
        readsAll()
        open()
        answer([group("a", unread: 5)])
        showAgain()
        waitForALoad()
        tapReadAll()
        reading.removeFirst().resume()
        waitForALoad(2)
        pending.removeFirst().resume(returning: [group("a", unread: 5)])
        pause()
        XCTAssertEqual(badges, [0])
        answer([group("a")])
        XCTAssertEqual(badges, [0])
    }

    func testAFailureIsAToastAndTheBadgesStay() {
        readsAll()
        open()
        answer([group("a", unread: 5)])
        tapReadAll()
        reading.removeFirst().resume(throwing: Failed())
        XCTAssertTrue(spin(until: { !self.screen.isReadingAll }))
        XCTAssertEqual(toasts, ["Could not mark the messages as read. Try again."])
        XCTAssertEqual(badges, [5])
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(readAll?.isEnabled, true)
        XCTAssertEqual(loads, 1)
    }

    func testAnAnswerAfterTheScreenWasLeftIsDropped() {
        readsAll()
        open()
        answer([group("a", unread: 5)])
        tapReadAll()
        screen.removeFromSuperview()
        reading.removeFirst().resume(throwing: Failed())
        XCTAssertTrue(spin(until: { !self.screen.isReadingAll }))
        XCTAssertTrue(toasts.isEmpty, "no toast")
        XCTAssertTrue(errors.isEmpty)

        window.addSubview(screen)
        waitForALoad()
        answer([group("a", unread: 5)])
        tapReadAll()
        screen.removeFromSuperview()
        reading.removeFirst().resume()
        XCTAssertTrue(spin(until: { !self.screen.isReadingAll }))
        XCTAssertEqual(badges, [5], "no zeros: the next show loads")
        XCTAssertEqual(loads, 2, "off the screen nothing loads")
    }

    func testASuccessOfAnEarlierStayOnlyLoadsAgain() {
        readsAll()
        open()
        answer([group("a", unread: 5)])
        tapReadAll()
        showAgain()
        waitForALoad()
        answer([group("a", unread: 5)])
        XCTAssertEqual(readAll?.isEnabled, false, "the first call still goes: no second one")
        reading.removeFirst().resume()
        waitForALoad()
        XCTAssertEqual(badges, [5], "its answer is not this show's")
        answer([group("a")])
        XCTAssertEqual(badges, [0])
    }

    // MARK: - Texts, the code of the screen, the nested mode

    func testTheTextsAreTheHostsAndAnEmptyOneIsTheDefault() {
        screen.titleText = "Сообщения"
        screen.readAllText = "Прочитать все"
        screen.emptyText = "Пусто"
        screen.errorText = "Ошибка"
        screen.retryText = "Ещё раз"
        screen.unreadLabel = { "\($0) новых" }
        XCTAssertEqual(screen.title.text, "Сообщения")
        XCTAssertEqual(screen.readAllButton.accessibilityLabel, "Прочитать все")
        XCTAssertEqual(screen.emptyState.message, "Пусто")
        XCTAssertEqual([screen.errorState.message, screen.errorState.actionText], ["Ошибка", "Ещё раз"])
        open()
        answer([group("a", unread: 2)])
        XCTAssertEqual(screen.cards[0].accessibilityLabel, "Group a, Details, Now, 2 новых")
        screen.titleText = ""
        XCTAssertEqual(screen.title.text, "Messages")
    }

    func testEveryShowReportsTheCodeAndNilReportsNothing() {
        open()
        XCTAssertEqual(reported, ["messages"])
        showAgain()
        XCTAssertEqual(reported, ["messages", "messages"])
        screen.screenName = nil
        showAgain()
        XCTAssertEqual(reported.count, 2)
    }

    func testACancelledBackSwipeIsNoShow() {
        let transition = FakeTransition()
        screen.attach(FakeSDK(shopId: "messages-screen-tests"))
        screen.shows.transition = { _ in transition }
        window.addSubview(screen)
        pause()
        XCTAssertEqual(loads, 0)
        transition.cancel()
        pause()
        XCTAssertEqual(loads, 0)
        XCTAssertTrue(reported.isEmpty)
    }

    func testWithoutAScrollOfItsOwnTheHeightIsTheContents() {
        screen.isScrollEnabled = false
        screen.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(screen)
        NSLayoutConstraint.activate([
            screen.topAnchor.constraint(equalTo: window.topAnchor), screen.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            screen.widthAnchor.constraint(equalToConstant: 402)
        ])
        waitForALoad()
        answer([group("a"), group("b")])
        let last = KitTest.frame(screen.cards[1], in: screen)
        XCTAssertEqual(screen.bounds.height, last.maxY + 16, accuracy: 0.5)
    }
}
