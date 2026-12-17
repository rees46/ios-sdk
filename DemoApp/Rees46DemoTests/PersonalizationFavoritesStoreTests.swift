import XCTest
@testable import REES46

/// The kit's favorites on the device (`PersonalizationFavorites`): the order, the snapshots kept
/// over a relaunch, broken storage, the removal marks (30 days, at most 500, lifted by an add), the
/// `wish` / `remove_wish` events and none for a repeat, a merge or ever `full_wish`; and the merge with
/// the favorites block by its three rules. A fake SDK records the events; nothing reaches a server.
final class PersonalizationFavoritesStoreTests: XCTestCase {

    private let suite = "PersonalizationFavoritesStoreTests"
    private var defaults: UserDefaults!
    private var sdk: FakeSDK!
    private var now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        sdk = FakeSDK(shopId: "favorites-store-tests")
        now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = nil
        sdk = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// A store over the test's defaults and clock, as a launch of the app would make it.
    private func store() -> PersonalizationFavorites {
        let store = PersonalizationFavorites(shopId: sdk.shopId, defaults: defaults, now: { [unowned self] in self.now })
        store.bind(sdk)
        return store
    }

    private func product(_ id: String, price: String = "10 ₽", oldPrice: String? = nil, image: String? = nil, rating: String? = nil) -> PersonalizationProduct {
        PersonalizationProduct(
            id: id, name: "Product \(id)", price: price, imageUrl: image, brand: "Brand",
            ratingValue: rating, reviews: rating == nil ? 0 : 12, oldPrice: oldPrice,
            discount: oldPrice == nil ? nil : "-15%", actionText: "Add to cart",
            url: "https://shop.example/p/\(id)", deeplink: "shop://p/\(id)"
        )
    }

    private var stored: String? {
        defaults.string(forKey: PersonalizationFavorites.storageKey)
    }

    /// The favorites events the SDK was asked to send, in order; any other event is "other".
    private var events: [String] {
        sdk.trackedEvents.map { event -> String in
            switch event {
            case .productAddedToFavorites(let id): return "wish \(id)"
            case .productRemovedFromFavorites(let id): return "remove_wish \(id)"
            case .synchronizeFavorites(let ids): return "full_wish \(ids)"
            default: return "other"
            }
        }
    }

    private func days(_ count: Double) -> TimeInterval {
        count * 24 * 60 * 60
    }

    // MARK: - Order and events

    func testAnAddGoesOnTopAndSendsWish() {
        let favorites = store()
        favorites.add(product("1"))
        now += 1
        favorites.add(product("2"))

        XCTAssertEqual(favorites.items.map(\.id), ["2", "1"])
        XCTAssertEqual(favorites.ids, ["1", "2"])
        XCTAssertTrue(favorites.contains("1"))
        XCTAssertFalse(favorites.contains("3"))
        XCTAssertEqual(favorites.items.map(\.origin), [.local, .local])
        XCTAssertEqual(favorites.items[1].addedAt, 1_800_000_000_000)
        XCTAssertEqual(favorites.items[0].addedAt, 1_800_000_001_000)
        XCTAssertNil(favorites.items[0].product.actionText, "the button's text is the screen's")
        XCTAssertEqual(events, ["wish 1", "wish 2"])
    }

    func testARepeatedAddSendsNothingKeepsThePlaceAndTakesTheFresherCard() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.add(product("2"))
        now += 60
        favorites.add(product("1", price: "8 ₽"))

