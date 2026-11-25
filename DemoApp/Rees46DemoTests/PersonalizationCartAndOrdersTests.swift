import XCTest
@testable import REES46

/// The cards of the cart and of the orders: the sizes of the design, the parts that are drawn only
/// with their callbacks, the quantity within its limits, and the rows that wrap on a narrow screen.
final class PersonalizationCartAndOrdersTests: XCTestCase {

    private func buttons(_ view: UIView) -> [PersonalizationButton] {
        KitTest.visible(PersonalizationButton.self, in: view)
    }

    private func icon(_ button: PersonalizationButton?) -> UIImageView? {
        button.flatMap { KitTest.visible(UIImageView.self, in: $0).first }
    }

    private func tap(_ view: UIView?) -> UITapGestureRecognizer? {
        view?.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first
    }

    // MARK: - Cart item

    private func cartItem(_ configure: (PersonalizationCartItem) -> Void = { _ in }) -> PersonalizationCartItem {
        let item = PersonalizationCartItem()
        item.price = "$ 1 000"
        item.oldPrice = "$ 1 550"
        item.name = "Product"
        item.actionText = "Buy"
        configure(item)
        return item
    }

    private func everything(_ item: PersonalizationCartItem) {
        item.onSelectedChange = { _ in }
        item.onFavoriteChange = { _ in }
        item.onRemove = {}
        item.onQuantityChange = { _ in }
        item.onAction = {}
        item.onTap = {}
    }

    private func field(_ item: PersonalizationCartItem) -> PersonalizationInputField {
        KitTest.views(PersonalizationInputField.self, in: item)[0]
    }

    private func plate(_ item: PersonalizationCartItem) -> UIControl? {
        KitTest.visible(PersonalizationCheckbox.self, in: item).first?.superview as? UIControl
    }

    func testTheCartItemHasTheSizesOfTheDesign() throws {
        let item = cartItem(everything)
        XCTAssertEqual(KitTest.fit(item, width: 391).height, 156)
        XCTAssertEqual(KitTest.frame(item.image, in: item), CGRect(x: 0, y: 0, width: 120, height: 120))
        XCTAssertEqual(item.image.layer.cornerRadius, 8)

        let price = try XCTUnwrap(KitTest.label("$ 1 000", in: item))
        let old = try XCTUnwrap(KitTest.label("$ 1 550", in: item))
        let name = try XCTUnwrap(KitTest.label("Product", in: item))
        assertText(price, 16, 24, .semibold, PersonalizationColor.textPrimary)
        assertText(old, 14, 20, .regular, PersonalizationColor.textHint)
        assertText(name, 14, 20, .regular, PersonalizationColor.textPrimary)
        XCTAssertNil(old.attributedText?.attribute(.strikethroughStyle, at: 0, effectiveRange: nil), "not struck through")
        XCTAssertEqual(KitTest.frame(price, in: item).minX, 132, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(old, in: item).minX - KitTest.frame(price, in: item).maxX, 4, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(name, in: item).minY, 28, accuracy: 0.5)
        XCTAssertEqual(name.numberOfLines, 4)

        let frames = buttons(item).map { KitTest.frame($0, in: item) }
        XCTAssertEqual(frames[0], CGRect(x: 0, y: 124, width: 32, height: 32))
        XCTAssertEqual(frames[1], CGRect(x: 40, y: 124, width: 32, height: 32))
        XCTAssertEqual(frames[2].maxX, 391, accuracy: 0.5)
        XCTAssertEqual(frames[2].height, 32, accuracy: 0.5)
        let number = KitTest.frame(field(item), in: item)
        XCTAssertEqual(number.size, CGSize(width: 110, height: 32))
        XCTAssertEqual(frames[2].minX - number.maxX, 16, accuracy: 0.5)
        XCTAssertEqual(buttons(item)[2].view, .secondary)
        XCTAssertEqual(buttons(item)[2].size, .sm)
    }

