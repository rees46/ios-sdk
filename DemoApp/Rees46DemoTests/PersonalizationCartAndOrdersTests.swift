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

    // MARK: - Order product

    func testTheOrderProductHasTheSizesOfTheDesign() throws {
        let product = PersonalizationOrderProduct(price: "$ 500", quantityText: "2 pcs")
        XCTAssertEqual(KitTest.fit(product), CGSize(width: 100, height: 128))
        XCTAssertEqual(KitTest.frame(product.image, in: product), CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(product.image.layer.cornerRadius, 8)
        let badge = try XCTUnwrap(KitTest.visible(PersonalizationBadge.self, in: product).first)
        XCTAssertEqual(badge.size, .sm)
        XCTAssertEqual(badge.view, .secondary)
        XCTAssertEqual(KitTest.frame(badge, in: product).minX, 4, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(badge, in: product).maxY, 96, accuracy: 0.5)
        assertText(KitTest.label("$ 500", in: product), 16, 24, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(product.accessibilityLabel, "2 pcs, $ 500")

        product.quantityText = nil
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: product).count, 0)
    }

    func testTheOrderProductTakesTouchesOnlyWithACallback() {
        let product = PersonalizationOrderProduct(price: "$ 500")
        KitTest.fit(product)
        XCTAssertFalse(product.point(inside: CGPoint(x: 50, y: 50), with: nil))
        XCTAssertEqual(product.accessibilityTraits, .staticText)
        var taps = 0
        product.onTap = { taps += 1 }
        XCTAssertTrue(product.point(inside: CGPoint(x: 50, y: 50), with: nil))
        XCTAssertEqual(product.accessibilityTraits, .button)
        product.sendActions(for: .touchUpInside)
        XCTAssertEqual(taps, 1)
    }

    // MARK: - Order card

    private func orderCard(_ products: Int = 4) -> PersonalizationOrderCard {
        let card = PersonalizationOrderCard()
        card.title = "Order info"
        card.delivery = "Delivery info"
        card.actionText = "Rate the products"
        card.onAction = {}
        card.products = (0..<products).map { .init(image: .image(UIImage()), quantityText: "\($0 + 1) pcs", price: "$ \($0)") }
        return card
    }

    func testTheOrderCardHasTheSizesOfTheDesign() throws {
        let card = orderCard()
        XCTAssertEqual(KitTest.fit(card, width: 360).height, 270, accuracy: 0.5)
        XCTAssertEqual(card.layer.cornerRadius, 16)
        XCTAssertEqual(card.layer.borderWidth, 1)
        XCTAssertTrue(card.clipsToBounds)
        XCTAssertNil(card.backgroundColor, "no fill")
        let title = try XCTUnwrap(KitTest.label("Order info", in: card))
        let delivery = try XCTUnwrap(KitTest.label("Delivery info", in: card))
        assertText(title, 20, 28, .semibold, PersonalizationColor.textPrimary)
        assertText(delivery, 16, 20, .regular, PersonalizationColor.textPrimary)
        XCTAssertEqual(KitTest.frame(title, in: card).origin, CGPoint(x: 33, y: 13), "the paddings are from the border")
        XCTAssertEqual(KitTest.frame(delivery, in: card).minY, 41, accuracy: 0.5)

        let products = KitTest.views(PersonalizationOrderProduct.self, in: card)
        XCTAssertEqual(KitTest.frame(products[0], in: card).origin, CGPoint(x: 17, y: 73))
        XCTAssertEqual(KitTest.frame(products[1], in: card).minX, 121, accuracy: 0.5)
        let scroll = KitTest.views(UIScrollView.self, in: card)[0]
        XCTAssertEqual(KitTest.frame(scroll, in: card).maxX, 360, accuracy: 0.5, "under the border to the edge")
        XCTAssertEqual(scroll.contentSize.width, 17 + 412 + 17, accuracy: 0.5)
        let button = try XCTUnwrap(buttons(card).first)
        XCTAssertEqual(KitTest.frame(button, in: card), CGRect(x: 17, y: 213, width: 326, height: 40))
        XCTAssertEqual(button.view, .primary)
        XCTAssertEqual(button.size, .md)
    }

    func testTheBarOfTheOrderCardHasTheColourOfTheStatusAndTheHeightOfTheHeading() {
        let colors: [(PersonalizationOrderCard.Status, UIColor)] = [
            (.neutral, PersonalizationColor.neutralSubtle), (.info, PersonalizationColor.semanticInfo),
            (.success, PersonalizationColor.semanticSuccess), (.warning, PersonalizationColor.semanticWarning),
            (.danger, PersonalizationColor.semanticDanger)
        ]
        let card = orderCard()
        card.title = String(repeating: "Expected on the 7th of October ", count: 3)
        KitTest.fit(card, width: 360)
        let bar = KitTest.views(UIView.self, in: card).first { $0.bounds.width == 4 && $0.layer.cornerRadius == 2 }
        XCTAssertEqual(card.status, .neutral)
        XCTAssertGreaterThan(bar?.bounds.height ?? 0, 48, "as tall as a title of several lines")
        for (status, color) in colors {
            card.status = status
            assertColor(bar?.backgroundColor, color, "\(status)")
        }
    }

    func testThePartsOfTheOrderCardThatHaveNothingToShowAreHidden() {
        let card = orderCard(0)
        card.delivery = nil
        card.onAction = nil
        XCTAssertEqual(KitTest.fit(card, width: 360).height, 58, accuracy: 0.5, "the paddings of 12 and 16, the border and the title")
        XCTAssertEqual(buttons(card).count, 0)
    }

    func testTheCallbacksOfTheOrderCard() throws {
        var log: [String] = []
        let card = orderCard()
        let gesture = try XCTUnwrap(tap(card))
        XCTAssertFalse(gesture.isEnabled)
        card.onTap = { log.append("card") }
        XCTAssertTrue(gesture.isEnabled)
        card.onAction = { log.append("action") }
        KitTest.fit(card, width: 360)
        let products = KitTest.views(PersonalizationOrderProduct.self, in: card)
        XCTAssertFalse(products[1].point(inside: CGPoint(x: 10, y: 10), with: nil), "goes to the card")
        card.onProductTap = { log.append("product \($0)") }
        XCTAssertTrue(products[1].point(inside: CGPoint(x: 10, y: 10), with: nil))
        products[1].sendActions(for: .touchUpInside)
        buttons(card)[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(log, ["product 1", "action"])
        let touch = ControlTouch()
        touch.hit = products[0]
        XCTAssertFalse(card.gestureRecognizer(gesture, shouldReceive: touch))
        touch.hit = card
        XCTAssertTrue(card.gestureRecognizer(gesture, shouldReceive: touch))
    }

    func testTheHostLoadsThePicturesOfTheProducts() {
        let card = PersonalizationOrderCard()
        var loaded: [String] = []
        card.products = [.init(image: .url("a")), .init(image: .image(UIImage())), .init()]
        card.imageLoader = { _, url in loaded.append(url) }
        XCTAssertEqual(loaded, ["a"])
        let images = KitTest.views(PersonalizationOrderProduct.self, in: card).map(\.image.imageView.image)
        XCTAssertNil(images[0])
        XCTAssertNotNil(images[1])
        XCTAssertNil(images[2])
        card.products = [.init(image: .url("b"))]
        XCTAssertEqual(loaded, ["a", "b"])
    }

    // MARK: - Profile card

    func testTheProfileCard() throws {
        let card = PersonalizationProfileCard(name: "User Name", details: "+7 (123) 123-45-67")
        card.avatar.initials = "UN"
        XCTAssertEqual(KitTest.fit(card, width: 402).height, 80)
        XCTAssertEqual(card.avatar.size, .lg)
        XCTAssertEqual(KitTest.frame(card.avatar, in: card), CGRect(x: 0, y: 0, width: 80, height: 80))
        XCTAssertEqual(buttons(card).count, 0, "no callback, no button")
        let name = try XCTUnwrap(KitTest.label("User Name", in: card))
        let details = try XCTUnwrap(KitTest.label("+7 (123) 123-45-67", in: card))
        assertText(name, 20, 32, .semibold, PersonalizationColor.textPrimary)
        assertText(details, 14, 20, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(KitTest.frame(name, in: card).minX, 96, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(name, in: card).minY, 14, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(details, in: card).minY, 46, accuracy: 0.5)
    }

    func testTheEditButtonOfTheProfileCardComesWithItsCallback() throws {
        let card = PersonalizationProfileCard(name: "User Name")
        var edits = 0
        card.onEdit = { edits += 1 }
        KitTest.fit(card, width: 402)
        let button = try XCTUnwrap(buttons(card).first)
        XCTAssertEqual(KitTest.frame(button, in: card), CGRect(x: 362, y: 20, width: 40, height: 40))
        XCTAssertEqual(button.iconStart, PersonalizationIcons.penPaper)
        assertColor(icon(button)?.tintColor, PersonalizationColor.textPrimary)
        XCTAssertEqual(button.accessibilityLabel, "Edit")
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(edits, 1)
        XCTAssertEqual(KitTest.texts(in: card), ["User Name"])
    }

    // MARK: - Category card

    func testTheCategoryCardFillsItsWidth() throws {
        let card = PersonalizationCategoryCard(title: "Category")
        XCTAssertEqual(KitTest.fit(card, width: 177), CGSize(width: 177, height: 205))
        XCTAssertEqual(KitTest.frame(card.image, in: card), CGRect(x: 0, y: 0, width: 177, height: 177))
        XCTAssertEqual(card.image.layer.cornerRadius, 10)
        assertText(KitTest.label("Category", in: card), 16, 24, .semibold, PersonalizationColor.textPrimary)
        let long = PersonalizationCategoryCard(title: "Plumbing, tools and heating")
        XCTAssertEqual(KitTest.fit(long, width: 177).height, 229, "the title wraps")
    }

    func testTheCategoryCardIsAButtonOnlyWithACallback() {
        let card = PersonalizationCategoryCard(title: "Category")
        KitTest.fit(card, width: 177)
        XCTAssertFalse(card.point(inside: CGPoint(x: 10, y: 10), with: nil))
        XCTAssertEqual(card.accessibilityLabel, "Category")
        XCTAssertEqual(card.accessibilityTraits, .staticText)
        var taps = 0
        card.onTap = { taps += 1 }
        XCTAssertTrue(card.point(inside: CGPoint(x: 10, y: 10), with: nil))
        XCTAssertEqual(card.accessibilityTraits, .button)
        card.sendActions(for: .touchUpInside)
        XCTAssertEqual(taps, 1)
    }

    // MARK: - Cart bar

    func testTheCartBarHasTheSizesOfTheDesign() throws {
        let bar = PersonalizationCartBar(caption: "5 products for:", total: "$ 8 450", oldTotal: "$ 12 450", actionText: "Checkout")
        XCTAssertEqual(KitTest.fit(bar, width: 381).height, 88, accuracy: 0.5)
        let caption = try XCTUnwrap(KitTest.label("5 products for:", in: bar))
        let total = try XCTUnwrap(KitTest.label("$ 8 450", in: bar))
        let old = try XCTUnwrap(KitTest.label("$ 12 450", in: bar))
        assertText(caption, 16, 24, .regular, PersonalizationColor.textSecondary)
        assertText(total, 20, 32, .semibold, PersonalizationColor.textPrimary)
        assertText(old, 16, 24, .semibold, PersonalizationColor.textHint)
        XCTAssertNil(old.attributedText?.attribute(.strikethroughStyle, at: 0, effectiveRange: nil), "not struck through")
        XCTAssertEqual(KitTest.frame(caption, in: bar).origin, CGPoint(x: 20, y: 16))
        XCTAssertEqual(KitTest.frame(total, in: bar).minY, 40, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(old, in: bar).minX - KitTest.frame(total, in: bar).maxX, 8, accuracy: 0.5)
        let button = try XCTUnwrap(buttons(bar).first)
        XCTAssertEqual(KitTest.frame(button, in: bar).maxX, 361, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(button, in: bar).midY, 44, accuracy: 0.5)
        XCTAssertEqual(button.view, .primary)
        XCTAssertEqual(button.size, .md)
        XCTAssertEqual(KitTest.views(PersonalizationModalBar.self, in: bar)[0].overrideUserInterfaceStyle, .dark)
        var actions = 0
        bar.onAction = { actions += 1 }
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(actions, 1)
    }

    func testTheButtonOfTheCartBarMovesUnderTheTextWhenItDoesNotFit() throws {
        let bar = PersonalizationCartBar(caption: "5 products for:", total: "$ 8 450 000", oldTotal: "$ 12 450 000", actionText: "Place the order")
        KitTest.fit(bar, width: 320)
        let total = try XCTUnwrap(KitTest.label("$ 8 450 000", in: bar))
        let button = try XCTUnwrap(buttons(bar).first)
        XCTAssertGreaterThanOrEqual(KitTest.frame(button, in: bar).minY, KitTest.frame(total, in: bar).maxY)
        XCTAssertEqual(KitTest.frame(button, in: bar).minX, 20, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(button, in: bar).maxY, bar.bounds.height - 16, accuracy: 0.5)
    }

    func testADisabledButtonOfTheCartBarStaysInPlace() throws {
        let bar = PersonalizationCartBar(caption: "5 products for:", total: "$ 8 450", actionText: "Checkout")
        let height = KitTest.fit(bar, width: 381).height
        let button = try XCTUnwrap(buttons(bar).first)
        let frame = KitTest.frame(button, in: bar)
        XCTAssertTrue(bar.actionEnabled)
        bar.actionEnabled = false
        bar.layoutIfNeeded()
        XCTAssertFalse(button.isEnabled)
        XCTAssertTrue(button.accessibilityTraits.contains(.notEnabled))
        XCTAssertEqual(buttons(bar).count, 1, "drawn, not hidden")
        XCTAssertEqual(bar.bounds.height, height)
        XCTAssertEqual(KitTest.frame(button, in: bar), frame)
        bar.actionText = "Place the order"
        XCTAssertFalse(button.isEnabled, "other texts keep it")
        bar.actionEnabled = true
        XCTAssertTrue(button.isEnabled)
    }

    func testThePartsOfTheCartBarAreOptional() {
        let bar = PersonalizationCartBar(total: "$ 8 450")
        XCTAssertEqual(KitTest.fit(bar, width: 381).height, 64, accuracy: 0.5)
        XCTAssertEqual(KitTest.texts(in: bar), ["$ 8 450"])
        XCTAssertEqual(buttons(bar).count, 0)
    }
}

/// A touch on a set view.
private final class ControlTouch: UITouch {
    var hit: UIView?
    override var view: UIView? { hit }
}
