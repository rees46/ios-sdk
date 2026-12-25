import XCTest
@testable import REES46

/// The demo shop's reviews (`ShopReviews.swift`, compiled into this target as well): the stub and what it
/// keeps on the device, the requests of REES46's reviews and what is made of their answers, the one text of
/// the API, the products that wait, the account's row. The server is the stub server: nothing reaches a real
/// one.
@MainActor
final class ShopReviewsTests: XCTestCase {

    private let keys = ShopBackendKeys(shopId: "keys-shop", shopSecret: "keys-secret-31f")!
    private let phone = "+7 (900) 123-45-67"
    private let zone = TimeZone(identifier: "Europe/Moscow")!
    private var defaults: UserDefaults!
    private var memory: ShopReviewsMemory!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "shop-reviews-tests")
        defaults.removePersistentDomain(forName: "shop-reviews-tests")
        memory = ShopReviewsMemory()
        StubURLProtocol.install()
    }

    override func tearDown() {
        StubURLProtocol.uninstall()
        defaults.removePersistentDomain(forName: "shop-reviews-tests")
        super.tearDown()
    }

    // MARK: - Helpers

    private func answers(_ json: String, status: Int = 200) {
        StubURLProtocol.handler = { _ in StubReply(status, json: json) }
    }

    private func requests(_ path: String) -> [StubRequest] { StubURLProtocol.requests(to: path, shop: "keys-shop") }

    private func order(_ id: String, _ products: String...) -> ShopPlacedOrder {
        ShopPlacedOrder(id: id, date: Date(), lines: products.map {
            ShopCartLine(id: $0, name: "Name \($0)", imageUrl: "https://stub.invalid/\($0).png", price: 1, priceText: "1", quantity: 1, selected: true)
        })
    }

    private func server(orders: [ShopPlacedOrder] = [], product: @escaping (String) async -> ShopReviewProduct? = { _ in nil }) -> ShopReviewsServer {
        ShopReviewsServer(
            keys: keys, phone: phone, session: URLSession(configuration: ShopMessagesServer.configuration), orders: { orders }, product: product
        )
    }

    private func reviews(
        _ source: ShopReviewsSource, namesTimeout: TimeInterval = ShopReviews.namesTimeout, isCurrent: @escaping () -> Bool = { true }
    ) -> ShopReviews {
        ShopReviews(source: source, owner: "owner", memory: memory, namesTimeout: namesTimeout, isCurrent: isCurrent, timeZone: zone)
    }

    private func product(_ id: String) -> ShopReviewProduct {
        ShopReviewProduct(pair: ShopReviewPair(order: "", product: id), name: "SDK \(id)")
    }

    private func stub() -> ShopReviewsStub {
        ShopReviewsStub(kept: ShopKeptReviews(owner: "owner", defaults: defaults), delay: 0)
    }

    private func body(_ reviews: String...) -> String {
        #"{"status":"success","payload":{"reviews":[\#(reviews.joined(separator: ","))]}}"#
    }

    private func item(_ id: Int, _ order: String, _ product: String, comment: String? = nil, state: String = "published") -> String {
        let comment = comment.map { "\"\($0)\"" } ?? "null"
        return #"{"id":\#(id),"product":"\#(product)","order":"\#(order)","rating":4,"comment":\#(comment),"state":"\#(state)","created_at":"2026-10-06T19:12:44.102Z"}"#
    }

    private func error(_ message: String) -> String {
        #"{"status":"error","payload":{"message":"\#(message)"}}"#
    }

    private func failure<Value>(_ load: () async throws -> Value) async -> ShopMessagesError? {
        do {
            _ = try await load()
            XCTFail("an error was expected")
            return nil
        } catch {
            return error as? ShopMessagesError
        }
    }

    // MARK: - The stub

    func testTheStubHasThreeWaitingProductsAndTwoPagesOfReviews() async throws {
        let reviews = reviews(stub())
        let first = try await reviews.page(1)
        XCTAssertEqual(first.reviews.count, 10)
        XCTAssertTrue(first.hasMore)
        XCTAssertEqual(first.total, 12)
        XCTAssertEqual(first.waitingCount, 3)
        XCTAssertEqual(reviews.waiting.count, 3)
        let second = try await reviews.page(2)
        XCTAssertEqual(second.reviews.count, 2)
        XCTAssertFalse(second.hasMore)
        let all = first.reviews + second.reviews
        XCTAssertEqual(Set(all.map(\.id)).count, 12)
        XCTAssertEqual(Set(all.compactMap(\.statusText)), ["On moderation", "Published", "Rejected"])
        XCTAssertGreaterThan(Set(all.map(\.rating)).count, 3)
        XCTAssertTrue(all.contains { $0.photos.isEmpty } && all.contains { !$0.photos.isEmpty })
        XCTAssertTrue(all.contains { $0.recommendation == nil })
        XCTAssertTrue(all.contains { $0.recommendation == "I do not recommend this product" })
    }

    func testAReviewSentToTheStubGoesFirstAndStaysOnTheDevice() async throws {
        let reviews = reviews(stub())
        _ = try await reviews.page(1)
        let item = reviews.waiting[1]
        let form = PersonalizationReviewForm(rating: 2, recommended: false, comment: "Late")
        let result = await reviews.submit(item, form)
        XCTAssertEqual(result, .ok)
        XCTAssertEqual(reviews.waiting.count, 2, "at once, without a load")

        // The next launch.
        let next = ShopReviews(source: stub(), owner: "owner", memory: ShopReviewsMemory(), timeZone: zone)
        let page = try await next.page(1)
        XCTAssertEqual(page.total, 13)
        XCTAssertEqual(page.waitingCount, 2)
        let first = page.reviews[0]
        XCTAssertEqual([first.name, first.statusText, first.recommendation], [item.name, "On moderation", "I do not recommend this product"])
        XCTAssertEqual(first.status, .warning)
        XCTAssertEqual(first.rating, 2)
        XCTAssertEqual(first.sections, [.init(title: "Comment", text: "Late")])
    }

    func testTheKeptReviewsAreOfOneCustomerWithoutThePhoneAndNotMoreThanAHundred() throws {
        let owner = ShopCustomerHash.of(phone, shop: "stub")
        XCTAssertEqual(owner, ShopCustomerHash.of("79001234567", shop: "stub"), "one number in any look")
        XCTAssertNotEqual(owner, ShopCustomerHash.of(phone, shop: "another"))
        XCTAssertNotEqual(owner, ShopCustomerHash.of("79001234568", shop: "stub"))
        let kept = ShopKeptReviews(owner: owner, defaults: defaults)
        XCTAssertFalse(kept.key.contains("9001234567"))
        for index in 0..<105 {
            try kept.add(.init(product: ShopReviewPair(order: "\(index)", product: "p"), form: PersonalizationReviewForm(rating: 5), date: Date()))
        }
        try kept.add(.init(product: ShopReviewPair(order: "104", product: "p"), form: PersonalizationReviewForm(rating: 1), date: Date()))
        let all = try kept.all()
        XCTAssertEqual(all.count, 100)
        XCTAssertEqual(all.first?.rating, 1, "one review of a pair")
        XCTAssertEqual(all.last?.order, "5")
        XCTAssertTrue(try ShopKeptReviews(owner: "other", defaults: defaults).all().isEmpty)
    }

    func testKeptReviewsThatDoNotReadAreAFailureAndStayAsTheyAre() async throws {
        let kept = ShopKeptReviews(owner: "owner", defaults: defaults)
        for stored in [Data("[{\"order\":".utf8) as Any, "a text" as Any] {
            defaults.set(stored, forKey: kept.key)
            let reviews = reviews(stub())
            do {
                _ = try await reviews.page(1)
                XCTFail("not \"no sent reviews\"")
            } catch {
                XCTAssertTrue(error is ShopKeptReviews.Unreadable)
            }
            let item = try XCTUnwrap(reviews.waiting.first)
            let result = await reviews.submit(item, PersonalizationReviewForm(rating: 5))
            XCTAssertEqual(result, .error(nil))
            XCTAssertEqual(defaults.object(forKey: kept.key) as? NSObject, stored as? NSObject, "not overwritten")
        }
        // Readable again: everything goes on.
        defaults.removeObject(forKey: kept.key)
        let reviews = reviews(stub())
        let result = await reviews.submit(try XCTUnwrap(reviews.waiting.first), PersonalizationReviewForm(rating: 5))
        XCTAssertEqual(result, .ok)
        XCTAssertEqual(try kept.all().count, 1)
    }

    func testWithoutKeysTheReviewsAreTheStubAndWithThemTheServer() async throws {
        let store = ShopSignIn(defaults: defaults)
        let customer = store.signedIn(phone: phone)
        let stub = try await ShopReviews.of(customer, keys: nil, store: store, defaults: defaults, orders: { [] }, product: { _ in nil }).page(1)
        XCTAssertEqual(stub.total, 12)
        XCTAssertFalse(StubURLProtocol.requests.contains { $0.path.contains("reviews") }, "the stub asks no server")
        answers(body(item(1, "o", "p")))
        let server = try await ShopReviews.of(customer, keys: keys, store: store, defaults: defaults, orders: { [] }, product: { _ in nil }).page(1)
        XCTAssertEqual(server.reviews.map(\.id), ["1"])
    }

    // MARK: - The server's reviews

    func testTheRequestAndTheAnswerOfTheReviews() async throws {
        answers(body(item(7, "o1", "p1", comment: "Good", state: "moderation"), item(6, "o1", "p2", state: "rejected"), item(5, "o0", "p1", state: "hidden")))
        let page = try await reviews(server(orders: [order("o1", "p1", "p2")])).page(1)
        let request = try XCTUnwrap(requests("/reviews/client").first)
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.url?.host, "api.rees46.ru")
        XCTAssertEqual(request.query, ["shop_id": "keys-shop", "shop_secret": "keys-secret-31f", "phone": "79001234567"])
        XCTAssertEqual(request.timeout, 10)

        XCTAssertEqual(page.reviews.map(\.id), ["7", "6", "5"])
        XCTAssertEqual(page.reviews.map(\.statusText), ["On moderation", "Rejected", nil])
        XCTAssertEqual(page.reviews.map(\.status), [.warning, .danger, .info])
        XCTAssertEqual(page.reviews[0].date, "6 October 2026")
        XCTAssertEqual(page.reviews[0].time, "22:12")
        XCTAssertEqual(page.reviews[0].sections, [.init(title: "Comment", text: "Good")])
        XCTAssertTrue(page.reviews[1].sections.isEmpty)
        XCTAssertEqual(page.reviews.map(\.name), ["Name p1", "Name p2", "Name p1"], "the names are of the orders")
    }

    func testTheServersAnswerIsCutIntoPages() async throws {
        let list = (0..<23).map { item($0, "o", "p\($0)") }.joined(separator: ",")
        answers(body(list))
        let reviews = reviews(server())
        let first = try await reviews.page(1)
        let second = try await reviews.page(2)
        let third = try await reviews.page(3)
        XCTAssertEqual([first, second, third].map(\.reviews.count), [10, 10, 3])
        XCTAssertEqual([first, second, third].map(\.hasMore), [true, true, false])
        XCTAssertEqual(first.total, 23)
        XCTAssertEqual(requests("/reviews/client").count, 1)
    }

    func testWhatWaitsIsTheOrdersPairsWithoutAReview() async throws {
        answers(body(item(1, "o1", "p1")))
        let reviews = reviews(server(orders: [order("o2", "p1", "p1", "p3"), order("o1", "p1", "p2")]))
        let page = try await reviews.page(1)
        XCTAssertEqual(page.waitingCount, 3)
        XCTAssertEqual(reviews.waiting.map(\.name), ["Name p1", "Name p3", "Name p2"], "once in an order; p1 of o2 is another purchase")
        XCTAssertEqual(Set(reviews.waiting.map(\.id)).count, 3)
        XCTAssertNotEqual(ShopReviewPair(order: "a", product: "bc").id, ShopReviewPair(order: "ab", product: "c").id)
        let count = try await reviews.waitingCount()
        XCTAssertEqual(count, 3)
    }

    func testAProductThatIsNotInTheOrdersIsLookedUpNotMoreThanFourAtOnce() async throws {
        let list = (0..<9).map { item($0, "o", "p\($0)") }.joined(separator: ",")
        answers(body(list, item(9, "x", "p0")))
        var running = 0
        var most = 0
        var asked: [String] = []
        let reviews = reviews(server { @MainActor id in
            running += 1
            most = max(most, running)
            asked.append(id)
            try? await _Concurrency.Task.sleep(nanoseconds: 20_000_000)
            running -= 1
            return id == "p3" ? nil : ShopReviewProduct(pair: ShopReviewPair(order: "", product: id), name: "SDK \(id)")
        })
        let page = try await reviews.page(1)
        XCTAssertEqual(most, 4)
        XCTAssertEqual(asked.count, 9, "a product is asked once")
        XCTAssertEqual(page.reviews[0].name, "SDK p0")
        XCTAssertEqual(page.reviews[3].name, "p3", "not found: its id")
        XCTAssertEqual(page.reviews[9].name, "SDK p0")
        _ = try await reviews.page(1)
        XCTAssertEqual(asked.count, 10, "only the one that was not found is asked again")
    }

    func testTheCatalogueDoesNotHoldTheListAndALateNameIsKept() async throws {
        answers(body(item(1, "o", "slow"), item(2, "o", "quick"), item(3, "o1", "p1")))
        var asked: [String] = []
        var late: CheckedContinuation<Void, Never>?
        let source = server(orders: [order("o1", "p1")]) { @MainActor [self] id in
            asked.append(id)
            if id == "slow" { await withCheckedContinuation { late = $0 } }
            return product(id)
        }
        let start = Date()
        let page = try await reviews(source, namesTimeout: 1).page(1)
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
        XCTAssertEqual(page.reviews.map(\.name), ["slow", "SDK quick", "Name p1"], "not in time: its id")

        // Another screen while it is on the way: waited for, not asked twice.
        let second = try await reviews(source, namesTimeout: 0.1).page(1)
        XCTAssertEqual(second.reviews[0].name, "slow")
        XCTAssertEqual(asked.sorted(), ["quick", "slow"])
        late?.resume()
        for _ in 0..<200 where memory.names.found["slow"] == nil { try await _Concurrency.Task.sleep(nanoseconds: 10_000_000) }
        let third = try await reviews(source, namesTimeout: 0).page(1)
        XCTAssertEqual(third.reviews.map(\.name), ["SDK slow", "SDK quick", "Name p1"])
        XCTAssertEqual(asked.count, 2)
        XCTAssertEqual(ShopReviews.namesTimeout, 5)
    }

    func testAnUnknownCustomerHasNothingAndOtherAnswersAreErrors() async throws {
        answers(error("User not found"), status: 404)
        let page = try await reviews(server()).page(1)
        XCTAssertTrue(page.reviews.isEmpty)
        memory = ShopReviewsMemory()
        let reviews = reviews(server())
        answers(error("Not found"), status: 404)
        let unknown = await failure { try await reviews.page(1) }
        XCTAssertEqual(unknown, .http(404))
        answers(error("Invalid API key or secret key"), status: 403)
        let forbidden = await failure { try await reviews.page(1) }
        XCTAssertEqual(forbidden, .http(403))
        for json in ["not json", "{}", #"{"payload":{"reviews":5}}"#] {
            answers(json)
            let bad = await failure { try await reviews.page(1) }
            XCTAssertEqual(bad, .badAnswer, json)
        }
        StubURLProtocol.handler = { _ in StubReply.noAnswer }
        let network = await failure { try await reviews.page(1) }
        guard case .network = network else { return XCTFail("a network error was expected") }
        XCTAssertFalse("\(network as Any)".contains("keys-secret-31f"))
        XCTAssertFalse("\(network as Any)".contains("79001234567"))
    }

    // MARK: - The sending

    func testAReviewIsOneRequestAndWaitsNoMore() async throws {
        answers(body())
        let reviews = reviews(server(orders: [order("o1", "p1", "p2")]))
        _ = try await reviews.page(1)
        answers(#"{"status":"success","payload":{"review":{"id":1}}}"#)
        let form = PersonalizationReviewForm(rating: 5, recommended: true, advantages: "Light", comment: "Fine")
        let result = await reviews.submit(reviews.waiting[0], form)
        XCTAssertEqual(result, .ok)
        let request = try XCTUnwrap(requests("/reviews/create").first)
        XCTAssertEqual(requests("/reviews/create").count, 1)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.header("Content-Type"), "application/json")
        XCTAssertEqual(request.query, [:], "the secret is in the body only")
        XCTAssertEqual(request.body as NSDictionary, [
            "shop_id": "keys-shop", "shop_secret": "keys-secret-31f", "phone": "79001234567", "product": "p1", "order": "o1", "rating": 5,
            "comment": "Recommendation: Yes\n\nAdvantages: Light\n\nComment: Fine"
        ] as NSDictionary)
        XCTAssertEqual(reviews.waiting.map(\.name), ["Name p2"])
        answers(#"{"status":"success","payload":{}}"#)
        _ = await reviews.submit(reviews.waiting[0], PersonalizationReviewForm(rating: 3))
        XCTAssertNil(requests("/reviews/create").last?.body["comment"], "only the rating")
    }

    /// Two waiting products with the server's one review; `p1` is sent, each screen has its own `ShopReviews`.
    private func sendsOne() async throws -> ShopReviewsServer {
        let source = server(orders: [order("o1", "p1", "p2"), order("o0", "p0")])
        answers(body(item(1, "o0", "p0")))
        let form = reviews(source)
        _ = try await form.page(1)
        answers(#"{"status":"success"}"#)
        let result = await form.submit(form.waiting[0], PersonalizationReviewForm(rating: 5, comment: "Fine"))
        XCTAssertEqual(result, .ok)
        return source
    }

    func testTheFirstListAndNumberAfterASentReviewComeWithoutTheServer() async throws {
        let source = try await sendsOne()
        StubURLProtocol.handler = { _ in StubReply.noAnswer }
        let asked = requests("/reviews/client").count
        let page = try await reviews(source).page(1)
        XCTAssertEqual(page.reviews.map(\.name), ["Name p1", "Name p0"])
        XCTAssertEqual(page.reviews.map(\.statusText), ["On moderation", "Published"])
        XCTAssertEqual(page.reviews[0].rating, 5)
        XCTAssertEqual(page.reviews[0].sections, [.init(title: "Comment", text: "Fine")])
        XCTAssertEqual([page.total, page.waitingCount], [2, 1])
        let count = try await reviews(source).waitingCount()
        XCTAssertEqual(count, 1)
        XCTAssertEqual(requests("/reviews/client").count, asked, "neither asked the server")

        // The next ones do; a sent review it does not have yet stays on top.
        answers(body(item(1, "o0", "p0")))
        let next = try await reviews(source).page(1)
        XCTAssertEqual(next.reviews.map(\.name), ["Name p1", "Name p0"])
        XCTAssertEqual([next.total, next.waitingCount], [2, 1])
        _ = try await reviews(source).waitingCount()
        XCTAssertEqual(requests("/reviews/client").count, asked + 2)

        // It has it: once, as the server says.
        answers(body(item(8, "o1", "p1", state: "rejected"), item(1, "o0", "p0")))
        let known = try await reviews(source).page(1)
        XCTAssertEqual(known.reviews.map(\.id), ["8", "1"])
        XCTAssertEqual(known.reviews[0].statusText, "Rejected")
        XCTAssertEqual([known.total, known.waitingCount], [2, 1])
    }

    func testAFailureOfTheServerShowsTheKnownReviews() async throws {
        let source = try await sendsOne()
        _ = try await reviews(source).page(1)
        answers("", status: 500)
        let page = try await reviews(source).page(1)
        XCTAssertEqual(page.reviews.map(\.name), ["Name p1", "Name p0"])
        let count = try await reviews(source).waitingCount()
        XCTAssertEqual(count, 1)
        // Another customer's are not the known ones.
        let another = ShopReviews(source: source, owner: "another", memory: memory, timeZone: zone)
        let failed = await failure { try await another.page(1) }
        XCTAssertEqual(failed, .http(500))
    }

    func testWithNothingKnownTheListAfterASentReviewIsAnUsualRequest() async throws {
        let source = server(orders: [order("o1", "p1", "p2")])
        answers(#"{"status":"success"}"#)
        let form = reviews(source)
        _ = await form.submit(form.waiting[0], PersonalizationReviewForm(rating: 5))
        answers(body(item(1, "o0", "p0")))
        let page = try await reviews(source).page(1)
        XCTAssertEqual(requests("/reviews/client").count, 1)
        XCTAssertEqual(page.reviews.map(\.name), ["Name p1", "p0"])
        XCTAssertEqual(page.waitingCount, 1)
    }

    /// The server of the tests that answers a sending when it is told to.
    private final class Held: ShopReviewsSource {
        let source: ShopReviewsServer
        var sent = 0
        private var waiting: [CheckedContinuation<Void, Error>] = []

        init(_ source: ShopReviewsServer) { self.source = source }

        func reviews() async throws -> [ShopReview] { try await source.reviews() }
        @MainActor func bought() -> [ShopReviewProduct] { source.bought() }
        func product(_ id: String) async -> ShopReviewProduct? { await source.product(id) }

        @MainActor func send(_ product: ShopReviewProduct, _ form: PersonalizationReviewForm) async throws {
            sent += 1
            try await withCheckedThrowingContinuation { waiting.append($0) }
        }

        @MainActor func answer(_ error: Error? = nil) {
            let all = waiting
            waiting = []
            all.forEach { continuation in error.map(continuation.resume(throwing:)) ?? continuation.resume() }
        }
    }

    private func until(_ condition: () -> Bool, line: UInt = #line) async throws {
        for _ in 0..<300 where !condition() { try await _Concurrency.Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition(), line: line)
    }

    func testAProductWaitsForNoReviewWhileItsOneIsOnTheWayAndNoSecondRequestGoes() async throws {
        var told = 0
        let observer = NotificationCenter.default.addObserver(forName: ShopReviews.didChange, object: nil, queue: nil) { _ in told += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        let source = Held(server(orders: [order("o1", "p1", "p2")]))
        answers(body())
        let form = reviews(source)
        _ = try await form.page(1)
        let item = form.waiting[0]
        let first = _Concurrency.Task { @MainActor in await form.submit(item, PersonalizationReviewForm(rating: 5, comment: "First")) }
        try await until { source.sent == 1 }
        XCTAssertEqual(told, 1)
        XCTAssertEqual(form.waiting.map(\.name), ["Name p2"])
        let another = reviews(source)
        let page = try await another.page(1)
        XCTAssertEqual([page.total, page.waitingCount], [0, 1])
        let count = try await reviews(source).waitingCount()
        XCTAssertEqual(count, 1)

        let second = _Concurrency.Task { @MainActor in await another.submit(item, PersonalizationReviewForm(rating: 1, comment: "Second")) }
        try await _Concurrency.Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(source.sent, 1)
        source.answer(ShopMessagesError.http(500))
        let results = await [first.value, second.value]
        XCTAssertEqual(results, [.error(nil), .error(nil)])
        XCTAssertEqual(told, 2)
        XCTAssertEqual(form.waiting.count, 2, "it waits again")
        let back = try await reviews(source).page(1)
        XCTAssertEqual([back.total, back.waitingCount], [0, 2])

        let again = _Concurrency.Task { @MainActor in await form.submit(item, PersonalizationReviewForm(rating: 5, comment: "First")) }
        try await until { source.sent == 2 }
        let same = _Concurrency.Task { @MainActor in await another.submit(item, PersonalizationReviewForm(rating: 1, comment: "Second")) }
        try await _Concurrency.Task.sleep(nanoseconds: 50_000_000)
        source.answer()
        let accepted = await [again.value, same.value]
        XCTAssertEqual(accepted, [.ok, .ok])
        XCTAssertEqual(source.sent, 2)
        XCTAssertEqual(memory["owner"].sent.map(\.rating), [5], "the one that was sent")
        XCTAssertEqual(form.waiting.count, 1)
    }

    func testAReviewSentWhileTheListWaitsForTheNamesIsThereAtOnce() async throws {
        answers(body(item(1, "o", "slow")))
        var late: [CheckedContinuation<Void, Never>] = []
        let source = server(orders: [order("o1", "p1")]) { @MainActor [self] id in
            await withCheckedContinuation { late.append($0) }
            return product(id)
        }
        let list = reviews(source, namesTimeout: 4)
        let first = _Concurrency.Task { @MainActor in try await list.page(1) }
        try await until { late.count == 1 }
        answers(#"{"status":"success"}"#)
        let form = reviews(source)
        let result = await form.submit(form.waiting[0], PersonalizationReviewForm(rating: 5))
        XCTAssertEqual(result, .ok)
        // The list on the screen is told and asks again.
        let start = Date()
        let page = try await list.page(1)
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
        XCTAssertEqual(page.reviews.map(\.name), ["Name p1", "slow"])
        XCTAssertEqual(page.waitingCount, 0)
        late.forEach { $0.resume() }
        _ = try await first.value
        XCTAssertEqual(late.count, 1, "the name was not asked twice")
    }

    /// Two waiting products and a review whose product has no name in time; the list is answered when it is told to.
    @MainActor
    private final class Slow: ShopReviewsSource {
        var asked = 0
        var holds = false
        private var held: [CheckedContinuation<Void, Never>] = []
        private var names: [CheckedContinuation<Void, Never>] = []

        func reviews() async throws -> [ShopReview] {
            asked += 1
            if holds { await withCheckedContinuation { held.append($0) } }
            return [ShopReview(id: "1", pair: ShopReviewPair(order: "o", product: "slow"), rating: 4)]
        }

        func bought() -> [ShopReviewProduct] {
            ["p1", "p2"].map { ShopReviewProduct(pair: ShopReviewPair(order: "o1", product: $0), name: "Name \($0)") }
        }

        func product(_ id: String) async -> ShopReviewProduct? {
            await withCheckedContinuation { names.append($0) }
            return nil
        }

        func send(_ product: ShopReviewProduct, _ form: PersonalizationReviewForm) async throws {}

        func answer() {
            held.forEach { $0.resume() }
            held = []
        }

        func end() {
            answer()
            names.forEach { $0.resume() }
            names = []
        }
    }

    /// The server answers the list under the form, after the review was accepted; the names hold that page, the
    /// customer is back and the kit drops the load.
    func testADroppedLoadLeavesTheSentReviewForTheNextOne() async throws {
        let source = Slow()
        defer { source.end() }
        _ = try await reviews(source, namesTimeout: 0).page(1)
        _ = try await reviews(source).waitingCount()
        source.holds = true
        let list = reviews(source, namesTimeout: 4)
        let dropped = _Concurrency.Task { @MainActor in try await list.page(1) }
        let badge = _Concurrency.Task { @MainActor in try await self.reviews(source).waitingCount() }
        try await until { source.asked == 4 }
        let form = reviews(source)
        let result = await form.submit(form.waiting[0], PersonalizationReviewForm(rating: 5))
        XCTAssertEqual(result, .ok)
        badge.cancel()
        source.answer()
        _ = try? await badge.value
        try await _Concurrency.Task.sleep(nanoseconds: 200_000_000)
        dropped.cancel()

        source.holds = false
        let page = try await list.page(1)
        XCTAssertEqual(page.reviews.map(\.name), ["Name p1", "slow"])
        XCTAssertEqual([page.total, page.waitingCount], [2, 1])
        let count = try await reviews(source).waitingCount()
        XCTAssertEqual(count, 1)
        XCTAssertEqual(source.asked, 4, "neither asked the server")
        _ = try await reviews(source, namesTimeout: 0).page(1)
        XCTAssertEqual(source.asked, 5, "shown: the next one asks")
    }

    func testAnExistingReviewIsSentAndOtherFailuresAreTheScreensText() async throws {
        answers(body())
        let reviews = reviews(server(orders: [order("o1", "p1", "p2")]))
        _ = try await reviews.page(1)
        let first = reviews.waiting[0]
        for (json, status) in [(error("Rating is invalid"), 400), (error("Order not found"), 404), ("not json", 200), (error("No"), 200), ("", 500)] {
            answers(json, status: status)
            let result = await reviews.submit(first, PersonalizationReviewForm(rating: 5))
            XCTAssertEqual(result, .error(nil), "\(status) \(json)")
        }
        XCTAssertEqual(reviews.waiting.count, 2)
        answers(error("Review already exists"), status: 400)
        let result = await reviews.submit(first, PersonalizationReviewForm(rating: 5))
        XCTAssertEqual(result, .ok)
        XCTAssertEqual(reviews.waiting.count, 1)
    }

    // MARK: - The text

    func testTheTextIsMadeOfTheFilledPartsAndReadBack() {
        typealias Form = PersonalizationReviewForm
        XCTAssertNil(ShopReviewText.compose(Form(rating: 5)))
        XCTAssertEqual(ShopReviewText.compose(Form(rating: 5, comment: "Only this")), "Only this")
        XCTAssertEqual(ShopReviewText.compose(Form(rating: 5, recommended: false)), "Recommendation: No")
        XCTAssertEqual(
            ShopReviewText.compose(Form(rating: 5, recommended: true, advantages: "A", disadvantages: "B", comment: "C")),
            "Recommendation: Yes\n\nAdvantages: A\n\nDisadvantages: B\n\nComment: C"
        )
        for form in [
            Form(rating: 5, recommended: true, advantages: "A\n\nmore", disadvantages: "B", comment: "C\nD"),
            Form(rating: 5, disadvantages: "B"), Form(rating: 5, recommended: false), Form(rating: 5, comment: "Only this\n\nand this")
        ] {
            let read = ShopReviewText.parse(ShopReviewText.compose(form) ?? "")
            XCTAssertEqual(read.recommended, form.recommended)
            XCTAssertEqual(read.sections, ShopReviewText.sections(of: form))
        }
    }

    func testACommentThatBeginsWithALabelIsReadBackAsAComment() {
        XCTAssertEqual(ShopReviewText.compose(.init(rating: 5, comment: "Advantages: none")), "Comment: Advantages: none")
        for comment in ["Recommendation: Yes", "Advantages: none", "Disadvantages:\nthe price", "Comment: x", "Advantages: a\n\nComment: b"] {
            let form = PersonalizationReviewForm(rating: 5, comment: comment)
            let read = ShopReviewText.parse(ShopReviewText.compose(form) ?? "")
            XCTAssertNil(read.recommended, comment)
            XCTAssertEqual(read.sections, [.init(title: "Comment", text: comment)], comment)
        }
        XCTAssertEqual(ShopReviewText.compose(.init(rating: 5, comment: "No advantages: a pity")), "No advantages: a pity")
    }

    func testAnotherTextIsAComment() {
        for text in ["Great shop. Advantages: many", "Recommendation: maybe", "Recommendation: Yes and no\n\nComment: x", "Плюсы: лёгкий"] {
            let read = ShopReviewText.parse(text)
            XCTAssertNil(read.recommended, text)
            XCTAssertEqual(read.sections, [.init(title: "Comment", text: text)])
        }
        XCTAssertTrue(ShopReviewText.parse(" \n").sections.isEmpty)
    }

    // MARK: - The customer and the account

    func testAnotherCustomersAnswersAreAnError() async {
        var isCurrent = true
        let json = body(item(1, "o", "p"))
        StubURLProtocol.handler = { _ in
            DispatchQueue.main.sync { isCurrent = false }
            return StubReply(json: json)
        }
        let reviews = reviews(server(orders: [order("o1", "p1")]), isCurrent: { isCurrent })
        let late = await failure { try await reviews.page(1) }
        XCTAssertEqual(late, .signedOut)
        XCTAssertFalse(isCurrent)
        isCurrent = true
        let number = await failure { try await reviews.waitingCount() }
        XCTAssertEqual(number, .signedOut, "neither is the number")
        let result = await reviews.submit(PersonalizationReviewItem(id: ShopReviewPair(order: "o1", product: "p1").id, name: ""), PersonalizationReviewForm(rating: 5))
        XCTAssertEqual(result, .error(nil))
        XCTAssertTrue(requests("/reviews/create").isEmpty)
    }

    func testReviewsAreOnTheAccountOnlyForASignedInCustomer() {
        let screen = PersonalizationAccountScreen()
        var opened = 0
        ShopAccountState.apply(ShopCustomer(phone: phone), to: screen, onReviews: { opened += 1 }, onLogout: {})
        screen.onReviews?()
        XCTAssertEqual(opened, 1)
        ShopAccountState.apply(nil, to: screen, onReviews: { opened += 1 }, onLogout: {})
        XCTAssertNil(screen.onReviews)
    }
}
