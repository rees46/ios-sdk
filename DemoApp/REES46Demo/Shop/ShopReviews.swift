import Foundation
import REES46

/// The account's reviews of the demo: the ones the customer has left and the bought products that wait for
/// one. The kit's screens (`PersonalizationReviewsScreen`, `PersonalizationNewReviewScreen`) take ready data;
/// this file is the demo's "shop backend" that gives it and takes a new review, next to the messages
/// (`ShopMessages.swift`): a stub without the local keys (`ShopReviewsStub`), REES46's `reviews/client` and
/// `reviews/create` with them (`ShopReviewsServer`).

/// A product of an order: one review is of one pair.
struct ShopReviewPair: Hashable {
    var order: String
    var product: String

    /// The kit's id of the product: the length keeps ("a", "bc") and ("ab", "c") apart.
    var id: String { "\(order.count):\(order)\(product)" }
}

/// A bought product as the screens show it.
struct ShopReviewProduct: Equatable {
    var pair: ShopReviewPair
    var name: String
    var brand: String?
    var imageUrl: String?
}

/// A review the customer has left.
struct ShopReview: Equatable {

    enum State: String {
        case moderation, published, rejected
    }

    var id: String
    var pair: ShopReviewPair
    var rating: Int
    var recommended: Bool?
    var sections: [PersonalizationReviewSection] = []
    var photos: [String] = []
    /// `nil` — one the demo does not know: no status on the screen.
    var state: State?
    var createdAt: Date?
}

/// Where the reviews come from and go to.
protocol ShopReviewsSource {
    /// All the reviews of the customer, newest first.
    func reviews() async throws -> [ShopReview]
    /// The bought products, newest first, reviewed or not.
    @MainActor func bought() -> [ShopReviewProduct]
    /// The texts of reviewed products that are not among the bought ones; what is not found is left out.
    func products(_ ids: [String]) async -> [String: ShopReviewProduct]
    /// An accepted review; one the server already has is accepted too.
    func send(_ product: ShopReviewProduct, _ form: PersonalizationReviewForm) async throws
}

// MARK: - The reviews of a customer

/// The reviews of one customer as the kit's screens take them. It belongs to its customer: once another one
/// or none is signed in (`isCurrent`), its answers are an error and reach no screen.
@MainActor
final class ShopReviews {

    static let pageSize = 10

    private let source: ShopReviewsSource
    private let sent: ShopSentReviews
    private let owner: String
    private let isCurrent: () -> Bool
    private let calendar: Calendar
    /// What page 1 came with: the server has no pages, the next ones are cut from it.
    private var loaded: [ShopReview] = []
    /// The texts of the products that are not in the orders.
    private var found: [String: ShopReviewProduct] = [:]

    init(
        source: ShopReviewsSource,
        owner: String,
        sent: ShopSentReviews? = nil,
        isCurrent: @escaping () -> Bool = { true },
        timeZone: TimeZone = .current
    ) {
        self.source = source
        self.owner = owner
        self.sent = sent ?? .shared
        self.isCurrent = isCurrent
        calendar = ShopMessageDates.calendar(timeZone)
    }

    /// The reviews of the signed-in customer: with the local keys the server's of the confirmed phone, without
    /// them the stub's. `product` finds a product that is not in the device's orders.
    static func of(
        _ customer: ShopCustomer,
        keys: ShopBackendKeys? = ShopBackendKeys.local,
        store: ShopSignIn = .shared,
        defaults: UserDefaults = .standard,
        orders: @escaping @MainActor () -> [ShopPlacedOrder] = { ShopOrders.history.orders },
        product: @escaping (String) async -> ShopReviewProduct?
    ) -> ShopReviews {
        let phone = customer.confirmedPhone
        let owner = ShopCustomerHash.of(phone, shop: keys?.shopId ?? "stub")
        return ShopReviews(
            source: keys.map { ShopReviewsServer(keys: $0, phone: phone, orders: orders, product: product) }
                ?? ShopReviewsStub(kept: ShopKeptReviews(owner: owner, defaults: defaults)),
            owner: owner,
            isCurrent: { store.customer?.isSameCustomer(as: phone) == true }
        )
    }

    /// The products that wait for a review, as of the last load: bought, without a review of the pair, and not
    /// sent since the launch — the server may show a new review later.
    var waiting: [PersonalizationReviewItem] {
        waitingProducts.map {
            PersonalizationReviewItem(id: $0.pair.id, name: $0.name, brand: $0.brand, imageUrl: $0.imageUrl)
        }
    }

