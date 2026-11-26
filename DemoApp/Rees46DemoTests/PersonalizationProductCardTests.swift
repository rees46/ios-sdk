import XCTest
@testable import REES46

/// The list card in a narrow column (a 360 pt phone, a large font): the discount badge and the
/// button move under the price instead of squeezing each other; a wide column keeps one line.
/// A grid card with long prices puts the old price above the price instead of cutting it.
final class PersonalizationProductCardTests: XCTestCase {

    /// The heights of the design file, 390, 327 and 120 with a rating; without it the row of 24 and its gap are gone.
    func testTheCardsAreAsTallAsInTheDesign() {
        let cards: [(PersonalizationProductCard.CardType, width: CGFloat, rated: CGFloat, plain: CGFloat)] = [
            (.carousel, 220, 390, 358), (.grid, 161, 327, 295), (.list, 391, 120, 120)
        ]
        for (type, width, rated, plain) in cards {
            for (rating, height) in [("4,7", rated), (nil, plain)] as [(String?, CGFloat)] {
                let card = PersonalizationProductCard(type: type)
                card.show(PersonalizationProduct(
                    id: "1", name: "Product", price: "Price", brand: "Brand", ratingValue: rating, oldPrice: "Old price", discount: "-15%", actionText: "Action"
                ))
                XCTAssertEqual(KitTest.fit(card, width: width).height, height, accuracy: 0.5, "\(type), rating \(rating ?? "none")")
            }
        }
    }

    /// The master component of the design: the radius of the image, the discount at the bottom left
    /// of the image (at the price in the list), the prices and the old price of 14/20.
    func testTheCardsHaveTheLookOfTheDesign() throws {
        let cards: [(PersonalizationProductCard.CardType, width: CGFloat, radius: CGFloat, price: (CGFloat, CGFloat))] = [
            (.carousel, 220, 12, (20, 32)), (.grid, 161, 10, (18, 28)), (.list, 391, 8, (16, 24))
        ]
        for (type, width, radius, price) in cards {
            let card = PersonalizationProductCard(type: type)
            card.show(PersonalizationProduct(
                id: "1", name: "Product", price: "Price", brand: "Brand", ratingValue: "4,7", reviews: 12, oldPrice: "Old price", discount: "-15%", actionText: "Action"
            ))
            KitTest.fit(card, width: width)
            XCTAssertEqual(card.image.layer.cornerRadius, radius, "\(type)")
            XCTAssertTrue(card.image.clipsToBounds)
            let image = KitTest.frame(card.image, in: card)
            let badge = try XCTUnwrap(KitTest.visible(PersonalizationBadge.self, in: card).first)
            XCTAssertEqual(badge.view, .danger)
            XCTAssertEqual(badge.size, .sm)
            let priceLabel = try XCTUnwrap(KitTest.label("Price", in: card))
            let old = try XCTUnwrap(KitTest.label("Old price", in: card))
            assertText(priceLabel, price.0, price.1, .semibold, PersonalizationColor.textPrimary)
            assertText(old, 14, 20, .regular, PersonalizationColor.textHint)
            XCTAssertNotNil(old.attributedText?.attribute(.strikethroughStyle, at: 0, effectiveRange: nil), "struck through")
            assertText(KitTest.label("Brand", in: card), 12, 16, .regular, PersonalizationColor.textSecondary)
            assertText(KitTest.label("Product", in: card), type == .list ? 14 : 16, type == .list ? 20 : 24, .regular, PersonalizationColor.textPrimary)
            let button = try XCTUnwrap(KitTest.visible(PersonalizationButton.self, in: card).first)
            XCTAssertEqual(button.size, .md)
            XCTAssertEqual(KitTest.frame(button, in: card).height, 40)
            if type == .list {
                XCTAssertEqual(KitTest.frame(badge, in: card).minX - KitTest.frame(priceLabel, in: card).maxX, 8, accuracy: 0.5, "next to the price")
                XCTAssertEqual(KitTest.frame(badge, in: card).midY, KitTest.frame(priceLabel, in: card).midY, accuracy: 0.5)
                XCTAssertEqual(KitTest.frame(old, in: card).minY, KitTest.frame(priceLabel, in: card).maxY, accuracy: 0.5, "under the price")
                XCTAssertEqual(KitTest.frame(button, in: card).maxX, width, accuracy: 0.5, "at the end")
            } else {
                XCTAssertEqual(KitTest.frame(badge, in: card).minX, image.minX + 4, accuracy: 0.5, "\(type)")
                XCTAssertEqual(KitTest.frame(badge, in: card).maxY, image.maxY - 4, accuracy: 0.5, "\(type)")
                XCTAssertEqual(KitTest.frame(old, in: card).minX - KitTest.frame(priceLabel, in: card).maxX, 8, accuracy: 0.5)
                XCTAssertEqual(KitTest.frame(button, in: card).width, width, "full width")
            }
        }
    }

    func testWideListCardKeepsPriceAndButtonOnOneLine() {
        let card = listCard()
        layOut(card, width: 600)

        XCTAssertLessThan(frame(of: buttonOf(card), in: card).minY, frame(of: label("7 990 ₽", in: card), in: card).maxY)
        XCTAssertLessThan(frame(of: badgeOf(card), in: card).minY, frame(of: label("7 990 ₽", in: card), in: card).maxY)
    }