    func testTheCheckboxStandsOnItsPlateInTheCornerOfTheImage() throws {
        let item = cartItem(everything)
        KitTest.fit(item, width: 391)
        let plate = try XCTUnwrap(plate(item))
        XCTAssertEqual(KitTest.frame(plate, in: item), CGRect(x: 0, y: 0, width: 24, height: 24))
        assertColor(plate.backgroundColor, PersonalizationColor.brandBackground)
        XCTAssertEqual(plate.layer.cornerRadius, 6)
        XCTAssertEqual(plate.layer.maskedCorners, .layerMaxXMaxYCorner)
        XCTAssertEqual(KitTest.views(PersonalizationCheckbox.self, in: item)[0].frame, CGRect(x: 0, y: 0, width: 20, height: 20))
        XCTAssertTrue(plate.point(inside: CGPoint(x: 43, y: 43), with: nil), "44 from the corner")
        XCTAssertEqual(plate.accessibilityLabel, "Select")
        XCTAssertEqual(plate.accessibilityTraits, .button)
    }

    func testAPartWithoutItsCallbackIsNotDrawn() {
        let item = cartItem()
        KitTest.fit(item, width: 391)
        XCTAssertNil(plate(item))
        XCTAssertEqual(buttons(item).count, 0)
        XCTAssertFalse(field(item).isEnabled, "the field stays, disabled")
        XCTAssertEqual(KitTest.frame(field(item), in: item).maxX, 391, accuracy: 0.5)
        XCTAssertEqual(item.bounds.height, 156)

        item.onAction = {}
        item.actionText = ""
        XCTAssertEqual(buttons(item).count, 0, "nothing to write on the button")
        item.onRemove = {}
        XCTAssertEqual(buttons(item).map(\.accessibilityLabel), ["Remove"])
        item.quantityEnabled = false
        item.onQuantityChange = { _ in }
        XCTAssertFalse(field(item).isEnabled)
        item.quantityEnabled = true
        XCTAssertTrue(field(item).isEnabled)
    }

    func testTheHeartIsFilledAndRedWhenTheItemIsAFavourite() {
        let item = cartItem(everything)
        let heart = buttons(item)[0]
        XCTAssertEqual(heart.iconStart, PersonalizationIcons.heart)
        assertColor(icon(heart)?.tintColor, PersonalizationColor.textSecondary)
        assertColor(icon(buttons(item)[1])?.tintColor, PersonalizationColor.textSecondary)
        item.isFavorite = true
        XCTAssertEqual(heart.iconStart, PersonalizationIcons.heartFill)
        assertColor(icon(heart)?.tintColor, PersonalizationColor.semanticDanger)
        XCTAssertTrue(heart.accessibilityTraits.contains(.selected))
    }

