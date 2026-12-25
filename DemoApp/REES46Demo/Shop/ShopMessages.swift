import CryptoKit
import Foundation
import REES46

/// The account's messages of the demo: the mailings the shop has sent to the customer. The kit's screens
/// (`PersonalizationMessagesScreen`, `PersonalizationMessageGroupScreen`) take ready data; this file is the
/// demo's "shop backend" that gives it, next to the codes of the login (`ShopAuthCodes`): a stub without the
/// local keys, REES46's `GET /notifications` with them (`ShopMessagesServer`), and on the device what the
/// customer has read (`ShopReadMessages`).

/// A message as the source gives it; the texts of the dates are the inbox's.
struct ShopMessage: Equatable {
    var id: String
    /// For `track/opened`; `nil` — it has none, it is read on the device only.
    var code: String?
    var type: String = "bulk"
    var title: String?
    var text: String
    var sentAt: Date?
    /// The server gave the day only: no time on the message.
    var dayOnly = false
    var link: URL?
    /// The server counts it as opened.
    var opened = false
}

/// A group as the source gives it: the title, the avatar's background and its newest messages.
struct ShopMessageGroup: Equatable {
    var id: String
    var title: String
    /// The stub's own line under the title; `nil` — the newest message.
    var details: String?
    var view: PersonalizationAvatar.View = .neutral
    /// Newest first.
    var messages: [ShopMessage]
}

/// A page of a group's messages, newest first.
struct ShopMessagesPage: Equatable {
    var messages: [ShopMessage]
    var hasMore: Bool
}

/// Where the messages come from.
protocol ShopMessagesSource {
    func groups() async throws -> [ShopMessageGroup]
    /// Pages from 1, 1 — the newest.
    func page(_ page: Int, of group: String) async throws -> ShopMessagesPage
    /// The customer has seen the messages; best effort, answers at once.
    func opened(_ messages: [ShopMessage])
}

/// An error of the messages and of the reviews. No text of the server and no address: the address has the secret and the phone.
enum ShopMessagesError: Error, Equatable {
    case http(Int)
    case network(Int)
    case badAnswer
    /// Another customer or none is signed in now.
    case signedOut
}

// MARK: - The stub

/// The layout's three groups without a server: Orders has 48 messages over a week, so its pages of 20 are
/// seen, the others a few. The dates count back from `start`, so "2 min ago" is there on every launch; the
/// ids do not depend on it, and what was read stays read.
struct ShopMessagesStub: ShopMessagesSource {

    static let pageSize = 20
    /// The launch: the pages of one launch have the same dates.
    private static let launch = Date()

    var start = ShopMessagesStub.launch
    var delay: TimeInterval = 0.4

    func groups() async throws -> [ShopMessageGroup] {
        try await pause()
        return all
    }

    func page(_ page: Int, of group: String) async throws -> ShopMessagesPage {
        try await pause()
        let messages = all.first { $0.id == group }?.messages ?? []
        let from = max(0, page - 1) * Self.pageSize
        return ShopMessagesPage(messages: Array(messages.dropFirst(from).prefix(Self.pageSize)), hasMore: messages.count > from + Self.pageSize)
    }

    func opened(_ messages: [ShopMessage]) {}

    private func pause() async throws {
        guard delay > 0 else { return }
        try await _Concurrency.Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
    }

    var all: [ShopMessageGroup] {
        [
            ShopMessageGroup(id: "orders", title: "Orders", details: "Order and return status updates", view: .info, messages: orders),
            ShopMessageGroup(id: "promotions", title: "Promotions", details: "New deals, arrivals and special offers", view: .danger, messages: promotions),
            ShopMessageGroup(id: "bonuses", title: "Bonuses", details: "Bonus accruals and write-offs", view: .warning, messages: bonuses)
        ]
    }

    /// 16 orders, each placed, handed over and delivered; the newest five are not read.
    private var orders: [ShopMessage] {
        let steps: [(title: String, text: String)] = [
            ("delivered", "Thank you for your purchase! If something does not fit, you can return it within 14 days."),
            ("is on its way", "The courier has your order and will call you an hour before the delivery. Please keep your phone at hand."),
            ("is placed", "We are already assembling it. We will tell you when it is handed over to the delivery service.")
        ]
        return (0..<48).map { index in
            let step = steps[index % 3]
            let number = 345 - index / 3
            // The newest two minutes ago, then one every three and a half hours.
            let ago = 120 + Double(index) * 3.5 * 3600
            return message("orders-\(number)-\(index % 3)", "Order #\(number) \(step.title)", step.text, ago: ago, opened: index >= 5)
        }
    }