        XCTAssertEqual(favorites.items.map(\.id), ["2", "1"])
        XCTAssertEqual(favorites.items[1].product.price, "8 ₽")
        XCTAssertEqual(favorites.items[1].addedAt, 1_800_000_000_000)
        XCTAssertEqual(events, ["wish 1", "wish 2"])
    }

    func testARemoveSendsRemoveWishAndARepeatSendsNothing() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.add(product("2"))
        favorites.remove("1")
        favorites.remove("1")
        favorites.remove("never")

        XCTAssertEqual(favorites.items.map(\.id), ["2"])
        XCTAssertEqual(events, ["wish 1", "wish 2", "remove_wish 1"])
    }

    func testTheHeartSetsAndRemoves() {
        let favorites = store()
        favorites.set(product("1"), favorite: true)
        favorites.set(product("1"), favorite: true)
        favorites.set(product("1"), favorite: false)
        favorites.set(product("1"), favorite: false)

        XCTAssertTrue(favorites.items.isEmpty)
        XCTAssertEqual(events, ["wish 1", "remove_wish 1"])
    }

    func testAProductWithoutAnIdIsNotKept() {
        let favorites = store()
        favorites.add(PersonalizationProduct(id: "", name: "Nameless", price: "1 ₽"))
        favorites.merge([PersonalizationProduct(id: "", name: "Nameless", price: "1 ₽")])

        XCTAssertTrue(favorites.items.isEmpty)
        XCTAssertEqual(events, [])
        XCTAssertNil(stored)
    }

    func testFullWishIsNeverSent() {
        let favorites = store()
        for id in ["1", "2", "3"] { favorites.add(product(id)) }
        favorites.remove("2")
        favorites.merge([product("4"), product("1", price: "5 ₽")])
        favorites.set(product("4"), favorite: false)

        XCTAssertFalse(events.contains { $0.hasPrefix("full_wish") })
        XCTAssertFalse(events.contains("other"))
    }

    // MARK: - Storage

    func testTheListSurvivesARelaunch() {
        let favorites = store()
        favorites.add(product("1", oldPrice: "20 ₽", image: "https://img/1.jpg", rating: "4,7"))
        now += 5
        favorites.add(product("2"))
        favorites.merge([product("3")])
        favorites.remove("2")

        let relaunched = store()
        XCTAssertEqual(relaunched.items.map(\.id), ["1", "3"])
        XCTAssertEqual(relaunched.items.map(\.origin), [.local, .server])
        XCTAssertEqual(relaunched.items.map(\.addedAt), [1_800_000_000_000, 1_800_000_005_000])
        let card = relaunched.items[0].product
        XCTAssertEqual(card.name, "Product 1")
        XCTAssertEqual(card.price, "10 ₽")
        XCTAssertEqual(card.oldPrice, "20 ₽")
        XCTAssertEqual(card.discount, "-15%")
        XCTAssertEqual(card.imageUrl, "https://img/1.jpg")
        XCTAssertEqual(card.brand, "Brand")
        XCTAssertEqual(card.ratingValue, "4,7")
        XCTAssertEqual(card.reviews, 12)
        XCTAssertEqual(card.url, "https://shop.example/p/1")
        XCTAssertEqual(card.deeplink, "shop://p/1")
        XCTAssertEqual(Array(relaunched.removedIds.keys), ["2"], "the removal mark is kept too")
        XCTAssertEqual(events, ["wish 1", "wish 2", "remove_wish 2"], "reading sends nothing")
    }

    func testStorageThatDoesNotReadIsDroppedWithoutACrash() {
        for broken: Any in ["not json", "[1, 2]", "42", Data([0xFF, 0x00]), 3, ["a": 1]] {
            defaults.set(broken, forKey: PersonalizationFavorites.storageKey)
            let favorites = store()
            XCTAssertTrue(favorites.items.isEmpty, "\(broken)")
            XCTAssertNil(defaults.object(forKey: PersonalizationFavorites.storageKey), "\(broken)")
            favorites.add(product("1"))
            XCTAssertEqual(store().items.map(\.id), ["1"], "\(broken)")
            defaults.removeObject(forKey: PersonalizationFavorites.storageKey)
        }
    }

    func testABrokenEntryIsDroppedAndTheRestIsKept() {
        let good = #"{"id":"1","product":{"id":"1","name":"One","price":"1 ₽","reviews":0},"added_at":5,"origin":"local"}"#
        let again = #"{"id":"1","product":{"id":"1","name":"Again","price":"2 ₽","reviews":0},"added_at":6,"origin":"local"}"#
        let noName = #"{"id":"2","product":{"id":"2","price":"1 ₽","reviews":0},"added_at":5,"origin":"local"}"#
        let wrongOrigin = #"{"id":"3","product":{"id":"3","name":"Three","price":"1 ₽","reviews":0},"added_at":5,"origin":"cloud"}"#
        let otherId = #"{"id":"4","product":{"id":"5","name":"Four","price":"1 ₽","reviews":0},"added_at":5,"origin":"local"}"#
        let server = #"{"id":"6","product":{"id":"6","name":"Six","price":"1 ₽","reviews":0},"added_at":7,"origin":"server"}"#
        let removal = #"{"id":"9","removed_at":1800000000000}"#
        let json = #"{"items":[\#(good),\#(again),\#(noName),\#(wrongOrigin),\#(otherId),7,\#(server)],"removed":[\#(removal),{"id":""},"x"]}"#
        defaults.set(json, forKey: PersonalizationFavorites.storageKey)

        let favorites = store()
        XCTAssertEqual(favorites.items.map(\.id), ["1", "6"])
        XCTAssertEqual(favorites.items[0].product.name, "One", "a repeated id keeps the first")
        XCTAssertEqual(favorites.items.map(\.origin), [.local, .server])
        XCTAssertEqual(Array(favorites.removedIds.keys), ["9"])
        XCTAssertEqual(store().items.map(\.id), ["1", "6"], "the cleaned list is written back")
        XCTAssertEqual(events, [])
    }

    // MARK: - Removal marks

    func testARemovalMarkLivesThirtyDays() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.remove("1")

        now += days(29)
        favorites.merge([product("1")])
        XCTAssertTrue(favorites.items.isEmpty, "the server may not have taken remove_wish yet")

        now += days(2)
        favorites.merge([product("1")])
        XCTAssertEqual(favorites.items.map(\.id), ["1"])
        XCTAssertEqual(favorites.items.map(\.origin), [.server])
        XCTAssertTrue(favorites.removedIds.isEmpty)
    }

    func testAnExpiredMarkIsGoneAfterARelaunch() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.remove("1")
        now += days(31)
        XCTAssertTrue(store().removedIds.isEmpty)
    }

    func testAtMost500MarksAreKeptAndTheOldestGo() {
        let favorites = store()
        for index in 0...500 {
            favorites.add(product("\(index)"))
            now += 1
            favorites.remove("\(index)")
        }

        XCTAssertEqual(favorites.removedIds.count, 500)
        XCTAssertNil(favorites.removedIds["0"], "the oldest mark is pushed out")
        XCTAssertNotNil(favorites.removedIds["500"])
        XCTAssertEqual(store().removedIds.count, 500)
        favorites.merge([product("0"), product("1")])
        XCTAssertEqual(favorites.items.map(\.id), ["0"])
    }

    func testAnAddLiftsTheMark() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.remove("1")
        XCTAssertNotNil(favorites.removedIds["1"])

        favorites.add(product("1"))
        XCTAssertNil(favorites.removedIds["1"])
        XCTAssertNil(store().removedIds["1"])
        XCTAssertEqual(events, ["wish 1", "remove_wish 1", "wish 1"])
    }

    // MARK: - Merge

    func testAMarkedProductIsSkipped() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.add(product("2"))
        favorites.remove("1")

        favorites.merge([product("1"), product("2")])
        XCTAssertEqual(favorites.items.map(\.id), ["2"])
    }

    func testALocalProductTakesTheFresherCardInItsPlace() {
        let favorites = store()
        favorites.add(product("1", oldPrice: "20 ₽", image: "https://img/old.jpg", rating: "4,7"))
        favorites.add(product("2"))
        now += 100

        let server = PersonalizationProduct(
            id: "1", name: "Product 1 renamed", price: "9 ₽", imageUrl: "https://img/new.jpg",
            oldPrice: nil, discount: nil
        )
        favorites.merge([server])

        XCTAssertEqual(favorites.items.map(\.id), ["2", "1"], "its place stays")
        let item = favorites.items[1]
        XCTAssertEqual(item.origin, .local)
        XCTAssertEqual(item.addedAt, 1_800_000_000_000)
        XCTAssertEqual(item.product.name, "Product 1 renamed")
        XCTAssertEqual(item.product.price, "9 ₽")
        XCTAssertNil(item.product.oldPrice, "the discount is over")
        XCTAssertNil(item.product.discount)
        XCTAssertEqual(item.product.imageUrl, "https://img/new.jpg")
        XCTAssertEqual(item.product.ratingValue, "4,7", "the answer has no rating: the card's stays")
        XCTAssertEqual(item.product.reviews, 12)
        XCTAssertEqual(item.product.brand, "Brand")
        XCTAssertEqual(item.product.url, "https://shop.example/p/1")
        XCTAssertEqual(store().items[1].product.price, "9 ₽", "the fresher card is kept")
    }

    func testANewProductGoesToTheEndInTheAnswersOrder() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.add(product("2"))

        favorites.merge([product("5"), product("2"), product("4")])
        XCTAssertEqual(favorites.items.map(\.id), ["2", "1", "5", "4"])
        XCTAssertEqual(favorites.items.map(\.origin), [.local, .local, .server, .server])
        XCTAssertNil(favorites.items[2].product.actionText)

        now += 1
        favorites.add(product("6"))
        XCTAssertEqual(favorites.items.map(\.id), ["6", "2", "1", "5", "4"], "a new add still goes on top")
    }

    func testLocalProductsMissingFromTheAnswerStay() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.add(product("2"))

        favorites.merge([product("3")])
        favorites.merge([])
        XCTAssertEqual(favorites.items.map(\.id), ["2", "1", "3"])
    }

    func testAMergeSendsNoEvents() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.merge([product("1", price: "1 ₽"), product("2"), product("3")])
        XCTAssertEqual(events, ["wish 1"])

        favorites.remove("3")
        XCTAssertEqual(events, ["wish 1", "remove_wish 3"], "a product from the server goes with remove_wish too")
    }

    // MARK: - Observers and the store of a shop

    func testObserversHearEveryChangeUntilTheyCancel() {
        let favorites = store()
        var heard: [[String]] = []
        let observation = favorites.observe { heard.append($0.map(\.id)) }

        favorites.add(product("1"))
        favorites.add(product("1"))
        favorites.merge([product("2")])
        favorites.merge([product("2")])
        favorites.remove("1")
        observation.cancel()
        favorites.add(product("3"))

        XCTAssertEqual(heard, [["1"], ["1", "2"], ["2"]], "a change that changes nothing is not heard")
    }

    func testObserversHearOnTheMainQueue() {
        let favorites = store()
        let heard = expectation(description: "heard")
        let observation = favorites.observe { _ in
            XCTAssertTrue(Thread.isMainThread)
            heard.fulfill()
        }
        DispatchQueue.global().async { favorites.add(self.product("1")) }
        wait(for: [heard], timeout: 2)
        observation.cancel()
    }

    func testAListenerNeverEndsOnAStaleList() {
        let favorites = store()
        var heard: [[String]] = []
        let observation = favorites.observe { heard.append($0.map(\.id)) }
        defer { observation.cancel() }

        // A change from a background queue: its delivery waits for the main queue, which is busy here.
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            favorites.merge([self.product("server")])
            done.signal()
        }
        XCTAssertEqual(done.wait(timeout: .now() + 2), .success)
        // A later change on the main queue is heard at once.
        favorites.add(product("tapped"))
        XCTAssertEqual(heard.last, ["tapped", "server"])

        // The background change's delivery comes now: no older list after the newer one.
        spin(until: { false }, seconds: 0.2)
        XCTAssertEqual(heard.last, favorites.items.map(\.id))
        XCTAssertFalse(heard.contains(["server"]), "a list older than one heard already: \(heard)")
    }

    func testAListenerThatChangesTheListLeavesTheOthersOnTheNewOne() {
        let favorites = store()
        var first: [[String]] = []
        var second: [[String]] = []
        let one = favorites.observe { items in
            first.append(items.map(\.id))
            if items.count == 1 { favorites.add(self.product("2")) }
        }
        let two = favorites.observe { second.append($0.map(\.id)) }
        defer { one.cancel(); two.cancel() }

        favorites.add(product("1"))

        XCTAssertEqual(first.last, ["2", "1"])
        XCTAssertEqual(second.last, ["2", "1"], "not the list the first listener changed: \(second)")
    }

    func testEveryChangeFromTheMainQueueIsHeardInOrder() {
        let favorites = store()
        var heard: [[String]] = []
        let observation = favorites.observe { heard.append($0.map(\.id)) }
        defer { observation.cancel() }
        favorites.add(product("1"))
        favorites.add(product("2"))
        favorites.remove("1")
        XCTAssertEqual(heard, [["1"], ["2", "1"], ["2"]])
    }

    func testChangesFromOtherQueuesEndOnTheCurrentList() {
        let favorites = store()
        var heard: [[String]] = []
        let observation = favorites.observe { heard.append($0.map(\.id)) }
        defer { observation.cancel() }
        let group = DispatchGroup()
        for index in 0..<20 {
            DispatchQueue.global().async(group: group) {
                favorites.add(self.product("\(index)"))
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
        XCTAssertTrue(spin(until: { heard.last.map(Set.init) == Set((0..<20).map(String.init)) }))
        XCTAssertEqual(heard.last, favorites.items.map(\.id))
        XCTAssertEqual(Set(heard.map(\.count)).count, heard.count, "every list heard is newer than the one before")
    }

    // MARK: - deleteUserCredentials

    func testAWipeEmptiesTheListAndTheMarksWithoutEventsAndIsHeard() {
        let favorites = store()
        PersonalizationFavorites.use(favorites, forShop: sdk.shopId)
        defer { PersonalizationFavorites.use(nil, forShop: sdk.shopId) }
        favorites.add(product("1"))
        favorites.add(product("2"))
        favorites.remove("2")
        var heard: [[String]] = []
        let observation = favorites.observe { heard.append($0.map(\.id)) }
        defer { observation.cancel() }

        PersonalizationFavorites.forget(shopId: sdk.shopId, defaults: defaults, keyScope: nil)

        XCTAssertTrue(favorites.items.isEmpty)
        XCTAssertTrue(favorites.removedIds.isEmpty, "the removal marks were the deleted customer's too")
        XCTAssertNil(stored)
        XCTAssertEqual(heard, [[]])
        XCTAssertEqual(events, ["wish 1", "wish 2", "remove_wish 2"], "a wipe sends nothing")
        XCTAssertTrue(store().items.isEmpty, "nothing comes back on the next launch")

        favorites.merge([product("2")])
        XCTAssertEqual(favorites.items.map(\.id), ["2"], "a product removed before the wipe is no longer held back")
    }

    func testAMergeOfAnAnswerAskedForBeforeAWipeIsDropped() {
        let favorites = store()
        PersonalizationFavorites.use(favorites, forShop: sdk.shopId)
        defer { PersonalizationFavorites.use(nil, forShop: sdk.shopId) }
        let before = favorites.generation

        PersonalizationFavorites.forget(shopId: sdk.shopId, defaults: defaults, keyScope: nil)
        XCTAssertNotEqual(favorites.generation, before, "a wipe of an empty list is a wipe too")

        XCTAssertFalse(favorites.merge([product("old")], unlessWipedSince: before))
        XCTAssertTrue(favorites.items.isEmpty)
        XCTAssertNil(stored, "nothing written")

        XCTAssertTrue(favorites.merge([product("new")], unlessWipedSince: favorites.generation))
        XCTAssertEqual(favorites.items.map(\.id), ["new"])
        favorites.merge([product("host")])
        XCTAssertEqual(favorites.items.map(\.id), ["new", "host"], "the public merge knows no generation")
    }

    func testAWipeOfAShopWhoseStoreWasNotTakenClearsTheDevice() {
        let favorites = store()
        favorites.add(product("1"))
        favorites.remove("1")
        favorites.add(product("2"))
        XCTAssertNotNil(stored)

        PersonalizationFavorites.forget(shopId: sdk.shopId, defaults: defaults, keyScope: nil)

        XCTAssertNil(stored)
        let next = store()
        XCTAssertTrue(next.items.isEmpty)
        XCTAssertTrue(next.removedIds.isEmpty)
    }

    func testAWipeTakesOnlyItsShopsKey() {
        let mine = PersonalizationFavorites(shopId: sdk.shopId, defaults: defaults, keyScope: "mine")
        let other = PersonalizationFavorites(shopId: "other", defaults: defaults, keyScope: "other")
        mine.merge([product("1")])
        other.merge([product("2")])

        PersonalizationFavorites.forget(shopId: sdk.shopId, defaults: defaults, keyScope: "mine")

        XCTAssertTrue(PersonalizationFavorites(shopId: sdk.shopId, defaults: defaults, keyScope: "mine").items.isEmpty)
        XCTAssertEqual(PersonalizationFavorites(shopId: "other", defaults: defaults, keyScope: "other").items.map(\.id), ["2"])
    }

    func testOneStorePerShop() {
        let shop = "favorites-of-\(UUID().uuidString)"
        let other = "favorites-of-\(UUID().uuidString)"
        defer {
            for id in [shop, other] {
                PersonalizationFavorites.use(nil, forShop: id)
                UserDefaults().removePersistentDomain(forName: StoragePartition.suiteName(for: id))
            }
        }
        let first = FakeSDK(shopId: shop)
        let second = FakeSDK(shopId: shop)

        let store = PersonalizationFavorites.of(first)
        XCTAssertTrue(PersonalizationFavorites.of(second) === store)
        XCTAssertFalse(PersonalizationFavorites.of(FakeSDK(shopId: other)) === store)

        store.add(product("1"))
        XCTAssertEqual(second.trackedEvents.count, 1, "the events go with the instance it was last taken with")
        XCTAssertEqual(first.trackedEvents.count, 0)
    }
}

/// For the tests that import the SDK the way an app does (`PersonalizationFavoritesPublicApiTests`):
/// what they may not reach themselves.
enum FavoritesTestSupport {

    /// The favorites events `sdk` was asked to send, in order; any other event is "other".
    static func events(of sdk: FakeSDK) -> [String] {
        sdk.trackedEvents.map { event -> String in
            switch event {
            case .productAddedToFavorites(let id): return "wish \(id)"
            case .productRemovedFromFavorites(let id): return "remove_wish \(id)"
            case .synchronizeFavorites(let ids): return "full_wish \(ids)"
            default: return "other"
            }
        }
    }

    /// Forgets the shop's store and its partition on the device.
    static func forget(shop: String) {
        PersonalizationFavorites.use(nil, forShop: shop)
        UserDefaults().removePersistentDomain(forName: StoragePartition.suiteName(for: shop))
    }
}
