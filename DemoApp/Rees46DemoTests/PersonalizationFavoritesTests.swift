import XCTest
@testable import REES46

/// The heart of the product card and the favourites of the lists it stands in: no heart without a
/// callback, a tap that flips the heart and the list's own set at once, the host's set over it, and
/// hearts that follow the set when cards are reused.
final class PersonalizationFavoritesTests: XCTestCase {

    private var window: UIWindow!

    override func setUp() {
        super.setUp()
        // Never shown: the lists lay out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    }

    override func tearDown() {
        window = nil
        super.tearDown()
    }

    private let types: [(PersonalizationProductCard.CardType, width: CGFloat, image: CGFloat)] = [(.carousel, 220, 220), (.grid, 161, 161), (.list, 391, 120)]

    private func card(_ type: PersonalizationProductCard.CardType) -> PersonalizationProductCard {
        let card = PersonalizationProductCard(type: type)
        card.show(PersonalizationProduct(
            id: "1", name: "Product", price: "Price", brand: "Brand", ratingValue: "0", oldPrice: "Old price", discount: "-15%", actionText: "Action"
        ))
        return card
    }

    private func heart(_ card: UIView) -> PersonalizationHeartBadge? {
        KitTest.visible(PersonalizationHeartBadge.self, in: card).first
    }

    private func hearts(_ list: UIView) -> [PersonalizationHeartBadge] {
        KitTest.visible(PersonalizationHeartBadge.self, in: list)
    }

    private func products(_ count: Int) -> [PersonalizationProduct] {
        (0..<count).map { PersonalizationProduct(id: "\($0)", name: "Product \($0)", price: "$\($0)", discount: "-15%") }
    }

    // MARK: - Card

    func testWithoutACallbackThereIsNoHeartAndTheDiscountStaysInTheCorner() {
        for (type, width, _) in types {
            let card = card(type)
            KitTest.fit(card, width: width)
            XCTAssertNil(heart(card), "\(type)")
            guard type != .list else { continue }
            let badge = KitTest.visible(PersonalizationBadge.self, in: card)[0]
            let inset: CGFloat = type == .grid ? 4 : 8
            XCTAssertEqual(KitTest.frame(badge, in: card).minY, inset, accuracy: 0.5, "\(type)")
            XCTAssertEqual(KitTest.frame(badge, in: card).maxX, width - inset, accuracy: 0.5, "\(type)")
        }
    }

    func testTheHeartIsMDInTheCornerOfTheImageAndTheDiscountMovesUnderIt() throws {
        for (type, width, image) in types {
            let card = card(type)
            card.onFavoriteChange = { _ in }
            KitTest.fit(card, width: width)
            let heart = try XCTUnwrap(heart(card), "\(type)")
            XCTAssertEqual(KitTest.frame(heart, in: card), CGRect(x: image - 28, y: 4, width: 24, height: 24), "\(type)")
            XCTAssertEqual(heart.accessibilityLabel, "Favorite")
            guard type != .list else { continue }
            let badge = KitTest.visible(PersonalizationBadge.self, in: card)[0]
            XCTAssertEqual(KitTest.frame(badge, in: card).minX, 4, accuracy: 0.5, "\(type)")
            XCTAssertEqual(KitTest.frame(badge, in: card).maxY, image - 4, accuracy: 0.5, "\(type)")
        }
    }

    func testTheHeartGoesAwayWithTheCallbackAndTheDiscountComesBack() {
        let card = card(.grid)
        card.onFavoriteChange = { _ in }
        card.onFavoriteChange = nil
        KitTest.fit(card, width: 161)
        XCTAssertNil(heart(card))
        XCTAssertEqual(KitTest.frame(KitTest.visible(PersonalizationBadge.self, in: card)[0], in: card).minY, 4, accuracy: 0.5)
    }

    func testATapFlipsTheHeartAndIsNotATapOnTheCard() throws {
        let card = card(.grid)
        var changes: [Bool] = []
        card.onFavoriteChange = { changes.append($0) }
        KitTest.fit(card, width: 161)
        let heart = try XCTUnwrap(heart(card))
        heart.sendActions(for: .touchUpInside)
        XCTAssertTrue(card.isFavorite)
        heart.sendActions(for: .touchUpInside)
        XCTAssertFalse(card.isFavorite)
        XCTAssertEqual(changes, [true, false])

        let touch = CardTouch()
        touch.hit = heart
        let tap = try XCTUnwrap(card.gestureRecognizers?.first)
        XCTAssertFalse(card.gestureRecognizer(tap, shouldReceive: touch))
        XCTAssertTrue(card.hitTest(CGPoint(x: 120, y: 40), with: nil) === heart, "44 from the corner")
    }

    func testTheHostSetsTheHeart() throws {
        let card = card(.carousel)
        var changes = 0
        card.onFavoriteChange = { _ in changes += 1 }
        card.isFavorite = true
        XCTAssertEqual(heart(card)?.checked, true)
        XCTAssertEqual(changes, 0)
        card.type = .list
        XCTAssertEqual(heart(card)?.checked, true, "the heart outlives a change of the type")
    }

    // MARK: - Lists

    private func list(_ layout: PersonalizationProductsList.Layout, count: Int = 4) -> PersonalizationProductsList {
        let list = PersonalizationProductsList(layout: layout)
        list.frame = window.bounds
        window.addSubview(list)
        list.products = products(count)
        return list
    }

    func testTheListsHaveNoHeartsWithoutACallback() {
        for layout in [PersonalizationProductsList.Layout.carousel, .grid, .list] {
            let list = list(layout)
            list.favoriteIds = ["1"]
            window.layoutIfNeeded()
            XCTAssertEqual(hearts(list).count, 0, "\(layout)")
        }
    }

    func testATapChangesTheHeartTheSetAndTellsTheProduct() {
        for layout in [PersonalizationProductsList.Layout.carousel, .grid, .list] {
            let list = list(layout)
            var changes: [String] = []
            list.favoriteIds = ["0"]
            list.onFavoriteChange = { changes.append("\($0.id) \($1)") }
            window.layoutIfNeeded()
            XCTAssertEqual(hearts(list).filter(\.checked).count, 1, "\(layout)")

            hearts(list).first { !$0.checked }?.sendActions(for: .touchUpInside)
            hearts(list).first { $0.checked }?.sendActions(for: .touchUpInside)
            XCTAssertEqual(changes.count, 2, "\(layout)")
            XCTAssertEqual(hearts(list).filter(\.checked).count, list.favoriteIds.count, "\(layout)")
            list.removeFromSuperview()
        }
    }

    func testTheSetOfTheHostWins() {
        let list = list(.grid)
        list.onFavoriteChange = { _, _ in }
        window.layoutIfNeeded()
        hearts(list)[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(list.favoriteIds.count, 1)

        list.favoriteIds = ["2", "3"]
        XCTAssertEqual(hearts(list).filter(\.checked).count, 2)
        list.favoriteIds = []
        XCTAssertEqual(hearts(list).filter(\.checked).count, 0)
        list.onFavoriteChange = nil
        XCTAssertEqual(hearts(list).count, 0)
    }

    func testNewAndReusedCardsReadTheSet() {
        let list = list(.grid)
        list.onFavoriteChange = { _, _ in }
        list.favoriteIds = ["7"]
        window.layoutIfNeeded()
        XCTAssertEqual(hearts(list).filter(\.checked).count, 0)
        list.products = products(8)
        list.frame.size.height = 4000
        window.layoutIfNeeded()
        XCTAssertEqual(hearts(list).count, 8)
        XCTAssertEqual(hearts(list).filter(\.checked).count, 1)
    }

    // MARK: - Block and catalogue

    func testTheProductsBlockPassesTheFavouritesOn() {
        let block = PersonalizationProductsBlock(layout: .carousel)
        block.frame = window.bounds
        window.addSubview(block)
        block.products = products(2)
        var changes: [String] = []
        block.favoriteIds = ["0", "1"]
        block.onFavoriteChange = { changes.append("\($0.id) \($1)") }
        window.layoutIfNeeded()
        XCTAssertTrue(hearts(block).allSatisfy(\.checked))
        hearts(block)[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(block.favoriteIds.count, 1)
    }

    func testTheCatalogueKeepsTheFavouritesOverPagesAndLayouts() {
        let catalog = PersonalizationCatalog()
        catalog.frame = window.bounds
        window.addSubview(catalog)
        catalog.products = products(2)
        var changes: [String] = []
        catalog.onFavoriteChange = { changes.append("\($0.id) \($1)") }
        window.layoutIfNeeded()
        XCTAssertEqual(hearts(catalog).count, 2)
        hearts(catalog)[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(catalog.favoriteIds.count, 1)

        catalog.layout = .list
        window.layoutIfNeeded()
        XCTAssertEqual(hearts(catalog).filter(\.checked).count, 1)
        catalog.favoriteIds = ["0", "1"]
        XCTAssertEqual(hearts(catalog).filter(\.checked).count, 2)
        catalog.onFavoriteChange = nil
        XCTAssertEqual(hearts(catalog).count, 0)
    }

    func testTheDeclarativeBlockDoesNotPutOutAHeartUnlessItsSetChanges() {
        let block = PersonalizationRecommenderBlock(code: "code", shopId: "favorites-tests-shop")
        block.setGivenFavoriteIds([])
        block.favoriteIds = ["1"]
        block.setGivenFavoriteIds([])
        XCTAssertEqual(block.favoriteIds, ["1"], "an update for another reason")
        block.setGivenFavoriteIds(["2"])
        XCTAssertEqual(block.favoriteIds, ["2"])
    }
}

/// A touch on a set view.
private final class CardTouch: UITouch {
    var hit: UIView?
    override var view: UIView? { hit }
}
