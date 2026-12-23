import XCTest
@testable import REES46

/// The feed of a group over a scripted loader of pages: the sections of days, the old ones at the top, the
/// layout's gaps, the end of the feed on opening and a short feed at the top; the older pages — by the
/// scroll, by the room, an empty one, a failed one with its retry, the repeated ids — with what is seen
/// staying where it is; the merge on the next show; another group; `onRead`, the taps and the screen's code.
/// Nothing reaches a server.
final class PersonalizationMessageGroupScreenTests: XCTestCase {

    private struct Failed: Error {}

    private var window: UIWindow!
    private var screen: PersonalizationMessageGroupScreen!
    private var reported: [String] = []
    private var errors: [Error] = []
    private var read: [[String]] = []
    private var pending: [(page: Int, continuation: CheckedContinuation<PersonalizationInboxPage, Error>)] = []
    private var asked: [Int] = []

    override func setUp() {
        super.setUp()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 640))
        screen = PersonalizationMessageGroupScreen(group: PersonalizationInboxGroup(id: "orders", title: "Orders", details: "Details", avatarView: .info))
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.onError = { [weak self] error in self?.errors.append(error) }
        screen.onRead = { [weak self] messages in self?.read.append(messages.map(\.id)) }
        screen.loader = scripted()
    }

    override func tearDown() {
        pending.forEach { $0.continuation.resume(throwing: CancellationError()) }
        pending = []
        screen = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func scripted() -> (Int) async throws -> PersonalizationInboxPage {
        { @MainActor [weak self] page in
            try await withCheckedThrowingContinuation { continuation in
                guard let self else { return continuation.resume(throwing: CancellationError()) }
                self.asked.append(page)
                self.pending.append((page, continuation))
            }
        }
    }

    private func open() {
        screen.attach(FakeSDK(shopId: "message-group-tests"))
        window.addSubview(screen)
        window.layoutIfNeeded()
        waitForALoad()
    }

    private func waitForALoad(_ count: Int = 1, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(spin(until: { self.pending.count >= count }, seconds: 2), "the loader was not asked", file: file, line: line)
    }

    private func answer(_ messages: [PersonalizationInboxMessage], hasMore: Bool = false) {
        guard !pending.isEmpty else { return XCTFail("no load waits") }
        pending.removeFirst().continuation.resume(returning: PersonalizationInboxPage(messages: messages, hasMore: hasMore))
        pause()
    }

    private func fail() {
        guard !pending.isEmpty else { return XCTFail("no load waits") }
        pending.removeFirst().continuation.resume(throwing: Failed())
        pause()
    }

    private func pause(_ seconds: TimeInterval = 0.05) {
        spin(until: { false }, seconds: seconds)
        window.layoutIfNeeded()
    }

    private func showAgain() {
        screen.removeFromSuperview()
        window.addSubview(screen)
        window.layoutIfNeeded()
        waitForALoad()
    }

    private func message(_ number: Int, date: String = "Day", unread: Bool = false, text: String? = nil, clickable: Bool = true) -> PersonalizationInboxMessage {
        PersonalizationInboxMessage(id: "\(number)", text: text ?? "Text \(number)", title: "Title \(number)", time: "9:00", date: date, unread: unread, clickable: clickable)
    }

    /// Newest first: from `newest` down to `oldest`.
    private func messages(_ newest: Int, _ oldest: Int) -> [PersonalizationInboxMessage] {
        stride(from: newest, through: oldest, by: -1).map { message($0) }
    }

    /// The rows as short words: `d:Day`, `m:3`, `loader`, `retry`.
    private var rows: [String] {
        screen.rows.map { row in
            switch row.kind {
            case .older(let failed): return failed ? "retry" : "loader"
            case .date(let date): return "d:\(date)"
            case .message(let message): return "m:\(message.id)"
            }
        }
    }

    private var table: UITableView { screen.table }
    private var bottom: CGFloat {
        table.contentSize.height + table.adjustedContentInset.bottom - table.bounds.height
    }

    private func scroll(to y: CGFloat) {
        table.contentOffset = CGPoint(x: 0, y: y)
        table.layoutIfNeeded()
    }

    /// Where the message is on the screen, `nil` — not on it.
    private func place(_ id: String) -> CGFloat? {
        table.layoutIfNeeded()
        let cells = table.visibleCells.compactMap { $0 as? InboxMessageCell }
        return cells.first { $0.message.title == "Title \(id)" }.map { KitTest.frame($0.message, in: screen).minY }
    }

    /// Scrolls to the message: it is the first one under the title.
    private func bring(_ id: String) {
        guard let row = screen.rows.firstIndex(where: { $0.messageId == id }) else { return XCTFail("no message \(id)") }
        scroll(to: table.rectForRow(at: IndexPath(row: row, section: 0)).minY)
    }

    /// The first message with anything of it on the screen.
    private var firstInSight: String? {
        table.layoutIfNeeded()
        let paths = (table.indexPathsForVisibleRows ?? []).sorted()
        return paths.first { screen.rows[$0.row].messageId != nil && table.rectForRow(at: $0).maxY > table.contentOffset.y + 0.5 }
            .flatMap { screen.rows[$0.row].messageId }
    }

    private func bubble(_ message: PersonalizationMessage) -> CGRect {
        KitTest.views(PersonalizationMessage.Bubble.self, in: message).first.map { KitTest.frame($0, in: screen) } ?? .zero
    }

    private func retryOlder() throws {
        scroll(to: 0)
        let cell = try XCTUnwrap(table.visibleCells.compactMap { $0 as? InboxOlderCell }.first)
        XCTAssertFalse(cell.retry.isHidden)
        XCTAssertEqual(cell.retry.text, "Retry")
        cell.retry.sendActions(for: .touchUpInside)
    }

    // MARK: - The feed

    func testTheSectionsOfDaysOldAtTheTopByTheLayout() throws {
        // The whole feed fits under the title.
        window.frame.size.height = 800
        screen.frame = window.bounds
        open()
        XCTAssertFalse(screen.loaderRow.isHidden)
        XCTAssertTrue(table.isHidden)
        let long = String(repeating: "A long text of the message. ", count: 6)
        answer([message(5, date: "Today", text: long), message(4, date: "Monday"), message(3, date: "Monday"), message(2, date: "Sunday"), message(1, date: "Sunday")])
        XCTAssertEqual(rows, ["d:Sunday", "m:1", "m:2", "d:Monday", "m:3", "m:4", "d:Today", "m:5"])
        XCTAssertFalse(table.isHidden)
        XCTAssertTrue(screen.stateArea.isHidden)

        XCTAssertEqual(table.contentOffset.y, 0, accuracy: 0.5, "a short feed starts at the top")
        let shown = table.visibleCells.sorted { $0.frame.minY < $1.frame.minY }
        let frames: [CGRect] = shown.map { cell in
            if let cell = cell as? InboxDateCell { return KitTest.frame(cell.date, in: screen) }
            return (cell as? InboxMessageCell).map { bubble($0.message) } ?? .zero
        }
        XCTAssertEqual(frames.count, 8)
        XCTAssertEqual(frames[0].minY, KitTest.frame(screen.title, in: screen).maxY + 16, accuracy: 0.5)
        XCTAssertEqual(frames[0].height, 20, accuracy: 0.5)
        XCTAssertEqual(frames[0].width, 370, accuracy: 0.5)
        let gaps = zip(frames, frames.dropFirst()).map { $1.minY - $0.maxY }
        for (gap, expected) in zip(gaps, [8, 8, 16, 8, 8, 16, 8] as [CGFloat]) { XCTAssertEqual(gap, expected, accuracy: 0.5, "\(gaps)") }
        XCTAssertEqual(frames[1].minX, 16, accuracy: 0.5, "the bubble stands on the margin, the tail goes over it")
        XCTAssertLessThanOrEqual(frames[7].width, 370 * 0.85 + 0.5)
        XCTAssertGreaterThan(frames[7].height, 100, "the long text is not cut")
        let last = try XCTUnwrap(shown.last as? InboxMessageCell)
        XCTAssertEqual(last.message.bounds.height + 8, last.bounds.height, accuracy: 1, "the row is as high as the message and its gap")
        XCTAssertEqual(table.contentSize.height + table.contentInset.bottom, last.frame.maxY + 16, accuracy: 0.5)
    }

    func testAMessageWithoutADayHasNoDateAndIsApartFromTheSectionBefore() {
        open()
        answer([message(3, date: ""), message(2, date: ""), message(1, date: "Sunday")])
        XCTAssertEqual(rows, ["d:Sunday", "m:1", "m:2", "m:3"])
        XCTAssertEqual(screen.rows.map(\.top), [16, 8, 16, 8])
    }

    func testTheHeaderIsTheGroupsAndStays() {
        var backs = 0
        screen.onBack = { backs += 1 }
        open()
        answer(messages(40, 1))
        XCTAssertEqual(screen.title.text, "Orders")
        XCTAssertEqual(screen.title.details, "Details")
        XCTAssertEqual(screen.title.avatar?.initials, "O")
        XCTAssertEqual(screen.title.avatar?.view, .info)
        XCTAssertEqual(KitTest.frame(screen.title, in: screen), CGRect(x: 16, y: screen.safeAreaInsets.top, width: 370, height: 40), "over the feed, not in it")
        KitTest.visible(PersonalizationButton.self, in: screen.title).first?.sendActions(for: .touchUpInside)
        XCTAssertEqual(backs, 1)
    }

    func testTheLetterOfTheAvatarInTheTitleIsNotRead() throws {
        open()
        answer(messages(1, 1))
        let avatar = try XCTUnwrap(screen.title.avatar)
        let letter = try XCTUnwrap(KitTest.visible(UILabel.self, in: avatar).first { $0.text == "O" })
        var view: UIView? = letter
        while let current = view, current !== screen.title, !current.accessibilityElementsHidden { view = current.superview }
        XCTAssertFalse(view === screen.title, "nothing hides the letter, and the name is next to it")
        XCTAssertFalse(screen.title.accessibilityElementsHidden, "only the avatar is hidden")
    }

    func testTheTitleStandsUnderTheSafeAreaAndTheFeedRightUnderTheTitle() throws {
        // A host that gives the screen all of its height, under the status bar too.
        let host = UIViewController()
        host.additionalSafeAreaInsets = UIEdgeInsets(top: 50, left: 0, bottom: 0, right: 0)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        screen.attach(FakeSDK(shopId: "message-group-tests"))
        host.view.addSubview(screen)
        window.layoutIfNeeded()
        waitForALoad()
        let inset = screen.safeAreaInsets.top
        XCTAssertGreaterThanOrEqual(inset, 50, "the inset reaches the screen")
        XCTAssertEqual(screen.title.frame.minY, inset, accuracy: 0.5, "under the status bar, not behind it")
        XCTAssertEqual(screen.title.frame.height, 40, accuracy: 0.5)
        XCTAssertEqual(screen.stateArea.frame.minY, inset + 40, accuracy: 0.5)

        answer([message(1)])
        XCTAssertEqual(table.frame.minY, inset + 40, accuracy: 0.5)
        XCTAssertEqual(table.adjustedContentInset.top, 0, accuracy: 0.5, "the inset is not counted twice")
        XCTAssertEqual(table.contentOffset.y, 0, accuracy: 0.5)
        let date = try XCTUnwrap(table.visibleCells.compactMap { $0 as? InboxDateCell }.first)
        XCTAssertEqual(KitTest.frame(date.date, in: screen).minY, inset + 40 + 16, accuracy: 0.5)
    }

    func testALongFeedOpensAtItsEnd() {
        open()
        answer(messages(40, 1))
        XCTAssertGreaterThan(table.contentSize.height, 1000)
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5)
        XCTAssertNotNil(place("40"))
        XCTAssertLessThan(table.visibleCells.count, 15, "the rows off the screen are not built")
        // A new height keeps the end in sight.
        screen.frame.size.height = 500
        window.layoutIfNeeded()
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5)
        screen.frame.size.width = 320
        window.layoutIfNeeded()
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5)
    }

    func testAnotherWidthKeepsTheMessageInSight() throws {
        open()
        // Texts of several lines: another width is another height of every row.
        let text = String(repeating: "A long text of the message. ", count: 6)
        answer((1...40).reversed().map { message($0, text: "\(text)\($0)") })
        bring("20")
        let first = try XCTUnwrap(firstInSight)
        let before = try XCTUnwrap(place(first))
        let height = table.contentSize.height
        for width in [CGFloat(300), 402] {
            screen.frame.size.width = width
            window.layoutIfNeeded()
            if width == 300 { XCTAssertGreaterThan(table.contentSize.height, height + 400, "the rows are higher") }
            XCTAssertEqual(firstInSight, first, "\(width)")
            XCTAssertEqual(try XCTUnwrap(place(first)), before, accuracy: 1, "\(width)")
        }
        XCTAssertLessThan(table.contentOffset.y, bottom - 100)
    }

    func testNoMessagesAndAFailedFirstLoad() {
        open()
        answer([], hasMore: true)
        XCTAssertFalse(screen.emptyState.isHidden)
        XCTAssertEqual(screen.emptyState.message, "No messages here yet.")
        XCTAssertTrue(table.isHidden)
        XCTAssertFalse(screen.hasMore)
        XCTAssertEqual(asked, [1], "an empty page is the end")

        screen.group = PersonalizationInboxGroup(id: "other", title: "Other")
        waitForALoad()
        fail()
        XCTAssertFalse(screen.errorState.isHidden)
        XCTAssertEqual(screen.errorState.message, "Could not load the messages.")
        XCTAssertEqual(errors.count, 1)
        KitTest.visible(PersonalizationButton.self, in: screen.errorState).first?.sendActions(for: .touchUpInside)
        waitForALoad()
        XCTAssertFalse(screen.loaderRow.isHidden)
        answer(messages(2, 1))
        XCTAssertEqual(rows, ["d:Day", "m:1", "m:2"])
    }

    // MARK: - Older pages

    func testTheScrollToTheTopLoadsOlderPagesAndWhatIsSeenStays() throws {
        open()
        answer(messages(60, 41), hasMore: true)
        pause()
        XCTAssertEqual(asked, [1], "at the end nothing older is asked for")
        XCTAssertEqual(rows.first, "loader")

        scroll(to: 100)
        waitForALoad()
        XCTAssertEqual(asked, [1, 2])
        XCTAssertTrue(screen.isLoadingMore)
        scroll(to: 90)
        pause()
        XCTAssertEqual(asked, [1, 2], "one page at a time")
        let before = try XCTUnwrap(place("42"))
        answer(messages(40, 21), hasMore: true)
        XCTAssertEqual(try XCTUnwrap(place("42")), before, accuracy: 0.5, "the messages in sight did not move")
        XCTAssertEqual(screen.messages?.count, 40)
        XCTAssertEqual(rows.prefix(3), ["loader", "d:Day", "m:21"])
        pause()
        XCTAssertEqual(asked, [1, 2], "the next one waits for the scroll")

        scroll(to: 0)
        waitForALoad()
        let top = try XCTUnwrap(place("21"))
        answer(messages(20, 1))
        XCTAssertEqual(try XCTUnwrap(place("21")), top, accuracy: 0.5)
        XCTAssertEqual(rows.prefix(2), ["d:Day", "m:1"], "no loader at the end")
        XCTAssertFalse(screen.hasMore)
        scroll(to: 0)
        pause()
        XCTAssertEqual(asked, [1, 2, 3])
    }

    func testAPageThatFitsLoadsTheNextOnesUntilTheScreenIsFull() {
        open()
        answer(messages(60, 59), hasMore: true)
        waitForALoad()
        XCTAssertEqual(asked, [1, 2])
        answer(messages(58, 57), hasMore: true)
        waitForALoad()
        answer(messages(56, 37), hasMore: true)
        pause()
        XCTAssertEqual(asked, [1, 2, 3])
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5, "the feed is still at its end")
    }

    func testAnEmptyPageIsTheEndWhateverItSays() {
        open()
        answer(messages(3, 1), hasMore: true)
        waitForALoad()
        answer([], hasMore: true)
        pause(0.2)
        XCTAssertEqual(asked, [1, 2])
        XCTAssertFalse(screen.hasMore)
        XCTAssertEqual(rows.first, "d:Day")
    }

    func testAFailedPageIsRetriedOnlyByItsButton() throws {
        open()
        answer(messages(60, 41), hasMore: true)
        scroll(to: 0)
        waitForALoad()
        let before = try XCTUnwrap(place("41"))
        fail()
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(rows.first, "retry")
        XCTAssertEqual(try XCTUnwrap(place("41")), before, accuracy: 0.5)
        scroll(to: 50)
        scroll(to: 0)
        pause(0.2)
        XCTAssertEqual(asked, [1, 2], "it is not repeated by itself")

        try retryOlder()
        waitForALoad()
        XCTAssertEqual(asked, [1, 2, 2])
        XCTAssertEqual(rows.first, "loader")
        answer(messages(40, 21))
        XCTAssertEqual(screen.messages?.count, 40)
        XCTAssertEqual(errors.count, 1)
    }

    func testRepeatedIdsAreShownOnce() {
        open()
        answer(messages(5, 3) + [message(3)], hasMore: true)
        waitForALoad()
        answer(messages(4, 1))
        XCTAssertEqual(rows, ["d:Day", "m:1", "m:2", "m:3", "m:4", "m:5"])
    }

    func testAHostThatGivesTheSamePageForeverIsStopped() {
        open()
        answer(messages(3, 1), hasMore: true)
        for _ in 0..<5 {
            waitForALoad()
            answer(messages(3, 1), hasMore: true)
        }
        pause(0.2)
        XCTAssertEqual(asked, [1, 2, 3, 4, 5, 6])
        XCTAssertFalse(screen.hasMore)
    }

    func testFourPagesOfRepeatsDoNotHideTheOnesAfterThem() {
        open()
        answer(messages(13, 11), hasMore: true)
        for _ in 0..<4 {
            waitForALoad()
            answer(messages(13, 11), hasMore: true)
        }
        waitForALoad()
        answer(messages(11, 10), hasMore: true)
        XCTAssertEqual(rows, ["loader", "d:Day", "m:10", "m:11", "m:12", "m:13"])
        // The count starts again.
        waitForALoad()
        answer(messages(13, 11), hasMore: true)
        waitForALoad()
        answer(messages(9, 9))
        XCTAssertEqual(asked, [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(rows.prefix(2), ["d:Day", "m:9"])
    }

    // MARK: - The next show

    func testTheNextShowMergesTheFirstPageAndStaysAtTheEnd() {
        open()
        answer(messages(40, 21), hasMore: true)
        showAgain()
        XCTAssertEqual(asked, [1, 1])
        XCTAssertFalse(table.isHidden, "the feed stays while it loads")
        answer([message(42), message(41), message(40, text: "Changed")] + messages(39, 23), hasMore: true)
        XCTAssertEqual(screen.messages?.map(\.id), (21...42).reversed().map(String.init))
        XCTAssertEqual(screen.messages?[2].text, "Changed")
        XCTAssertTrue(screen.hasMore)
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5, "the customer at the end sees the new ones")
        XCTAssertNotNil(place("42"))

        scroll(to: 0)
        waitForALoad()
        XCTAssertEqual(asked, [1, 1, 2], "the pages go on")
    }

    func testTheNextShowDoesNotMoveAFeedScrolledUp() throws {
        open()
        answer(messages(40, 1))
        scroll(to: 900)
        let seen = try XCTUnwrap((1...40).first { (place("\($0)") ?? 0) > screen.title.frame.maxY + 20 })
        let before = try XCTUnwrap(place("\(seen)"))
        showAgain()
        answer(messages(45, 26))
        XCTAssertEqual(screen.messages?.count, 45)
        XCTAssertEqual(try XCTUnwrap(place("\(seen)")), before, accuracy: 0.5)
        XCTAssertNil(place("45"))
    }

    func testTheNextShowIsTheTruthForItsPart() throws {
        open()
        answer(messages(40, 21), hasMore: true)
        showAgain()
        // 35 is deleted, so the page reaches one message further.
        answer(messages(40, 20).filter { $0.id != "35" }, hasMore: true)
        XCTAssertEqual(screen.messages?.map(\.id), (20...40).reversed().filter { $0 != 35 }.map(String.init))
        XCTAssertEqual(rows.prefix(4), ["loader", "d:Day", "m:20", "m:21"], "in its place, not at the bottom as a new one")
        XCTAssertFalse(rows.contains("m:35"))
        XCTAssertTrue(screen.hasMore)

        // The first message in sight is deleted: the next one stays where it was.
        bring("27")
        XCTAssertEqual(firstInSight, "27")
        let before = try XCTUnwrap(place("28"))
        showAgain()
        answer(messages(40, 19).filter { $0.id != "35" && $0.id != "27" }, hasMore: true)
        XCTAssertEqual(try XCTUnwrap(place("28")), before, accuracy: 0.5)
        XCTAssertNil(place("27"))
    }

    func testAfterADeletionTheNextOlderPageMissesNothing() throws {
        try deleteOneOfThreePages(olderInFlight: false)
    }

    func testAfterADeletionAnOlderPageOnItsWayIsAskedAgain() throws {
        try deleteOneOfThreePages(olderInFlight: true)
    }

    /// A message of the first page is deleted while three are loaded: the host's pages moved by one, and its
    /// page 4 now begins after a message no loaded page had.
    private func deleteOneOfThreePages(olderInFlight: Bool) throws {
        open()
        answer(messages(100, 81), hasMore: true)
        for oldest in [61, 41] {
            scroll(to: 0)
            waitForALoad()
            answer(messages(oldest + 19, oldest), hasMore: true)
        }
        XCTAssertEqual(asked, [1, 2, 3])
        if olderInFlight {
            scroll(to: 0)
            waitForALoad()
        }
        showAgain()
        waitForALoad(olderInFlight ? 2 : 1)
        let first = try XCTUnwrap(pending.firstIndex { $0.page == 1 })
        pending.remove(at: first).continuation.resume(
            returning: PersonalizationInboxPage(messages: messages(100, 80).filter { $0.id != "90" }, hasMore: true)
        )
        pause()
        scroll(to: 0)
        XCTAssertTrue(spin(until: { self.asked.last == 3 }, seconds: 2), "the last page once more")
        if olderInFlight {
            // The page asked for before the deletion was seen: it misses 40.
            XCTAssertEqual(pending.first?.page, 4)
            answer(messages(39, 20), hasMore: true)
        }
        XCTAssertEqual(pending.map(\.page), [3])
        answer(messages(59, 40), hasMore: true)
        scroll(to: 0)
        waitForALoad()
        XCTAssertEqual(asked.last, 4)
        answer(messages(39, 20))
        XCTAssertEqual(screen.messages?.map(\.id), (20...100).reversed().filter { $0 != 90 }.map(String.init))
        XCTAssertFalse(screen.isLoadingMore)
        XCTAssertEqual(rows.first, "d:Day", "no loader is left")
    }

    /// The host answered page 2 before the deletion: after it page 3 would begin past 60.
    func testAfterADeletionPageTwoOnItsWayIsAskedAgain() throws {
        open()
        answer(messages(100, 81), hasMore: true)
        scroll(to: 0)
        waitForALoad()
        showAgain()
        waitForALoad(2)
        XCTAssertEqual(pending.map(\.page), [2, 1])
        pending.remove(at: 1).continuation.resume(
            returning: PersonalizationInboxPage(messages: messages(100, 80).filter { $0.id != "90" }, hasMore: true)
        )
        pause()
        scroll(to: 0)
        waitForALoad(2)
        XCTAssertEqual(pending.map(\.page), [2, 2])
        answer(messages(80, 61), hasMore: true)
        XCTAssertEqual(screen.messages?.last?.id, "80", "the first answer is dropped")
        XCTAssertTrue(screen.isLoadingMore)
        answer(messages(79, 60), hasMore: true)
        scroll(to: 0)
        waitForALoad()
        XCTAssertEqual(asked, [1, 2, 1, 2, 3])
        answer(messages(59, 40))
        XCTAssertEqual(screen.messages?.map(\.id), (40...100).reversed().filter { $0 != 90 }.map(String.init))
        XCTAssertFalse(screen.isLoadingMore)
        XCTAssertEqual(rows.first, "d:Day", "no loader is left")
    }

    /// Two pages of "Today" and "Yesterday", and the first of them after midnight.
    private func openTwoPages() {
        open()
        answer((31...40).reversed().map { message($0, date: "Today") } + (21...30).reversed().map { message($0, date: "Yesterday") }, hasMore: true)
        scroll(to: 0)
        waitForALoad()
        answer((1...20).reversed().map { message($0, date: "Yesterday") })
        XCTAssertEqual(screen.messages?.count, 40)
    }

    private var afterMidnight: [PersonalizationInboxMessage] {
        (31...40).reversed().map { message($0, date: "Yesterday") } + (21...30).reversed().map { message($0, date: "21 December 2026") }
    }

    func testAfterMidnightTheFeedStartsAgainWithTheNewDays() {
        openTwoPages()
        scroll(to: bottom)
        showAgain()
        answer(afterMidnight, hasMore: true)
        XCTAssertEqual(rows.filter { $0.hasPrefix("d:") }, ["d:21 December 2026", "d:Yesterday"])
        XCTAssertEqual(screen.messages?.map(\.id), (21...40).reversed().map(String.init))
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5, "the end stays the end")
        scroll(to: 0)
        waitForALoad()
        XCTAssertEqual(asked, [1, 2, 1, 2], "the pages start again")
    }

    func testAfterMidnightTheMessageInSightStaysWhileThePageHasIt() throws {
        openTwoPages()
        bring("28")
        let before = try XCTUnwrap(place("28"))
        showAgain()
        answer(afterMidnight, hasMore: true)
        XCTAssertEqual(try XCTUnwrap(place("28")), before, accuracy: 0.5)
    }

    func testAfterMidnightAMessageThePageHasNotGivesTheEnd() {
        openTwoPages()
        bring("3")
        showAgain()
        answer(afterMidnight, hasMore: true)
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5)
        XCTAssertNotNil(place("40"))
    }

    func testWithNothingInCommonTheFeedStartsAgain() {
        open()
        answer(messages(40, 21), hasMore: true)
        scroll(to: 0)
        waitForALoad()
        showAgain()
        waitForALoad(2)
        XCTAssertEqual(pending.map(\.page), [2, 1])
        pending.remove(at: 1).continuation.resume(returning: PersonalizationInboxPage(messages: messages(90, 71), hasMore: true))
        pause()
        XCTAssertEqual(screen.messages?.map(\.id), (71...90).reversed().map(String.init))
        XCTAssertEqual(table.contentOffset.y, bottom, accuracy: 0.5)
        // The page asked for the old feed is not its page.
        answer(messages(20, 1))
        XCTAssertEqual(screen.messages?.count, 20)
        scroll(to: 0)
        waitForALoad()
        XCTAssertEqual(asked.last, 2, "the pages start again")
    }

    func testAFailedReloadOnlyTellsTheHost() {
        open()
        answer(messages(3, 1))
        showAgain()
        fail()
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(rows, ["d:Day", "m:1", "m:2", "m:3"])
        XCTAssertTrue(screen.errorState.isHidden)
    }

    func testAMergeIsThePageAndWhatIsOlderThanIt() {
        let feed = messages(5, 1)
        XCTAssertEqual(InboxFeed.merge([message(6), message(5), message(9), message(3), message(6)], into: feed)?.messages.map(\.id), ["6", "5", "9", "3", "2", "1"])
        XCTAssertEqual(InboxFeed.merge([message(5), message(3)], into: feed)?.removed, true, "4 is gone")
        XCTAssertEqual(InboxFeed.merge([message(6), message(5), message(4)], into: feed)?.removed, false, "3 is only older")
        XCTAssertNil(InboxFeed.merge([message(6), message(5, date: "Yesterday")], into: feed), "another day")
        XCTAssertNil(InboxFeed.merge([message(8)], into: feed))
        XCTAssertNil(InboxFeed.merge([], into: feed))
    }

    // MARK: - Another group

    func testAnotherGroupStartsAgainAndDropsTheAnswersOfTheFirst() {
        open()
        screen.group = PersonalizationInboxGroup(id: "bonuses", title: "Bonuses")
        var other: [Int] = []
        // The new group's loader comes right after the group: it is the one asked.
        screen.loader = { @MainActor page in
            other.append(page)
            return PersonalizationInboxPage(messages: [PersonalizationInboxMessage(id: "b", text: "B", date: "Today", unread: true)])
        }
        XCTAssertTrue(spin(until: { self.screen.messages != nil }))
        XCTAssertEqual(other, [1])
        XCTAssertEqual(asked, [1])
        XCTAssertEqual(screen.title.text, "Bonuses")
        XCTAssertNil(screen.title.details)
        answer(messages(5, 1))
        XCTAssertEqual(rows, ["d:Today", "m:b"], "the late answer of the first group is dropped")

        // The same group with new data is only a new title.
        screen.group = PersonalizationInboxGroup(id: "bonuses", title: "Bonuses 2")
        pause()
        XCTAssertEqual(screen.title.text, "Bonuses 2")
        XCTAssertEqual(rows, ["d:Today", "m:b"])
        XCTAssertEqual(other, [1])
    }

    func testAnotherInstanceStartsAgainAndTheFirstOneDoesNot() {
        open()
        answer(messages(3, 1))
        screen.attach(FakeSDK(shopId: "message-group-other"))
        XCTAssertNil(screen.messages)
        waitForALoad()
        XCTAssertEqual(asked, [1, 1])
    }

    // MARK: - Read, taps, the code

    func testTheUnreadGoToTheHostOnceForEveryPage() {
        open()
        answer([message(4, unread: true), message(3), message(2, unread: true)], hasMore: true)
        waitForALoad()
        XCTAssertEqual(read, [["4", "2"]])
        answer([message(2, unread: true), message(1, unread: true)])
        XCTAssertEqual(read, [["4", "2"], ["1"]])
        showAgain()
        answer([message(5, unread: true), message(4, unread: true)])
        XCTAssertEqual(read, [["4", "2"], ["1"], ["5"]], "the old ones are not told again")
    }

    func testTheUnreadAreToldOnlyOnTheScreen() {
        open()
        screen.removeFromSuperview()
        answer([message(1, unread: true)])
        XCTAssertTrue(read.isEmpty, "the answer came off the screen")
        showAgain()
        pause()
        XCTAssertEqual(read, [["1"]])
    }

    func testAHandlerOfReadSetLaterGetsWhatIsOnTheScreen() {
        let handler = screen.onRead
        screen.onRead = nil
        open()
        answer([message(1, unread: true)])
        screen.onRead = handler
        XCTAssertTrue(read.isEmpty, "not in the middle of the host's call")
        pause()
        XCTAssertEqual(read, [["1"]])
    }

    func testAMessageIsAButtonOnlyWithAHandlerAndClickable() throws {
        open()
        answer([message(2, clickable: false), message(1)])
        let shown = { self.table.visibleCells.compactMap { ($0 as? InboxMessageCell)?.message } }
        XCTAssertEqual(shown().map(\.accessibilityTraits), [.staticText, .staticText])
        XCTAssertFalse(shown()[0].accessibilityActivate())
        var tapped: [String] = []
        screen.onMessageClick = { tapped.append($0.id) }
        table.layoutIfNeeded()
        XCTAssertEqual(shown().map(\.accessibilityTraits), [.button, .staticText])
        XCTAssertEqual(shown()[0].accessibilityLabel, "Title 1, Text 1, 9:00", "one element")
        XCTAssertTrue(shown()[0].isAccessibilityElement)
        XCTAssertTrue(shown()[0].accessibilityActivate())
        XCTAssertFalse(shown()[1].accessibilityActivate())
        XCTAssertEqual(tapped, ["1"])
    }

    func testEveryShowReportsTheCode() {
        open()
        XCTAssertEqual(reported, ["message_group"])
        showAgain()
        XCTAssertEqual(reported, ["message_group", "message_group"])
        screen.screenName = ""
        showAgain()
        XCTAssertEqual(reported.count, 2)
    }

    /// The load is not answered until the end: a load that held the screen would keep it alive.
    func testTheScreenIsReleasedWithALoadUnderWay() {
        for older in [false, true] {
            weak var released: PersonalizationMessageGroupScreen?
            // UIKit autoreleases a view it lays out or removes: without a pool of its own it lives to the
            // end of the test.
            autoreleasepool {
                let own = PersonalizationMessageGroupScreen(group: PersonalizationInboxGroup(id: "orders", title: "Orders"))
                released = own
                own.screenName = nil
                own.loader = scripted()
                own.frame = window.bounds
                window.addSubview(own)
                window.layoutIfNeeded()
                waitForALoad()
                if older {
                    answer(messages(3, 1), hasMore: true)
                    waitForALoad()
                    XCTAssertTrue(own.isLoadingMore)
                }
                own.removeFromSuperview()
            }
            XCTAssertTrue(spin(until: { released == nil }, seconds: 2), older ? "with an older page" : "with the first page")
            XCTAssertEqual(pending.map(\.page), [older ? 2 : 1], "the load is still under way")
            pending.forEach { $0.continuation.resume(throwing: CancellationError()) }
            pending = []
        }
    }
}