    private var promotions: [ShopMessage] {
        let day: TimeInterval = 86_400
        let site = URL(string: "https://rees46.ru")
        return [
            message("promotions-5", "−20% on running shoes", "Only until Sunday. Tap to see the offer on our site.", ago: 25 * 60, link: site, opened: false),
            message("promotions-4", "New arrivals", "The autumn collection is here: jackets, backpacks and warm hats.", ago: day, opened: false),
            message("promotions-3", "Your size is back", "The trail running jacket is in stock again.", ago: 3 * day, opened: false),
            message("promotions-2", "Free delivery", "All this week we deliver orders over $50 for free.", ago: 5 * day, opened: true),
            message("promotions-1", nil, "Welcome to our news! Here we will tell you about deals and special offers.", ago: 8 * day, opened: true)
        ]
    }

    private var bonuses: [ShopMessage] {
        let day: TimeInterval = 86_400
        return [
            message("bonuses-4", "+250 bonuses", "For order #342. They will be active in 14 days.", ago: 5 * 3600, opened: false),
            message("bonuses-3", "−500 bonuses", "Paid with bonuses in order #340.", ago: 2 * day, opened: false),
            message("bonuses-2", "Bonuses expire soon", "120 bonuses expire at the end of the month.", ago: 4 * day, opened: true),
            message("bonuses-1", "+500 bonuses", "A gift for your registration.", ago: 9 * day, opened: true)
        ]
    }

    private func message(_ id: String, _ title: String?, _ text: String, ago: TimeInterval, link: URL? = nil, opened: Bool) -> ShopMessage {
        ShopMessage(id: id, title: title, text: text, sentAt: start.addingTimeInterval(-ago), link: link, opened: opened)
    }
}

// MARK: - The server

/// REES46's history of the customer's messages (`GET /notifications`) with the shop's secret, and
/// `POST /track/opened` for a read one. The groups are the channels: one request of all of them, laid out by
/// each message's `channel`; one without it — all are one group. A group's pages are requests of its channel.
/// The customer is the phone the sign-in confirmed. An error of this class has neither the secret nor the
/// phone; the system's own log may have both, see `address`.
final class ShopMessagesServer: ShopMessagesSource {

    /// The channels of a group; both pushes are one group.
    struct Channel {
        let id: String
        let title: String
        let channels: [String]
        let view: PersonalizationAvatar.View
    }

    static let channels: [Channel] = [
        Channel(id: "push", title: "Push notifications", channels: ["mobile_push", "web_push"], view: .info),
        Channel(id: "email", title: "Email", channels: ["email"], view: .warning),
        Channel(id: "sms", title: "SMS", channels: ["sms"], view: .success),
        Channel(id: "telegram", title: "Telegram", channels: ["telegram"], view: .info),
        Channel(id: "whatsapp", title: "WhatsApp", channels: ["whatsapp"], view: .success),
        Channel(id: "max", title: "MAX", channels: ["max"], view: .danger),
        Channel(id: "wallet", title: "Wallet", channels: ["wallet"], view: .neutral)
    ]
    /// The group of the messages whose channel the server did not name: all the channels.
    static let everything = Channel(id: "all", title: "Messages", channels: channels.flatMap(\.channels), view: .neutral)

    static let types = "bulk,chain,transactional"
    static let groupsLimit = 50
    static let pageLimit = 20
    /// Full pages in a row with nothing to show that one answer skips.
    static let skippedLimit = 3
    /// The server wants a date; more than two weeks it answers too long.
    static let days = 14
    static let timeout: TimeInterval = 10

    private static let host = "https://api.rees46.ru"

    private let keys: ShopBackendKeys
    private let phone: String
    private let session: URLSession
    private let now: () -> Date
    private let calendar: Calendar
    private let openings: ShopOpenings
    /// By the group: how many of the server's pages its feed has skipped, so the feed's page N is the server's
    /// N and this. The first page starts it again.
    @MainActor private var ahead: [String: Int] = [:]