    private var waitingProducts: [ShopReviewProduct] {
        var known = Set(loaded.map(\.pair)).union(sent.pairs(of: owner))
        // A product is once in an order.
        return source.bought().filter { known.insert($0.pair).inserted }
    }

    func page(_ page: Int) async throws -> PersonalizationReviewsPage {
        if page == 1 { try await load() }
        let from = max(0, page - 1) * Self.pageSize
        let shown = Array(loaded.dropFirst(from).prefix(Self.pageSize))
        let all = loaded.count
        let records = try await records(of: shown)
        return PersonalizationReviewsPage(
            reviews: records, hasMore: all > from + Self.pageSize, total: all, waitingCount: waitingProducts.count
        )
    }

    /// The product of a review the pages gave.
    func productId(of review: String) -> String? {
        loaded.first { $0.id == review }?.pair.product
    }

    /// The number the account's badge shows.
    func waitingCount() async throws -> Int {
        try await load()
        return waitingProducts.count
    }

    /// Any failure is the screen's own text; the log gets its kind only.
    func submit(_ item: PersonalizationReviewItem, _ form: PersonalizationReviewForm) async -> PersonalizationReviewSubmitResult {
        guard isCurrent(), let product = source.bought().first(where: { $0.pair.id == item.id }) else { return .error(nil) }
        do {
            try await source.send(product, form)
        } catch {
            print("[demo shop] the review was not sent: \(error)")
            return .error(nil)
        }
        sent.add(product.pair, of: owner)
        return .ok
    }

    private func load() async throws {
        guard isCurrent() else { throw ShopMessagesError.signedOut }
        let reviews = try await source.reviews()
        guard isCurrent() else { throw ShopMessagesError.signedOut }
        loaded = reviews
    }

    private func records(of reviews: [ShopReview]) async throws -> [PersonalizationReviewRecord] {
        let bought = source.bought()
        func known(_ review: ShopReview) -> ShopReviewProduct? {
            bought.first { $0.pair == review.pair } ?? bought.first { $0.pair.product == review.pair.product } ?? found[review.pair.product]
        }
        var asked = Set<String>()
        let unknown = reviews.filter { known($0) == nil }.map(\.pair.product).filter { asked.insert($0).inserted }
        if !unknown.isEmpty {
            found.merge(await source.products(unknown)) { $1 }
            guard isCurrent() else { throw ShopMessagesError.signedOut }
        }
        return reviews.map { record($0, known($0)) }
    }

    private func record(_ review: ShopReview, _ product: ShopReviewProduct?) -> PersonalizationReviewRecord {
        PersonalizationReviewRecord(
            id: review.id,
            // A product the shop no longer has: its id is all there is.
            name: product?.name ?? review.pair.product,
            brand: product?.brand,
            imageUrl: product?.imageUrl,
            rating: review.rating,
            date: review.createdAt.map { ShopMessageDates.text($0, "d MMMM yyyy", calendar) },
            time: review.createdAt.map { ShopMessageDates.text($0, "HH:mm", calendar) },
            recommendation: review.recommended.map {
                $0 ? PersonalizationNewReviewScreen.defaultRecommendYesText : PersonalizationNewReviewScreen.defaultRecommendNoText
            },
            sections: review.sections,
            photos: review.photos.map { .url($0) },
            statusText: review.state.map(Self.status),
            status: review.state.map(Self.tone) ?? .info
        )
    }

    private static func status(_ state: ShopReview.State) -> String {
        switch state {
        case .moderation: return "On moderation"
        case .published: return "Published"
        case .rejected: return "Rejected"
        }
    }

    private static func tone(_ state: ShopReview.State) -> PersonalizationStatus.Status {
        switch state {
        case .moderation: return .warning
        case .published: return .success
        case .rejected: return .danger
        }
    }
}

/// The pairs whose reviews went out since the launch, by the customer: each screen has its own `ShopReviews`.
@MainActor
final class ShopSentReviews {

    static let shared = ShopSentReviews()

    private var sent: [String: Set<ShopReviewPair>] = [:]

    func add(_ pair: ShopReviewPair, of owner: String) {
        sent[owner, default: []].insert(pair)
    }

    func pairs(of owner: String) -> Set<ShopReviewPair> {
        sent[owner] ?? []
    }
}

// MARK: - The one text of the API

/// REES46 keeps one text of a review, the form has four parts: they go as labelled paragraphs with a blank
/// line between them, the empty ones left out; a comment alone goes without a label.
enum ShopReviewText {