    func testTheCallbacksOfTheCartItem() throws {
        var log: [String] = []
        let item = cartItem {
            $0.onSelectedChange = { log.append("selected \($0)") }
            $0.onFavoriteChange = { log.append("favorite \($0)") }
            $0.onRemove = { log.append("remove") }
            $0.onQuantityChange = { log.append("quantity \($0)") }
            $0.onAction = { log.append("action") }
        }
        KitTest.fit(item, width: 391)
        plate(item)?.sendActions(for: .touchUpInside)
        buttons(item).forEach { $0.sendActions(for: .touchUpInside) }
        KitTest.visible(PersonalizationIconControl.self, in: field(item))[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(log, ["selected true", "favorite true", "remove", "action", "quantity 2"])
        XCTAssertTrue(item.selected)
        XCTAssertTrue(item.isFavorite)
        XCTAssertEqual(item.quantity, 2)
        let checkbox = KitTest.views(PersonalizationCheckbox.self, in: item)[0]
        XCTAssertEqual(checkbox.checkState, .checked)
        XCTAssertEqual(plate(item)?.accessibilityTraits, [.button, .selected])

        item.selected = false
        item.quantity = 7
        XCTAssertEqual(checkbox.checkState, .unchecked)
        XCTAssertEqual(field(item).text, "7")
        XCTAssertEqual(log.count, 5, "the host knows what it has set")
    }

    func testOnlyTheImageAndTheNameOpenTheProduct() throws {
        var taps = 0
        let item = cartItem()
        let name = try XCTUnwrap(KitTest.label("Product", in: item))
        XCTAssertEqual(tap(name)?.isEnabled, false)
        XCTAssertEqual(name.accessibilityTraits, .staticText)
        item.onTap = { taps += 1 }
        XCTAssertEqual(tap(name)?.isEnabled, true)
        XCTAssertEqual(tap(item.image.superview)?.isEnabled, true)
        XCTAssertNil(tap(item))
        XCTAssertEqual(name.accessibilityTraits, .button)
        everything(item)
        let touch = ControlTouch()
        touch.hit = plate(item)
        XCTAssertEqual(tap(item.image.superview).map { item.gestureRecognizer($0, shouldReceive: touch) }, false, "the checkbox takes its own touch")
    }

    func testTheQuantityStaysWithinItsLimits() {
        var numbers: [Int] = []
        let item = cartItem {
            $0.minQuantity = 2
            $0.maxQuantity = 4
            $0.quantity = 3
            $0.onQuantityChange = { numbers.append($0) }
        }
        let field = field(item)
        let steps = KitTest.visible(PersonalizationIconControl.self, in: field)
        steps[0].sendActions(for: .touchUpInside)
        XCTAssertFalse(steps[0].isEnabled)
        steps[1].sendActions(for: .touchUpInside)
        steps[1].sendActions(for: .touchUpInside)
        XCTAssertFalse(steps[1].isEnabled)
        XCTAssertEqual(numbers, [2, 3, 4])

        field.textField.text = "90"
        field.textField.sendActions(for: .editingChanged)
        XCTAssertEqual(numbers, [2, 3, 4], "not a number the cart can hold")
        field.textField.sendActions(for: .editingDidEnd)
        XCTAssertEqual(field.text, "4")
        field.textField.text = ""
        field.textField.sendActions(for: .editingChanged)
        field.textField.sendActions(for: .editingDidEnd)
        XCTAssertEqual(field.text, "4", "an emptied field gets its number back")
        XCTAssertEqual(item.quantity, 4)
    }

    func testTheBottomRowWrapsInsteadOfSqueezing() {
        let item = cartItem(everything)
        item.actionText = "Add to the order"
        KitTest.fit(item, width: 288)
        let frames = buttons(item).map { KitTest.frame($0, in: item) }
        let number = KitTest.frame(field(item), in: item)
        XCTAssertEqual(frames[0].minY, 124, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(number.minY, frames[0].maxY)
        XCTAssertEqual(number.width, 110, "not squeezed")
        XCTAssertEqual(frames[2].maxX, 288, accuracy: 0.5)
        XCTAssertGreaterThan(item.bounds.height, 156)
    }

    func testAnOldPriceThatDoesNotFitGoesUnderThePrice() throws {
        let item = cartItem()
        item.price = "$ 1 000 000 000"
        item.oldPrice = "$ 1 550 000 000"
        KitTest.fit(item, width: 288)
        let price = try XCTUnwrap(KitTest.label("$ 1 000 000 000", in: item))
        let old = try XCTUnwrap(KitTest.label("$ 1 550 000 000", in: item))
        XCTAssertGreaterThanOrEqual(KitTest.frame(old, in: item).minY, KitTest.frame(price, in: item).maxY - 0.5)
        item.oldPrice = nil
        XCTAssertNil(KitTest.label("$ 1 550 000 000", in: item))
    }
}

/// A touch on a set view.
private final class ControlTouch: UITouch {
    var hit: UIView?
    override var view: UIView? { hit }
}