    init(
        keys: ShopBackendKeys,
        phone: String,
        session: URLSession = ShopMessagesServer.shared,
        openings: ShopOpenings = .shared,
        now: @escaping () -> Date = Date.init,
        timeZone: TimeZone = .current
    ) {
        self.keys = keys
        self.phone = phone.filter { $0.isASCII && $0.isNumber }
        self.session = session
        self.now = now
        calendar = ShopMessageDates.calendar(timeZone)
        self.openings = openings
    }

    static let shared = URLSession(configuration: configuration)

    /// Nothing of the answers or the addresses stays on the disk.
    static var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        return configuration
    }

    func groups() async throws -> [ShopMessageGroup] {
        let entries = try await load(Self.everything, page: 1, limit: Self.groupsLimit).entries
        // By the channel; the server did not name even one — they cannot be laid out, all are one group.
        let undivided = entries.contains { $0.channel == nil }
        var groups: [ShopMessageGroup] = []
        for entry in entries {
            let named = undivided ? nil : Self.channels.first { $0.channels.contains(entry.channel ?? "") }
            let channel = named ?? Self.everything
            if let index = groups.firstIndex(where: { $0.id == channel.id }) {
                groups[index].messages.append(entry.message)
            } else {
                groups.append(ShopMessageGroup(id: channel.id, title: channel.title, view: channel.view, messages: [entry.message]))
            }
        }
        // The group of the newest message first; equal ones as the server gave them.
        let newest = groups.map { $0.messages.compactMap(\.sentAt).max() ?? .distantPast }
        return groups.indices.sorted { newest[$0] == newest[$1] ? $0 < $1 : newest[$0] > newest[$1] }.map { groups[$0] }
    }

    @MainActor
    func page(_ page: Int, of group: String) async throws -> ShopMessagesPage {
        let channel = Self.channels.first { $0.id == group } ?? Self.everything
        let start = page + (page == 1 ? 0 : ahead[group] ?? 0)
        var skipped = 0
        while true {
            let answer = try await load(channel, page: start + skipped, limit: Self.pageLimit)
            let hasMore = answer.count >= Self.pageLimit
            // An empty page would end the feed: a full one with nothing to show is skipped.
            if answer.entries.isEmpty, hasMore, skipped < Self.skippedLimit {
                skipped += 1
                continue
            }
            ahead[group] = start + skipped - page
            return ShopMessagesPage(messages: answer.entries.map(\.message), hasMore: hasMore)
        }
    }

    func opened(_ messages: [ShopMessage]) {
        let requests = messages.compactMap { Self.openedRequest($0, shopId: keys.shopId) }
        guard !requests.isEmpty else { return }
        _Concurrency.Task { [openings, session] in
            await openings.add(requests.map { request in { _ = try? await Self.data(of: request, in: session) } })
        }
    }

    // MARK: Requests

    private func load(_ channel: Channel, page: Int, limit: Int) async throws -> (entries: [ShopMessagesParser.Entry], count: Int) {
        guard let url = address(channel, page: page, limit: limit) else { throw ShopMessagesError.badAnswer }
        let (data, status) = try await Self.data(of: URLRequest(url: url, timeoutInterval: Self.timeout), in: session)
        // "User is not found": the shop has sent this customer nothing.
        if status == 404 { return ([], 0) }
        guard (200..<300).contains(status) else { throw ShopMessagesError.http(status) }
        guard let answer = ShopMessagesParser.parse(data, calendar: calendar) else { throw ShopMessagesError.badAnswer }
        return answer
    }

    /// A known limit: the server takes the secret in the address only, and when a request fails (no network,
    /// the timeout) CFNetwork itself writes the address, with the secret and the phone, to the device's log.
    /// Only a Debug build with the local keys can: a Release build has no secret.
    private func address(_ channel: Channel, page: Int, limit: Int) -> URL? {
        var components = URLComponents(string: Self.host + "/notifications")
        let from = calendar.date(byAdding: .day, value: -Self.days, to: now()) ?? now()
        components?.queryItems = [
            URLQueryItem(name: "shop_id", value: keys.shopId),
            URLQueryItem(name: "shop_secret", value: keys.shopSecret),
            URLQueryItem(name: "phone", value: phone),
            URLQueryItem(name: "type", value: Self.types),
            URLQueryItem(name: "channel", value: channel.channels.joined(separator: ",")),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "date_from", value: ShopMessageDates.text(from, "yyyy-MM-dd", calendar))
        ]
        return components?.url
    }

    private static func openedRequest(_ message: ShopMessage, shopId: String) -> URLRequest? {
        guard let code = message.code, let url = URL(string: host + "/track/opened") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // `trigger` and `chain` are one type; the event takes the second name only.
        let type = message.type == "trigger" ? "chain" : message.type
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["shop_id": shopId, "code": code, "type": type])
        return request
    }

    /// The session's own error names the address, and the address has the secret: only its number goes on.
    static func data(of request: URLRequest, in session: URLSession) async throws -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw ShopMessagesError.network((error as? URLError)?.errorCode ?? (error as NSError).code)
        }
    }
}

