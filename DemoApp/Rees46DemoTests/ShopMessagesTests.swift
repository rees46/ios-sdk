import XCTest
@testable import REES46

/// The demo shop's messages (`ShopMessages.swift`, compiled into this target as well): the stub of the
/// layout, the requests of the server's history and what is made of its answers, the groups by the channel,
/// the record of the read on the device, the inbox of one customer and the account's badge. The server is the
/// stub server: nothing reaches a real one.
@MainActor
final class ShopMessagesTests: XCTestCase {

    private let keys = ShopBackendKeys(shopId: "keys-shop", shopSecret: "keys-secret-31f")!
    private let phone = "+7 (900) 123-45-67"
    private let zone = TimeZone(identifier: "Europe/Moscow")!
    private var defaults: UserDefaults!
    /// 22 December 2026, 15:00 in Moscow.
    private let now = ISO8601DateFormatter().date(from: "2026-12-22T12:00:00Z")!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "shop-messages-tests")
        defaults.removePersistentDomain(forName: "shop-messages-tests")
        StubURLProtocol.install()
    }

    override func tearDown() {
        StubURLProtocol.uninstall()
        defaults.removePersistentDomain(forName: "shop-messages-tests")
        super.tearDown()
    }

    // MARK: - Helpers

    private func server() -> ShopMessagesServer {
        let now = self.now
        return ShopMessagesServer(
            keys: keys, phone: phone, session: URLSession(configuration: ShopMessagesServer.configuration),
            openings: ShopOpenings(), now: { now }, timeZone: zone
        )
    }

    private func inbox(_ source: ShopMessagesSource, read: ShopReadMessages? = nil, isCurrent: @escaping () -> Bool = { true }) -> ShopInbox {
        let now = self.now
        return ShopInbox(source: source, read: read ?? record(), isCurrent: isCurrent, now: { now }, timeZone: zone)
    }

    private func record(shop: String = "keys-shop", phone: String? = nil) -> ShopReadMessages {
        ShopReadMessages(shop: shop, phone: phone ?? self.phone, defaults: defaults)
    }

    private func answers(_ json: String, status: Int = 200) {
        StubURLProtocol.handler = { _ in StubReply(status, json: json) }
    }

    private func body(_ messages: String) -> String {
        #"{"status":"success","payload":{"messages":[\#(messages)]}}"#
    }

    private func item(_ code: String, channel: String? = nil, sent: String = "2026-12-22T11:55:00.000Z", opened: Bool = false, subject: String = "Subject", text: String = "Body") -> String {
        let channel = channel.map { #""channel":"\#($0)","# } ?? ""
        return #"{\#(channel)"type":"bulk","campaign_id":7,"code":"\#(code)","date":"2026-12-22","sent_at":"\#(sent)","subject":"\#(subject)","body":"\#(text)","url":"","statistics":{"opened":\#(opened)}}"#
    }

    /// Of this test's shop: an SDK an earlier test left may still send its own.
    private func requests(_ path: String) -> [StubRequest] { StubURLProtocol.requests(to: path, shop: "keys-shop") }

    /// A source the test fills.
    private final class Source: ShopMessagesSource {
        var all: [ShopMessageGroup] = []
        var told: [[String]] = []
        func groups() async throws -> [ShopMessageGroup] { all }
        func page(_ page: Int, of group: String) async throws -> ShopMessagesPage {
            ShopMessagesPage(messages: all.first { $0.id == group }?.messages ?? [], hasMore: false)
        }
        func opened(_ messages: [ShopMessage]) { told.append(messages.map(\.id)) }
    }

    // MARK: - The stub

    func testTheStubIsTheLayoutsThreeGroupsWithPagesOfOrders() async throws {
        let stub = ShopMessagesStub(start: now, delay: 0)
        let inbox = inbox(stub)
        let groups = try await inbox.groups()
        XCTAssertEqual(groups.map(\.title), ["Orders", "Promotions", "Bonuses"])
        XCTAssertEqual(groups.map(\.details), ["Order and return status updates", "New deals, arrivals and special offers", "Bonus accruals and write-offs"])
        XCTAssertEqual(groups.map(\.avatarView), [.info, .danger, .warning])
        XCTAssertEqual(groups.map(\.time), ["2 min ago", "25 min ago", "10:00"])
        XCTAssertTrue(groups.allSatisfy { $0.unreadCount > 0 }, "unread in every group")
        for group in stub.all.dropFirst() { XCTAssertTrue((3...6).contains(group.messages.count)) }

        var pages: [PersonalizationInboxPage] = []
        repeat { pages.append(try await inbox.page(pages.count + 1, of: "orders")) } while pages.last?.hasMore == true
        XCTAssertEqual(pages.map(\.messages.count), [20, 20, 8])
        let messages = pages.flatMap(\.messages)
        XCTAssertEqual(Set(messages.map(\.id)).count, 48)
        XCTAssertGreaterThan(Set(messages.map(\.date)).count, 4, "over several days")
        XCTAssertEqual(messages[0].date, "Today")
        XCTAssertFalse(messages[0].clickable, "no link, no button")
        let promotions = try await inbox.page(1, of: "promotions")
        XCTAssertEqual(promotions.messages.filter(\.clickable).count, 1)
        XCTAssertNotNil(inbox.link(of: "promotions-5"))
    }

    func testWithoutKeysTheInboxIsTheStubAndWithThemTheServer() async throws {
        let store = ShopSignIn(defaults: defaults)
        let customer = store.signedIn(phone: phone)
        let stub = try await ShopInbox.of(customer, keys: nil, store: store, defaults: defaults).groups()
        XCTAssertEqual(stub.count, 3)
        // Without the keys there is no shop to tell this test's requests by: by the customer.
        XCTAssertFalse(StubURLProtocol.requests.contains { $0.query["phone"] == "79001234567" }, "the stub asks no server")
        answers(body(item("a", channel: "sms")))
        let server = try await ShopInbox.of(customer, keys: keys, store: store, defaults: defaults).groups()
        XCTAssertEqual(server.map(\.id), ["sms"])
        XCTAssertEqual(requests("/notifications").count, 1)
    }

    // MARK: - The requests

    func testTheGroupsAreOneRequestOfAllTheChannelsForTwoWeeks() async throws {
        answers(body(""))
        let groups = try await server().groups()
        XCTAssertTrue(groups.isEmpty)
        let sent = try XCTUnwrap(requests("/notifications").first)
        XCTAssertEqual(requests("/notifications").count, 1)
        XCTAssertEqual(sent.method, "GET")
        XCTAssertEqual(sent.url?.host, "api.rees46.ru")
        XCTAssertEqual(sent.query, [
            "shop_id": "keys-shop", "shop_secret": "keys-secret-31f", "phone": "79001234567", "type": "bulk,chain,transactional",
            "channel": "mobile_push,web_push,email,sms,telegram,whatsapp,max,wallet", "page": "1", "limit": "50", "date_from": "2026-12-08"
        ])
        XCTAssertEqual(sent.timeout, 10)
    }

    func testAGroupsPageIsARequestOfItsChannel() async throws {
        answers(body((0..<20).map { item("c\($0)", channel: "web_push") }.joined(separator: ",")))
        let page = try await server().page(3, of: "push")
        XCTAssertTrue(page.hasMore, "a full page")
        let query = try XCTUnwrap(requests("/notifications").first?.query)
        XCTAssertEqual([query["channel"], query["page"], query["limit"]], ["mobile_push,web_push", "3", "20"])
        answers(body(item("a", channel: "sms")))
        let last = try await server().page(1, of: "sms")
        XCTAssertFalse(last.hasMore)
        XCTAssertEqual(last.messages.map(\.id), ["a"])
    }

    // MARK: - The answers

    func testTheGroupsAreTheChannelsTheNewestFirst() async throws {
        answers(body([
            item("e", channel: "email", sent: "2026-12-20T08:00:00.000Z", subject: "Sale"),
            item("w", channel: "web_push", sent: "2026-12-21T08:00:00.000Z", opened: true),
            item("m", channel: "mobile_push", sent: "2026-12-19T08:00:00.000Z"),
            item("s", channel: "sms", sent: "2026-12-22T11:59:30.000Z", subject: "", text: "Your code\\nis sent")
        ].joined(separator: ",")))
        let groups = try await inbox(server()).groups()
        XCTAssertEqual(groups.map(\.title), ["SMS", "Push notifications", "Email"])
        XCTAssertEqual(groups.map(\.details), ["Your code is sent", "Subject", "Sale"], "the subject or the text of the newest")
        XCTAssertEqual(groups.map(\.time), ["Now", "21 Dec", "20 Dec"])
        XCTAssertEqual(groups.map(\.unreadCount), [1, 1, 1], "an opened one is read")
    }

    func testWithoutAChannelAllAreOneGroupOfAllTheChannels() async throws {
        answers(body(item("a") + "," + item("b")))
        let server = server()
        let groups = try await server.groups()
        XCTAssertEqual(groups.map(\.title), ["Messages"])
        XCTAssertEqual(groups[0].messages.map(\.id), ["a", "b"])
        _ = try await server.page(1, of: groups[0].id)
        XCTAssertEqual(requests("/notifications").last?.query["channel"], "mobile_push,web_push,email,sms,telegram,whatsapp,max,wallet")
    }

    func testOneMessageWithoutAChannelMakesOneGroupOfAll() async throws {
        answers(body(item("a", channel: "sms") + "," + item("b") + "," + item("c", channel: "email")))
        let groups = try await server().groups()
        XCTAssertEqual(groups.map(\.id), ["all"])
        XCTAssertEqual(groups.first?.messages.map(\.id), ["a", "b", "c"])
    }

    func testFullPagesWithNothingToShowAreSkippedNotMoreThanThree() async throws {
        let empty = Array(repeating: #"{"code":"x","type":"bulk","channel":"max"}"#, count: 20).joined(separator: ",")
        StubURLProtocol.handler = { [body, item] request in
            StubReply(json: body(request.query["page"] == "4" ? item("old", "max", "2026-12-20T10:00:00.000Z", false, "S", "T") : empty))
        }
        let server = server()
        let page = try await server.page(2, of: "max")
        XCTAssertEqual(page.messages.map(\.id), ["old"])
        XCTAssertFalse(page.hasMore)
        XCTAssertEqual(requests("/notifications").compactMap { $0.query["page"] }, ["2", "3", "4"])

        // The feed's next page goes on after the last one read.
        let none = try await server.page(3, of: "max")
        XCTAssertEqual(none, ShopMessagesPage(messages: [], hasMore: true))
        XCTAssertEqual(requests("/notifications").dropFirst(3).compactMap { $0.query["page"] }, ["5", "6", "7", "8"])

        // Another group has its own count, and the first page starts it again.
        answers(body(item("a", channel: "max")))
        _ = try await server.page(2, of: "sms")
        _ = try await server.page(1, of: "max")
        _ = try await server.page(2, of: "max")
        XCTAssertEqual(requests("/notifications").dropFirst(7).compactMap { $0.query["page"] }, ["2", "1", "2"])
    }

    func testAMessageIsItsSubjectAndTextAndAnHTMLBodyIsNot() async throws {
        answers(body([
            item("full", text: "5 < 6, <3"),
            #"{"code":"html","type":"bulk","sent_at":"2026-12-22T10:00:00Z","subject":"Letter","body":"<!DOCTYPE html><html><body>Hi</body></html>"}"#,
            #"{"code":"nobody","type":"bulk","date":"2026-12-21","subject":"Only the subject","body":null,"url":"https://example.com/sale"}"#,
            #"{"code":"empty","type":"bulk","subject":" ","body":""}"#,
            #"{"code":"tags","type":"bulk","body":"<p class='a'>Hi</p>"}"#,
            #"{"type":"trigger","campaign_id":12,"sent_at":"2026-12-20T10:00:00.000Z","body":"No code","url":"javascript:alert(1)"}"#,
            #""not a message""#
        ].joined(separator: ",")))
        let page = try await inbox(server()).page(1, of: "all")
        XCTAssertEqual(page.messages.map(\.id), ["full", "html", "nobody", "trigger-12-2026-12-20T10:00:00.000Z"])
        XCTAssertEqual(page.messages.map(\.title), ["Subject", nil, nil, nil])
        XCTAssertEqual(page.messages.map(\.text), ["5 < 6, <3", "Letter", "Only the subject", "No code"])
        XCTAssertEqual(page.messages.map(\.time), ["5 min ago", "13:00", nil, "13:00"], "the device's time zone; a day alone has no time")
        XCTAssertEqual(page.messages.map(\.date), ["Today", "Today", "Yesterday", "20 December 2026"])
        XCTAssertEqual(page.messages.map(\.clickable), [false, false, true, false], "only a link of the web")
    }

    func testNotFoundIsEmptyAndOtherErrorsHaveNoSecretInThem() async throws {
        answers(#"{"status":"error","payload":{"message":"User is not found"}}"#, status: 404)
        let none = try await server().groups()
        XCTAssertTrue(none.isEmpty)
        let page = try await server().page(1, of: "sms")
        XCTAssertEqual(page, ShopMessagesPage(messages: [], hasMore: false))

        let cases: [(StubReply?, ShopMessagesError)] = [
            (StubReply(400, json: #"{"status":"error","payload":{"message":"Incorrect shop credentials"}}"#), .http(400)),
            (StubReply(200, json: "<html>"), .badAnswer),
            (StubReply(200, json: #"{"status":"error","payload":{"message":"Oops"}}"#), .badAnswer),
            (StubReply.noAnswer, .network(URLError.timedOut.rawValue))
        ]
        for (reply, expected) in cases {
            StubURLProtocol.handler = { _ in reply }
            do {
                _ = try await server().groups()
                XCTFail("\(expected) was expected")
            } catch {
                XCTAssertEqual(error as? ShopMessagesError, expected)
                let shown = "\(error) \(String(reflecting: error)) \((error as NSError).userInfo)"
                for secret in ["keys-secret-31f", "keys-shop", "79001234567"] { XCTAssertFalse(shown.contains(secret)) }
            }
        }
    }

    // MARK: - Read

    func testAReadMessageIsKeptOnTheDeviceAndToldToTheServerWithoutTheSecret() async throws {
        StubURLProtocol.handler = { [body, item] request in
            request.path == "/notifications"
                ? StubReply(json: body([item("a", "sms", "2026-12-22T11:00:00.000Z", false, "S", "T"), item("b", "sms", "2026-12-22T10:00:00.000Z", true, "S", "T")].joined(separator: ",")))
                : StubReply(500)
        }
        let inbox = inbox(server())
        _ = try await inbox.page(1, of: "sms")
        inbox.markRead(["a", "b", "unknown"])
        XCTAssertTrue(record().contains("a"), "before the server answers")
        XCTAssertTrue(spin(until: { !self.requests("/track/opened").isEmpty }))
        let sent = requests("/track/opened")
        XCTAssertEqual(sent.count, 1, "an opened one is not told again")
        XCTAssertEqual(sent[0].method, "POST")
        XCTAssertEqual(sent[0].body as? [String: String], ["shop_id": "keys-shop", "code": "a", "type": "bulk"])
        XCTAssertTrue(sent[0].query.isEmpty)
        inbox.markRead(["a"])
        spin(until: { false }, seconds: 0.2)
        XCTAssertEqual(requests("/track/opened").count, 1)

        let groups = try await self.inbox(server()).groups()
        XCTAssertEqual(groups.map(\.unreadCount), [0], "the server's failure changes nothing")
    }

    func testATriggersOpeningIsOfTheChain() async throws {
        answers(body(#"{"code":"t","type":"trigger","channel":"sms","sent_at":"2026-12-22T11:00:00.000Z","body":"Hi"}"#))
        let inbox = inbox(server())
        _ = try await inbox.page(1, of: "sms")
        inbox.markRead(["t"])
        let told = await eventually { !self.requests("/track/opened").isEmpty }
        XCTAssertTrue(told)
        XCTAssertEqual(requests("/track/opened").first?.body["type"] as? String, "chain")
    }

    func testMarkAllReadClearsEveryGroup() async throws {
        let inbox = inbox(ShopMessagesStub(start: now, delay: 0))
        let before = try await inbox.unreadCount()
        XCTAssertGreaterThan(before, 5)
        inbox.markAllRead()
        let groups = try await inbox.groups()
        XCTAssertEqual(groups.map(\.unreadCount), [0, 0, 0])
        let after = try await self.inbox(ShopMessagesStub(start: now.addingTimeInterval(86_400), delay: 0)).unreadCount()
        XCTAssertEqual(after, 0, "on the next launch too")
    }

    func testAnotherScreensRecordIsSeenByTheNextLoad() async throws {
        let list = inbox(ShopMessagesStub(start: now, delay: 0))
        let before = try await list.unreadCount()
        let feed = inbox(ShopMessagesStub(start: now, delay: 0))
        let page = try await feed.page(1, of: "bonuses")
        let unread = page.messages.filter(\.unread).map(\.id)
        feed.markRead(unread)
        let after = try await list.unreadCount()
        XCTAssertEqual(after, before - unread.count)
    }

    func testTheRecordIsByTheShopAndTheCustomerWithoutThePhoneAndNotOverItsLimit() {
        let mine = record()
        mine.add(["a", "b", "a"])
        XCTAssertTrue(record(phone: "89001234567").contains("a"), "the same number in another look")
        XCTAssertFalse(record(phone: "79001234568").contains("a"))
        XCTAssertFalse(record(shop: "other").contains("a"))
        let kept = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix(ShopReadMessages.prefix) }
        XCTAssertEqual(kept.count, 1)
        XCTAssertFalse("\(kept)".contains("9001234567"))
        XCTAssertEqual(defaults.stringArray(forKey: mine.key), ["a", "b"])

        mine.add((0..<600).map { "n\($0)" })
        XCTAssertEqual(defaults.stringArray(forKey: mine.key)?.count, 500)
        XCTAssertFalse(record().contains("a"), "the oldest go")
        XCTAssertTrue(record().contains("n599"))
    }

    /// Requests that stay under way until the test finishes them.
    @MainActor
    private final class HeldRequests {
        private var held: [CheckedContinuation<Void, Never>] = []
        private(set) var started = 0
        private(set) var done = 0
        var underWay: Int { held.count }

        func run() async {
            started += 1
            await withCheckedContinuation { held.append($0) }
            done += 1
        }

        func finishOne() {
            if !held.isEmpty { held.removeFirst().resume() }
        }
    }

    /// Lets the main actor go between the checks: the requests run on it, so `spin` would hold them.
    private func eventually(_ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            try? await _Concurrency.Task.sleep(nanoseconds: 5_000_000)
        }
        return condition()
    }

    func testNotMoreThanFourOpeningsGoAtOnce() async {
        let requests = HeldRequests()
        let openings = ShopOpenings()
        let request: () async -> Void = { await requests.run() }
        await openings.add(Array(repeating: request, count: 7))
        await openings.add(Array(repeating: request, count: 5))
        for done in 0..<12 {
            let expected = min(4, 12 - done)
            let full = await eventually { requests.done == done && requests.underWay == expected }
            // The time for one too many to start.
            try? await _Concurrency.Task.sleep(nanoseconds: 20_000_000)
            XCTAssertTrue(full, "\(done) are done, \(requests.underWay) under way")
            XCTAssertEqual(requests.underWay, expected, "\(done) are done")
            XCTAssertEqual(requests.started, done + expected, "the next one starts only in the place of a finished one")
            requests.finishOne()
        }
        let all = await eventually { requests.done == 12 }
        XCTAssertTrue(all, "every request went")
    }

    // MARK: - The customer

    func testTheAnswersOfAnotherCustomerReachNoScreen() async {
        let store = ShopSignIn(defaults: defaults)
        let inbox = ShopInbox.of(store.signedIn(phone: phone), keys: nil, store: store, defaults: defaults)
        let late = _Concurrency.Task { try await inbox.groups() }
        await _Concurrency.Task.yield()
        store.signedIn(phone: "79007654321")
        do {
            _ = try await late.value
            XCTFail("an error was expected")
        } catch {
            XCTAssertEqual(error as? ShopMessagesError, .signedOut)
        }
        store.signOut()
        do {
            _ = try await inbox.page(1, of: "orders")
            XCTFail("an error was expected")
        } catch {
            XCTAssertEqual(error as? ShopMessagesError, .signedOut)
        }
    }

    func testMessagesAreOnTheAccountOnlyForASignedInCustomer() {
        let screen = PersonalizationAccountScreen()
        var opened = 0
        ShopAccountState.apply(ShopCustomer(phone: phone), to: screen, onMessages: { opened += 1 }, onLogout: {})
        screen.onMessages?()
        XCTAssertEqual(opened, 1)
        ShopAccountState.apply(nil, to: screen, onMessages: { opened += 1 }, onLogout: {})
        XCTAssertNil(screen.onMessages)
    }

    func testTheBadgeIsTheLastQuestionsSumAndGoesWithTheCustomer() {
        let badge = ShopMessagesBadge()
        let anna = ShopCustomer(phone: phone)
        var shown: [Int?] = []
        var waiting: [CheckedContinuation<Int, Error>] = []
        let ask: (ShopCustomer?) -> Void = { customer in
            badge.refresh(for: customer, count: { @MainActor _ in try await withCheckedThrowingContinuation { waiting.append($0) } }, show: { shown.append($0) })
        }
        ask(anna)
        XCTAssertEqual(shown, [nil])
        XCTAssertTrue(spin(until: { waiting.count == 1 }))
        ask(anna)
        XCTAssertTrue(spin(until: { waiting.count == 2 }))
        XCTAssertEqual(shown, [nil], "the same customer keeps the badge while it is asked")
        waiting[0].resume(returning: 9)
        waiting[1].resume(returning: 4)
        XCTAssertTrue(spin(until: { shown.count == 2 }))
        XCTAssertEqual(shown, [nil, 4], "only the last question counts")

        ask(anna)
        XCTAssertTrue(spin(until: { waiting.count == 3 }))
        waiting[2].resume(throwing: ShopMessagesError.badAnswer)
        spin(until: { false }, seconds: 0.1)
        XCTAssertEqual(shown, [nil, 4], "a failure leaves it")

        ask(anna)
        XCTAssertTrue(spin(until: { waiting.count == 4 }))
        ask(nil)
        XCTAssertEqual(shown, [nil, 4, nil])
        waiting[3].resume(returning: 7)
        spin(until: { false }, seconds: 0.1)
        XCTAssertEqual(shown, [nil, 4, nil], "the late answer of a signed-out customer")
        ask(ShopCustomer(phone: "79007654321"))
        XCTAssertEqual(shown.count, 4)
        XCTAssertTrue(spin(until: { waiting.count == 5 }))
        waiting[4].resume(returning: 1)
        XCTAssertTrue(spin(until: { shown.count == 5 }))
    }

    func testTheBadgesNextQuestionCancelsTheOneBefore() {
        let badge = ShopMessagesBadge()
        var cancelled: [Int] = []
        var shown: [Int?] = []
        var asked = 0
        let ask: (ShopCustomer?) -> Void = { customer in
            badge.refresh(for: customer, count: { @MainActor _ in
                asked += 1
                let number = asked
                do {
                    try await _Concurrency.Task.sleep(nanoseconds: number == 2 ? 50_000_000 : 20_000_000_000)
                } catch {
                    cancelled.append(number)
                    throw error
                }
                return number
            }, show: { shown.append($0) })
        }
        let anna = ShopCustomer(phone: phone)
        ask(anna)
        XCTAssertTrue(spin(until: { asked == 1 }))
        ask(anna)
        XCTAssertTrue(spin(until: { cancelled == [1] }))
        XCTAssertTrue(spin(until: { shown == [nil, 2] }))
        ask(anna)
        XCTAssertTrue(spin(until: { asked == 3 }))
        ask(nil)
        XCTAssertTrue(spin(until: { cancelled == [1, 3] }), "signed out")
        XCTAssertEqual(shown, [nil, 2, nil])
    }

    // MARK: - The dates

    func testTheTextsOfTheDates() {
        let calendar = ShopMessageDates.calendar(zone)
        func ago(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(-seconds) }
        XCTAssertEqual([0, 59, 60, 3599, 3600].map { (seconds: TimeInterval) in ShopMessageDates.time(ago(seconds), now: now, calendar) }, ["Now", "Now", "1 min ago", "59 min ago", "14:00"])
        XCTAssertEqual(ShopMessageDates.time(ago(-30), now: now, calendar), "Now", "a clock behind the server's")
        XCTAssertEqual([0, 86_400, 172_800].map { (seconds: TimeInterval) in ShopMessageDates.section(ago(seconds), now: now, calendar) }, ["Today", "Yesterday", "20 December 2026"])
        XCTAssertEqual(ShopMessageDates.groupTime(ago(7200), dayOnly: false, now: now, calendar), "13:00")
        XCTAssertEqual(ShopMessageDates.groupTime(ago(86_400), dayOnly: false, now: now, calendar), "21 Dec")
        XCTAssertEqual(ShopMessageDates.groupTime(ago(400 * 86_400), dayOnly: true, now: now, calendar), "17 Nov 2025")
        // 23:30 UTC is the next day in Moscow.
        let night = ShopMessageDates.instant("2026-12-21T23:30:00.000Z")!
        XCTAssertEqual(ShopMessageDates.section(night, now: now, calendar), "Today")
    }
}