    private static let recommendation = "Recommendation"
    private static let labels = [
        recommendation, PersonalizationNewReviewScreen.defaultAdvantagesLabelText,
        PersonalizationNewReviewScreen.defaultDisadvantagesLabelText, PersonalizationNewReviewScreen.defaultCommentLabelText
    ]

    /// `nil` — only the rating.
    static func compose(_ form: PersonalizationReviewForm) -> String? {
        let values = [form.recommended.map { $0 ? "Yes" : "No" } ?? "", form.advantages, form.disadvantages, form.comment]
        let filled = zip(labels, values).filter { !$1.isEmpty }
        if filled.isEmpty { return nil }
        if filled.count == 1, !form.comment.isEmpty { return form.comment }
        return filled.map { "\($0): \($1)" }.joined(separator: "\n\n")
    }

    /// The parts of a text `compose` made; any other text is one section, the comment.
    static func parse(_ text: String) -> (recommended: Bool?, sections: [PersonalizationReviewSection]) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return (nil, []) }
        let whole = (recommended: Bool?.none, sections: [section(labels[3], text)])
        var parts: [(label: Int, text: String)] = []
        for paragraph in text.components(separatedBy: "\n\n") {
            // The labels go in their order; a paragraph without the next one is a part's own blank line.
            let next = labels.indices.first { $0 > (parts.last?.label ?? -1) && paragraph.hasPrefix(labels[$0] + ": ") }
            if let next {
                parts.append((next, String(paragraph.dropFirst(labels[next].count + 2))))
            } else if parts.isEmpty {
                return whole
            } else {
                parts[parts.count - 1].text += "\n\n" + paragraph
            }
        }
        var recommended: Bool?
        if let first = parts.first, first.label == 0 {
            guard ["Yes", "No"].contains(first.text) else { return whole }
            recommended = first.text == "Yes"
            parts.removeFirst()
        }
        return (recommended, parts.map { section(labels[$0.label], $0.text) })
    }

    static func sections(of form: PersonalizationReviewForm) -> [PersonalizationReviewSection] {
        zip(labels.dropFirst(), [form.advantages, form.disadvantages, form.comment]).filter { !$1.isEmpty }.map { section($0, $1) }
    }

    private static func section(_ title: String, _ text: String) -> PersonalizationReviewSection {
        PersonalizationReviewSection(title: title, text: text)
    }
}

// MARK: - The stub

/// Reviews without a server: three products wait, twelve reviews are left — two pages — with all the
/// statuses, some with photos. A sent review is kept on the device and goes first, "On moderation". The dates
/// count back from the launch.
struct ShopReviewsStub: ShopReviewsSource {

    private static let launch = Date()

    let kept: ShopKeptReviews
    var start = ShopReviewsStub.launch
    var delay: TimeInterval = 0.4

    func reviews() async throws -> [ShopReview] {
        try await pause()
        return kept.all.map(\.review) + left
    }

    func bought() -> [ShopReviewProduct] {
        [
            product("2001", "jacket", "Trail running jacket, waterproof, dark blue", "Northway"),
            product("2001", "watch", "Sport watch with a heart rate monitor", "Tempo"),
            product("2002", "backpack", "City backpack 24 l with a laptop pocket", "Urban Line")
        ] + reviewed
    }

    func products(_ ids: [String]) async -> [String: ShopReviewProduct] { [:] }

    func send(_ product: ShopReviewProduct, _ form: PersonalizationReviewForm) async throws {
        try await pause()
        kept.add(ShopKeptReviews.Kept(product: product.pair, form: form, date: Date()))
    }

    private func pause() async throws {
        guard delay > 0 else { return }
        try await _Concurrency.Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
    }

    private func product(_ order: String, _ picture: String, _ name: String, _ brand: String) -> ShopReviewProduct {
        ShopReviewProduct(
            pair: ShopReviewPair(order: order, product: picture), name: name, brand: brand, imageUrl: "asset://uikit-\(picture)"
        )
    }

    /// The products of the left reviews: six in each of two orders.
    private var reviewed: [ShopReviewProduct] {
        ["1902", "1901"].flatMap { order in
            [
                product(order, "sneakers", "Everyday sneakers, white", "Pace"),
                product(order, "headphones", "Wireless headphones with noise cancelling", "Aria"),
                product(order, "bottle", "Steel bottle 0.75 l, keeps the heat for 12 hours", "Fjord"),
                product(order, "sunglasses", "Polarized sunglasses", "Riviera"),
                product(order, "pegasus", "Road running shoes", "Pace"),
                product(order, "backpack", "City backpack 24 l with a laptop pocket", "Urban Line")
            ]
        }
    }