/// Sends the openings, not more than `limit` at a time over all the screens; a failed one is not repeated.
actor ShopOpenings {

    static let shared = ShopOpenings()
    static let limit = 4

    private var waiting: [() async -> Void] = []
    private var running = 0

    func add(_ requests: [() async -> Void]) {
        waiting += requests
        startNext()
    }

    private func startNext() {
        while running < Self.limit, !waiting.isEmpty {
            let next = waiting.removeFirst()
            running += 1
            _Concurrency.Task {
                await next()
                running -= 1
                startNext()
            }
        }
    }
}

/// The server's answer.
enum ShopMessagesParser {

    struct Entry: Equatable {
        var message: ShopMessage
        var channel: String?
    }

    /// The messages that have something to show, and how many the server gave in all; not the answer of the
    /// method — `nil`.
    static func parse(_ data: Data, calendar: Calendar) -> (entries: [Entry], count: Int)? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let payload = root["payload"] as? [String: Any],
              let list = payload["messages"] as? [Any] else { return nil }
        return (list.compactMap { ($0 as? [String: Any]).flatMap { entry($0, calendar) } }, list.count)
    }

    private static func entry(_ item: [String: Any], _ calendar: Calendar) -> Entry? {
        let subject = text(item["subject"])
        let body = text(item["body"]).flatMap { isHTML($0) ? nil : $0 }
        guard let shown = body ?? subject else { return nil }
        let type = text(item["type"]) ?? "bulk"
        let code = text(item["code"])
        let sent = text(item["sent_at"])
        let time = sent.flatMap(ShopMessageDates.instant)
        let day = text(item["date"]).flatMap { ShopMessageDates.day($0, calendar) }
        let statistics = item["statistics"] as? [String: Any]
        let message = ShopMessage(
            id: code ?? [type, text(item["campaign_id"]) ?? "", sent ?? text(item["date"]) ?? ""].joined(separator: "-"),
            code: code,
            type: type,
            title: body == nil ? nil : subject,
            text: shown,
            sentAt: time ?? day,
            dayOnly: time == nil,
            link: text(item["url"]).flatMap(link),
            opened: statistics?["opened"] as? Bool ?? false
        )
        return Entry(message: message, channel: text(item["channel"]))
    }

    /// A string or a number without the spaces around it; blank — `nil`.
    private static func text(_ value: Any?) -> String? {
        let raw = (value as? String) ?? (value as? NSNumber)?.stringValue ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// A tag, a closing tag, a comment or a doctype; "5 < 6" and "<3" are text.
    static func isHTML(_ text: String) -> Bool {
        text.range(of: #"<(!--|!doctype|/?[a-z][a-z0-9]*(\s[^<>]*)?/?>)"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func link(_ text: String) -> URL? {
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              !(url.host ?? "").isEmpty else { return nil }
        return url
    }
}

// MARK: - The texts of the dates

/// The dates as the screens show them, in the device's time zone.
enum ShopMessageDates {

    static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    static func text(_ date: Date, _ format: String, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    /// `2023-07-06T14:25:21.000Z`, with or without the fraction.
    static func instant(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    /// `2023-07-06` as the day's start here.
    static func day(_ text: String, _ calendar: Calendar) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: text)
    }

    /// The day over the feed's messages: "Today", "Yesterday", "20 December 2026".
    static func section(_ date: Date, now: Date, _ calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        return text(date, "d MMMM yyyy", calendar)
    }

    /// The time on a message: "Now", "5 min ago", "11:25".
    static func time(_ date: Date, now: Date, _ calendar: Calendar) -> String {
        recent(date, now: now) ?? text(date, "HH:mm", calendar)
    }

    /// The time on a group's card: the same today, before it the date — short, the card's text is next to it.
    static func groupTime(_ date: Date, dayOnly: Bool, now: Date, _ calendar: Calendar) -> String {
        if !dayOnly, let recent = recent(date, now: now) { return recent }
        if calendar.isDate(date, inSameDayAs: now) { return dayOnly ? "Today" : text(date, "HH:mm", calendar) }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return text(date, sameYear ? "d MMM" : "d MMM yyyy", calendar)
    }

    private static func recent(_ date: Date, now: Date) -> String? {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "Now" }
        return seconds < 3600 ? "\(Int(seconds / 60)) min ago" : nil
    }
}