    func testNarrowListCardMovesTheButtonUnderThePriceToTheRightEdge() {
        let card = listCard()
        layOut(card, width: 280)

        let button = frame(of: buttonOf(card), in: card)
        XCTAssertGreaterThanOrEqual(button.minY, frame(of: label("9 990 ₽", in: card), in: card).maxY)
        XCTAssertEqual(button.maxX, card.bounds.maxX, accuracy: 0.5)
        XCTAssertEqual(frame(of: label("7 990 ₽", in: card), in: card).minX, 120 + PersonalizationSpacing.lg, accuracy: 0.5)
    }

    func testBadgeMovesUnderThePriceWhenEvenTheyDoNotFit() {
        let card = listCard()
        layOut(card, width: 200)

        XCTAssertGreaterThanOrEqual(frame(of: badgeOf(card), in: card).minY, frame(of: label("7 990 ₽", in: card), in: card).maxY)
    }

    func testTheListMeasuresTheWrappedCardTaller() {
        let card = listCard()
        let wide = height(of: card, width: 600)
        let narrow = height(of: card, width: 280)

        XCTAssertGreaterThan(narrow, wide)
    }

    func testAMeasuredGridCardSwitchedToTheListMeasuresAsAList() {
        let card = gridCard()
        _ = height(of: card, width: 171)

        card.type = .list

        XCTAssertGreaterThanOrEqual(height(of: card, width: 358), 120)
    }

    /// A cell's card switched from the grid to the list and given the next product: the old price
    /// the grid hid shows again, and the button moves under the price.
    func testAGridCardSwitchedToTheListShowsTheOldPriceTheGridHid() {
        let card = PersonalizationProductCard(type: .grid)
        card.show(PersonalizationProduct(id: "1", name: "Mouse", price: "14 990 ₽", actionText: "Add to cart"))
        layOut(card, width: 171)

        card.type = .list
        card.show(PersonalizationProduct(
            id: "2", name: "Power supply", price: "48 990 ₽", oldPrice: "62 990 ₽", discount: "-22%", actionText: "Add to cart"
        ))
        layOut(card, width: 358)

        let old = label("62 990 ₽", in: card)
        XCTAssertEqual(frame(of: old, in: card).width, old.intrinsicContentSize.width, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(frame(of: buttonOf(card), in: card).minY, frame(of: old, in: card).maxY)
    }

    func testLongGridPricesPutTheOldPriceAboveThePrice() {
        let card = gridCard()
        layOut(card, width: 160)

        let price = frame(of: label("799 990 ₽", in: card), in: card)
        let old = frame(of: label("1 574 990 ₽", in: card), in: card)
        XCTAssertLessThanOrEqual(old.maxY, price.minY + 0.5)
        XCTAssertEqual(old.minX, price.minX, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(old.width, label("1 574 990 ₽", in: card).intrinsicContentSize.width - 0.5)
    }

    func testGridPricesThatFitStayOnOneLine() {
        let card = gridCard()
        layOut(card, width: 400)

        let price = frame(of: label("799 990 ₽", in: card), in: card)
        let old = frame(of: label("1 574 990 ₽", in: card), in: card)
        XCTAssertGreaterThan(old.minX, price.maxX)
        XCTAssertGreaterThan(old.maxY, price.minY)
    }

    // MARK: - Helpers

    private func gridCard() -> PersonalizationProductCard {
        let card = PersonalizationProductCard(type: .grid)
        card.brand = "Bang & Olufsen"
        card.name = "TV"
        card.price = "799 990 ₽"
        card.oldPrice = "1 574 990 ₽"
        card.discount = "-49%"
        card.actionText = "Add to cart"
        return card
    }

    private func listCard() -> PersonalizationProductCard {
        let card = PersonalizationProductCard(type: .list)
        card.imageAspect = .landscape
        card.name = "Mouse"
        card.price = "7 990 ₽"
        card.oldPrice = "9 990 ₽"
        card.discount = "-20%"
        card.actionText = "Add to cart"
        return card
    }

    /// Measured the way the kit's lists measure a cell: fixed width, height by content.
    private func height(of card: UIView, width: CGFloat) -> CGFloat {
        card.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
    }

    private func layOut(_ card: UIView, width: CGFloat) {
        card.frame = CGRect(x: 0, y: 0, width: width, height: height(of: card, width: width))
        card.layoutIfNeeded()
        // The wrap is decided in layoutSubviews; the second pass places the stacks it changed.
        card.layoutIfNeeded()
    }

    private func frame(of view: UIView, in card: UIView) -> CGRect {
        view.convert(view.bounds, to: card)
    }

    private func all(_ root: UIView) -> [UIView] {
        [root] + root.subviews.flatMap(all)
    }

    private func label(_ text: String, in card: UIView) -> UILabel {
        all(card).compactMap { $0 as? UILabel }.first { ($0.attributedText?.string ?? $0.text) == text }!
    }

    private func buttonOf(_ card: UIView) -> PersonalizationButton {
        all(card).compactMap { $0 as? PersonalizationButton }.first!
    }

    private func badgeOf(_ card: UIView) -> PersonalizationBadge {
        all(card).compactMap { $0 as? PersonalizationBadge }.first { !$0.isHidden }!
    }
}