    private var left: [ShopReview] {
        let texts: [(rating: Int, recommended: Bool?, good: String, bad: String, comment: String, photos: [String], state: ShopReview.State)] = [
            (5, true, "Light and soft, I wear them all day.", "The white gets dirty fast.", "", ["sneakers", "pegasus"], .moderation),
            (4, true, "The sound is clear and the battery lasts for a week.", "", "The case could be smaller.", [], .published),
            (2, false, "It looks good.", "The lid leaks when the bottle lies in a bag.", "I have returned it.", ["bottle"], .rejected),
            (5, nil, "", "", "Exactly as in the picture, thank you!", [], .published),
            (3, false, "Good for short runs.", "Too stiff for a marathon.", "Take half a size up.", ["pegasus", "sneakers", "watch"], .published),
            (4, true, "Many pockets.", "No rain cover.", "", [], .published),
            (1, false, "", "One lace was missing.", "", [], .published),
            (5, true, "They fold flat.", "", "", ["headphones"], .published),
            (4, nil, "", "", "", [], .published),
            (3, nil, "Light.", "The case scratches the glass.", "", [], .rejected),
            (5, true, "", "", "The third pair already.", ["pegasus"], .published),
            (4, true, "Holds a 15-inch laptop.", "", "The zips are tight at first.", ["backpack", "bottle"], .published)
        ]
        return zip(reviewed, texts).enumerated().map { index, item in
            let (product, text) = item
            let form = PersonalizationReviewForm(
                rating: text.rating, recommended: text.recommended, advantages: text.good, disadvantages: text.bad, comment: text.comment
            )
            return ShopReview(
                id: "stub-\(index + 1)", pair: product.pair, rating: form.rating, recommended: form.recommended,
                sections: ShopReviewText.sections(of: form), photos: text.photos.map { "asset://uikit-\($0)" }, state: text.state,
                createdAt: start.addingTimeInterval(-Double(index + 1) * 31 * 3600)
            )
        }
    }
}

/// The reviews sent to the stub, on the device, by the shop and the customer: the key has their hash, never
/// the phone. Newest first, not more than `limit`.
final class ShopKeptReviews {

    struct Kept: Codable, Equatable {
        var order: String
        var product: String
        var rating: Int
        var recommended: Bool?
        var advantages: String
        var disadvantages: String
        var comment: String
        var date: Date

        init(product: ShopReviewPair, form: PersonalizationReviewForm, date: Date) {
            order = product.order
            self.product = product.product
            rating = form.rating
            recommended = form.recommended
            advantages = form.advantages
            disadvantages = form.disadvantages
            comment = form.comment
            self.date = date
        }

        /// Without the photos: the shop's form has none.
        var review: ShopReview {
            let pair = ShopReviewPair(order: order, product: product)
            let form = PersonalizationReviewForm(
                rating: rating, recommended: recommended, advantages: advantages, disadvantages: disadvantages, comment: comment
            )
            return ShopReview(
                id: "kept-\(pair.id)", pair: pair, rating: rating, recommended: recommended,
                sections: ShopReviewText.sections(of: form), state: .moderation, createdAt: date
            )
        }
    }

    static let limit = 100
    static let prefix = "demo_shop_reviews_"

    let key: String
    private let defaults: UserDefaults?
    private var memory: [Kept] = []

    /// Without `defaults` — for this object's life only.
    init(owner: String, defaults: UserDefaults? = .standard) {
        key = Self.prefix + owner
        self.defaults = defaults
    }

    /// Read every time: another screen may have written.
    var all: [Kept] {
        guard let defaults else { return memory }
        return defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([Kept].self, from: $0) } ?? []
    }

    /// One review of a pair.
    func add(_ review: Kept) {
        let others = all.filter { $0.order != review.order || $0.product != review.product }
        memory = Array(([review] + others).prefix(Self.limit))
        if let defaults, let data = try? JSONEncoder().encode(memory) { defaults.set(data, forKey: key) }
    }
}

// MARK: - The server

/// REES46's `GET /reviews/client` and `POST /reviews/create` with the shop's secret. The customer is the phone
/// the sign-in confirmed; the products that wait are of the device's orders, the ones "Orders" shows. An error
/// has neither the secret nor the phone; the system's own log may have the address, as with the messages
/// (`ShopMessagesServer`).
final class ShopReviewsServer: ShopReviewsSource {

    /// Products asked at once.
    static let lookups = 4

    private static let host = "https://api.rees46.ru"

    private let keys: ShopBackendKeys
    private let phone: String
    private let session: URLSession
    private let orders: @MainActor () -> [ShopPlacedOrder]
    private let product: (String) async -> ShopReviewProduct?