// MARK: - What was read

/// The customer of a shop in the keys of the device's records: a hash, never the phone.
enum ShopCustomerHash {

    static func of(_ phone: String, shop: String) -> String {
        // One number in any look is one customer.
        let digits = ShopPhone.format(phone).filter { $0.isASCII && $0.isNumber }
        return SHA256.hash(data: Data("\(shop)|\(digits)".utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// The ids of the messages the customer has read, on the device: whether `track/opened` changes the
/// server's own answer was never checked, and the stub has no server. By the shop and the customer; the key
/// has their hash, never the phone. The newest `limit` ids stay.
final class ShopReadMessages {

    static let limit = 500
    static let prefix = "demo_shop_messages_read_"

    let key: String
    private let defaults: UserDefaults?
    private var ids: [String]
    private var known: Set<String>

    /// Without `defaults` — for this object's life only.
    init(shop: String, phone: String, defaults: UserDefaults? = .standard) {
        key = Self.prefix + ShopCustomerHash.of(phone, shop: shop)
        self.defaults = defaults
        ids = (defaults?.array(forKey: key) as? [String]) ?? []
        known = Set(ids)
    }

    func contains(_ id: String) -> Bool { known.contains(id) }

    func add(_ new: [String]) {
        reload()
        let fresh = new.filter { known.insert($0).inserted }
        guard !fresh.isEmpty else { return }
        ids = Array((ids + fresh).suffix(Self.limit))
        known = Set(ids)
        defaults?.set(ids, forKey: key)
    }

    /// The record another screen wrote meanwhile.
    func reload() {
        guard let defaults else { return }
        ids = (defaults.array(forKey: key) as? [String]) ?? []
        known = Set(ids)
    }
}

// MARK: - The inbox

/// The messages of one customer as the kit's screens take them: the source's data with the texts of the
/// dates and what was read on the device. It belongs to its customer: once another one or none is signed in
/// (`isCurrent`), its answers are an error and reach no screen.
@MainActor
final class ShopInbox {

    private let source: ShopMessagesSource
    private let read: ShopReadMessages
    private let isCurrent: () -> Bool
    private let now: () -> Date
    private let calendar: Calendar
    /// The messages the source gave, by id.
    private var loaded: [String: ShopMessage] = [:]

    init(
        source: ShopMessagesSource,
        read: ShopReadMessages,
        isCurrent: @escaping () -> Bool = { true },
        now: @escaping () -> Date = Date.init,
        timeZone: TimeZone = .current
    ) {
        self.source = source
        self.read = read
        self.isCurrent = isCurrent
        self.now = now
        calendar = ShopMessageDates.calendar(timeZone)
    }

    /// The inbox of the signed-in customer: with the local keys the server's messages of the confirmed
    /// phone, without them the stub.
    static func of(
        _ customer: ShopCustomer,
        keys: ShopBackendKeys? = ShopBackendKeys.local,
        store: ShopSignIn = .shared,
        defaults: UserDefaults = .standard
    ) -> ShopInbox {
        let phone = customer.confirmedPhone
        return ShopInbox(
            source: keys.map { ShopMessagesServer(keys: $0, phone: phone) } ?? ShopMessagesStub(),
            read: ShopReadMessages(shop: keys?.shopId ?? "stub", phone: phone, defaults: defaults),
            isCurrent: { store.customer?.isSameCustomer(as: phone) == true }
        )
    }

    func groups() async throws -> [PersonalizationInboxGroup] {
        try await loadGroups().map { group in
            let newest = group.messages.first
            return PersonalizationInboxGroup(
                id: group.id,
                title: group.title,
                details: group.details ?? newest.map(Self.summary),
                time: newest.flatMap { message in
                    message.sentAt.map { ShopMessageDates.groupTime($0, dayOnly: message.dayOnly, now: now(), calendar) }
                },
                unreadCount: group.messages.filter(isUnread).count,
                avatarView: group.view
            )
        }
    }

    func page(_ page: Int, of group: String) async throws -> PersonalizationInboxPage {
        let answer = try await current { try await source.page(page, of: group) }
        remember(answer.messages)
        return PersonalizationInboxPage(messages: answer.messages.map(shown), hasMore: answer.hasMore)
    }

    /// Every unread message of the groups; the number the account's badge shows.
    func unreadCount() async throws -> Int {
        try await loadGroups().reduce(0) { $0 + $1.messages.filter(isUnread).count }
    }

    /// The customer has seen the messages: the device's record first, then the server is told; its failure
    /// changes nothing.
    func markRead(_ ids: [String]) {
        let fresh = ids.compactMap { loaded[$0] }.filter(isUnread)
        guard !fresh.isEmpty else { return }
        read.add(fresh.map(\.id))
        source.opened(fresh)
    }

    /// "Mark all as read": all the messages the groups came with, the oldest first — the record keeps the
    /// newest.
    func markAllRead() {
        markRead(loaded.values.sorted { ($0.sentAt ?? .distantPast) < ($1.sentAt ?? .distantPast) }.map(\.id))
    }

    /// The page a message opens; `nil` — none.
    func link(of id: String) -> URL? {
        loaded[id]?.link
    }

    /// The newest message on its group's card: the subject or the beginning of the text in one line.
    private static func summary(_ message: ShopMessage) -> String {
        let line = (message.title ?? message.text).split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.count > 100 ? line.prefix(100).trimmingCharacters(in: .whitespaces) + "…" : line
    }

    private func loadGroups() async throws -> [ShopMessageGroup] {
        let groups = try await current { try await source.groups() }
        groups.forEach { remember($0.messages) }
        return groups
    }

    private func remember(_ messages: [ShopMessage]) {
        read.reload()
        for message in messages { loaded[message.id] = message }
    }

    private func isUnread(_ message: ShopMessage) -> Bool {
        !message.opened && !read.contains(message.id)
    }

    private func current<Value>(_ load: () async throws -> Value) async throws -> Value {
        guard isCurrent() else { throw ShopMessagesError.signedOut }
        let value = try await load()
        guard isCurrent() else { throw ShopMessagesError.signedOut }
        return value
    }

    private func shown(_ message: ShopMessage) -> PersonalizationInboxMessage {
        PersonalizationInboxMessage(
            id: message.id,
            text: message.text,
            title: message.title,
            time: message.dayOnly ? nil : message.sentAt.map { ShopMessageDates.time($0, now: now(), calendar) },
            date: message.sentAt.map { ShopMessageDates.section($0, now: now(), calendar) } ?? "",
            unread: isUnread(message),
            clickable: message.link != nil
        )
    }
}

/// A badge of the account — the sum of the unread messages, the products that wait for a review — asked on
/// every show of the account. Only the last question counts, the one before it is cancelled; a failed one
/// leaves the badge as it is, another customer or none starts without one.
@MainActor
final class ShopAccountBadge {

    private var owner: String?
    private var question = 0
    private var asking: _Concurrency.Task<Void, Never>?

    func refresh(
        for customer: ShopCustomer?,
        count: @escaping (ShopCustomer) async throws -> Int,
        show: @escaping (Int?) -> Void
    ) {
        asking?.cancel()
        asking = nil
        question += 1
        let current = question
        let phone = customer?.confirmedPhone
        if phone == nil || owner.map({ customer?.isSameCustomer(as: $0) == true }) != true { show(nil) }
        owner = phone
        guard let customer else { return }
        asking = _Concurrency.Task { @MainActor [weak self] in
            guard let unread = try? await count(customer), let self, current == self.question else { return }
            show(unread)
        }
    }
}