    init(
        keys: ShopBackendKeys,
        phone: String,
        session: URLSession = ShopMessagesServer.shared,
        orders: @escaping @MainActor () -> [ShopPlacedOrder],
        product: @escaping (String) async -> ShopReviewProduct?
    ) {
        self.keys = keys
        self.phone = phone.filter { $0.isASCII && $0.isNumber }
        self.session = session
        self.orders = orders
        self.product = product
    }

    func reviews() async throws -> [ShopReview] {
        var components = URLComponents(string: Self.host + "/reviews/client")
        components?.queryItems = [
            URLQueryItem(name: "shop_id", value: keys.shopId),
            URLQueryItem(name: "shop_secret", value: keys.shopSecret),
            URLQueryItem(name: "phone", value: phone)
        ]
        guard let url = components?.url else { throw ShopMessagesError.badAnswer }
        let request = URLRequest(url: url, timeoutInterval: ShopMessagesServer.timeout)
        let (data, status) = try await ShopMessagesServer.data(of: request, in: session)
        // The customer has bought nothing here yet.
        if status == 404, Self.message(of: data) == "user not found" { return [] }
        guard (200..<300).contains(status) else { throw ShopMessagesError.http(status) }
        guard let reviews = Self.parse(data) else { throw ShopMessagesError.badAnswer }
        return reviews
    }

    func bought() -> [ShopReviewProduct] {
        orders().flatMap { order in
            order.lines.map {
                ShopReviewProduct(pair: ShopReviewPair(order: order.id, product: $0.id), name: $0.name, imageUrl: $0.imageUrl)
            }
        }
    }

    func products(_ ids: [String]) async -> [String: ShopReviewProduct] {
        let product = self.product
        return await withTaskGroup(of: (String, ShopReviewProduct?).self) { group in
            var waiting = ids[...]
            func next() {
                guard let id = waiting.popFirst() else { return }
                group.addTask { (id, await product(id)) }
            }
            for _ in 0..<Self.lookups { next() }
            var found: [String: ShopReviewProduct] = [:]
            while let (id, product) = await group.next() {
                found[id] = product
                next()
            }
            return found
        }
    }

    func send(_ product: ShopReviewProduct, _ form: PersonalizationReviewForm) async throws {
        guard let url = URL(string: Self.host + "/reviews/create") else { throw ShopMessagesError.badAnswer }
        var body: [String: Any] = [
            "shop_id": keys.shopId, "shop_secret": keys.shopSecret, "phone": phone,
            "product": product.pair.product, "order": product.pair.order, "rating": form.rating
        ]
        body["comment"] = ShopReviewText.compose(form)
        var request = URLRequest(url: url, timeoutInterval: ShopMessagesServer.timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let (data, status) = try await ShopMessagesServer.data(of: request, in: session)
        // An answer that was lost and a second try: the review is there.
        if status == 400, Self.message(of: data) == "review already exists" { return }
        guard (200..<300).contains(status) else { throw ShopMessagesError.http(status) }
        guard Self.root(data)?["status"] as? String == "success" else { throw ShopMessagesError.badAnswer }
    }

    // MARK: Answers

    private static func root(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// The error's message, to compare with the known ones only.
    private static func message(of data: Data) -> String? {
        let payload = root(data)?["payload"] as? [String: Any]
        return (payload?["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The reviews; not the answer of the method — `nil`. One without its product is left out.
    static func parse(_ data: Data) -> [ShopReview]? {
        guard let payload = root(data)?["payload"] as? [String: Any], let list = payload["reviews"] as? [Any] else { return nil }
        return list.compactMap { ($0 as? [String: Any]).flatMap(review) }
    }

    private static func review(_ item: [String: Any]) -> ShopReview? {
        guard let product = text(item["product"]) else { return nil }
        let pair = ShopReviewPair(order: text(item["order"]) ?? "", product: product)
        let parts = ShopReviewText.parse(text(item["comment"]) ?? "")
        return ShopReview(
            id: text(item["id"]) ?? pair.id,
            pair: pair,
            rating: min(max((item["rating"] as? NSNumber)?.intValue ?? 0, 0), 5),
            recommended: parts.recommended,
            sections: parts.sections,
            state: text(item["state"]).flatMap(ShopReview.State.init),
            createdAt: text(item["created_at"]).flatMap(ShopMessageDates.instant)
        )
    }

    /// A string or a number without the spaces around it; blank — `nil`.
    private static func text(_ value: Any?) -> String? {
        let raw = (value as? String) ?? (value as? NSNumber)?.stringValue ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
