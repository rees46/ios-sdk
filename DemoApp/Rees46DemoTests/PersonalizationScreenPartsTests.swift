import XCTest
@testable import REES46

/// The parts a screen is put together from: the header, the titles of a page, a section and a day
/// of messages, the menu item, the state, the modal bar and the alert bar.
final class PersonalizationScreenPartsTests: XCTestCase {

    private func buttons(_ view: UIView) -> [PersonalizationButton] {
        KitTest.visible(PersonalizationButton.self, in: view)
    }

    private func icon(_ button: PersonalizationButton) -> UIImageView? {
        KitTest.visible(UIImageView.self, in: button).first
    }

    private func tapAll(_ view: UIView) {
        buttons(view).forEach { $0.sendActions(for: .touchUpInside) }
    }

    // MARK: - Header

    func testTheHeaderPutsTheButtonsAtTheSidesAndTheTitleInTheMiddle() throws {
        let header = PersonalizationHeader(text: "Demo Store", cartCount: 5)
        XCTAssertEqual(KitTest.fit(header, width: 402).height, 48)
        let frames = buttons(header).map { KitTest.frame($0, in: header) }
        XCTAssertEqual(frames, [
            CGRect(x: 16, y: 0, width: 40, height: 40), CGRect(x: 302, y: 0, width: 40, height: 40), CGRect(x: 346, y: 0, width: 40, height: 40)
        ])
        XCTAssertEqual(buttons(header).map(\.iconStart), [PersonalizationIcons.spacingMd, PersonalizationIcons.shoppingCart, PersonalizationIcons.userHexagon])
        let label = KitTest.label("Demo Store", in: header)
        assertText(label, 18, 28, .semibold, PersonalizationColor.textSecondary)
        XCTAssertEqual(try XCTUnwrap(label).frame.midX, 201, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(label).frame.midY, 20, accuracy: 0.5)

        let badge = KitTest.visible(PersonalizationBadge.self, in: header)[0]
        XCTAssertEqual(badge.size, .sm)
        XCTAssertEqual(badge.view, .primary)
        XCTAssertEqual(badge.frame.minY, 0)
        XCTAssertEqual(badge.frame.maxX, 342, accuracy: 0.5)
        XCTAssertTrue(header.hitTest(CGPoint(x: 335, y: 5), with: nil) is PersonalizationButton, "the badge does not take the touch")
    }

    func testTheCartBadgeIsHiddenAtZeroAndWhenSwitchedOff() {
        let header = PersonalizationHeader(text: "Demo Store")
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: header).count, 0)
        header.cartCount = 12
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: header).first?.text, "12")
        XCTAssertEqual(buttons(header)[1].accessibilityValue, "12")
        header.showCartCount = false
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: header).count, 0)
        header.showCartCount = true
        header.showCart = false
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: header).count, 0)
        XCTAssertEqual(buttons(header).map(\.accessibilityLabel), ["Menu", "Account"])
    }

    func testTheHeaderReportsItsButtonsAndHidesThem() {
        let header = PersonalizationHeader(text: "Demo Store")
        var taps: [String] = []
        header.onMenu = { taps.append("menu") }
        header.onCart = { taps.append("cart") }
        header.onAccount = { taps.append("account") }
        tapAll(header)
        XCTAssertEqual(taps, ["menu", "cart", "account"])
        XCTAssertTrue(buttons(header).allSatisfy { $0.isAccessibilityElement && $0.accessibilityTraits.contains(.button) })
        header.showMenu = false
        header.showAccount = false
        XCTAssertEqual(buttons(header).count, 1)
    }

    func testALongTitleStaysBetweenTheButtons() throws {
        let text = String(repeating: "Demo Store ", count: 10)
        let header = PersonalizationHeader(text: text)
        KitTest.fit(header, width: 402)
        let frame = try XCTUnwrap(KitTest.label(text, in: header)).frame
        XCTAssertGreaterThanOrEqual(frame.minX, 60 - 0.01)
        XCTAssertLessThanOrEqual(frame.maxX, 298 + 0.01)
    }

    // MARK: - Page title

    func testThePageTitle() throws {
        let title = PersonalizationPageTitle(text: "Title", showClose: true)
        XCTAssertEqual(KitTest.fit(title, width: 402).height, 40)
        XCTAssertEqual(buttons(title).map { KitTest.frame($0, in: title) }, [
            CGRect(x: 0, y: 0, width: 40, height: 40), CGRect(x: 362, y: 0, width: 40, height: 40)
        ])
        XCTAssertEqual(buttons(title).map(\.iconStart), [PersonalizationIcons.angleLargeLeft, PersonalizationIcons.crossLarge])
        XCTAssertEqual(buttons(title).map(\.accessibilityLabel), ["Back", "Close"])
        assertColor(icon(buttons(title)[0])?.tintColor, PersonalizationColor.textPrimary, "back")
        assertColor(icon(buttons(title)[1])?.tintColor, PersonalizationColor.textHint, "the cross")
        let label = try XCTUnwrap(KitTest.label("Title", in: title))
        assertText(label, 20, 32, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(KitTest.frame(label, in: title).minX, 44)
        XCTAssertEqual(KitTest.frame(label, in: title).midY, 20, accuracy: 0.5)

        var taps: [String] = []
        title.onBack = { taps.append("back") }
        title.onClose = { taps.append("close") }
        tapAll(title)
        XCTAssertEqual(taps, ["back", "close"])
        title.showBack = false
        title.showClose = false
        XCTAssertEqual(buttons(title).count, 0)
    }

    func testThePageTitleHasASlotForActionsBeforeTheCross() throws {
        let title = PersonalizationPageTitle(text: "Title", showClose: true)
        let group = PersonalizationButtonGroup(items: [.init(icon: PersonalizationIcons.grid2x2), .init(icon: PersonalizationIcons.list)])
        title.actions = [group]
        KitTest.fit(title, width: 402)
        XCTAssertEqual(KitTest.frame(group, in: title), CGRect(x: 280, y: 0, width: 78, height: 40), "4 before the cross")
        XCTAssertEqual(title.bounds.height, 40)
        title.actions = []
        XCTAssertNil(group.superview)
    }

    func testTheDetailsOfThePageTitle() throws {
        let title = PersonalizationPageTitle(text: "Title", details: "Description")
        let avatar = PersonalizationAvatar(initials: "AV", size: .lg)
        title.avatar = avatar
        XCTAssertEqual(KitTest.fit(title, width: 402).height, 40)
        XCTAssertEqual(avatar.size, .sm)
        XCTAssertEqual(KitTest.frame(avatar, in: title), CGRect(x: 44, y: 0, width: 40, height: 40))
        let name = try XCTUnwrap(KitTest.label("Title", in: title))
        let details = try XCTUnwrap(KitTest.label("Description", in: title))
        assertText(name, 20, 20, .semibold, PersonalizationColor.textPrimary)
        assertText(details, 14, 16, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(KitTest.frame(name, in: title).origin, CGPoint(x: 92, y: 0))
        XCTAssertEqual(KitTest.frame(details, in: title).origin, CGPoint(x: 92, y: 24))

        title.details = nil
        title.avatar = nil
        XCTAssertNil(avatar.superview)
        assertText(KitTest.label("Title", in: title), 20, 32, .semibold, PersonalizationColor.textPrimary)
    }

    func testTheIconColourOfAButtonGivesWayToTheDisabledOne() {
        let button = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.crossLarge)
        assertColor(icon(button)?.tintColor, PersonalizationColor.textPrimary)
        button.iconColor = PersonalizationColor.textSecondary
        assertColor(icon(button)?.tintColor, PersonalizationColor.textSecondary)
        button.isEnabled = false
        assertColor(icon(button)?.tintColor, PersonalizationColor.textHint)
        button.isEnabled = true
        button.iconColor = nil
        assertColor(icon(button)?.tintColor, PersonalizationColor.textPrimary)
    }

    // MARK: - Section title, message date

    func testTheSectionTitleWithAndWithoutShowAll() throws {
        let title = PersonalizationSectionTitle(text: "Title")
        XCTAssertEqual(KitTest.fit(title, width: 402).height, 32)
        assertText(KitTest.label("Title", in: title), 20, 32, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(buttons(title).count, 0)

        let full = PersonalizationSectionTitle(text: "Title", showAllText: "Show all")
        var taps = 0
        full.onShowAll = { taps += 1 }
        XCTAssertEqual(KitTest.fit(full, width: 402).height, 32)
        let button = try XCTUnwrap(buttons(full).first)
        XCTAssertEqual(button.size, .sm)
        XCTAssertEqual(button.view, .ghost)
        XCTAssertEqual(button.iconEnd, PersonalizationIcons.angleLargeRight)
        XCTAssertEqual(button.accessibilityLabel, "Show all")
        XCTAssertEqual(KitTest.frame(button, in: full).maxX, 402)
        tapAll(full)
        XCTAssertEqual(taps, 1)
    }

    func testTheMessageDateIsCentred() {
        let date = PersonalizationMessageDate(text: "20 December 2026")
        XCTAssertEqual(KitTest.fit(date, width: 360).height, 20)
        let label = KitTest.label("20 December 2026", in: date)
        assertText(label, 14, 20, .regular, PersonalizationColor.textHint)
        let paragraph = label?.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        XCTAssertEqual(paragraph?.alignment, .center)
    }

    // MARK: - Category title

    func testTheArrowOfSubcategoriesIsThereOnlyWithACallback() throws {
        let title = PersonalizationSearchResultsTitle()
        title.text = "Subcategory"
        let plain = KitTest.fit(title, width: 370)
        XCTAssertEqual(buttons(title).map(\.iconStart), [PersonalizationIcons.angleLargeLeft])

        let arrowed = PersonalizationSearchResultsTitle()
        arrowed.text = "Subcategory"
        var taps = 0
        arrowed.onSubcategories = { taps += 1 }
        XCTAssertEqual(KitTest.fit(arrowed, width: 370), plain, "the arrow does not change the row")
        let arrow = try XCTUnwrap(buttons(arrowed).first { $0.iconStart == PersonalizationIcons.angleLargeDown })
        XCTAssertEqual(arrow.bounds.size, CGSize(width: 40, height: 40))
        assertColor(icon(arrow)?.tintColor, PersonalizationColor.textHint)
        XCTAssertEqual(arrow.accessibilityLabel, "Subcategories")
        let label = try XCTUnwrap(KitTest.label("Subcategory", in: arrowed))
        XCTAssertGreaterThanOrEqual(KitTest.frame(arrow, in: arrowed).minX, KitTest.frame(label, in: arrowed).maxX)
        XCTAssertEqual(KitTest.frame(arrow, in: arrowed).maxX, 354, accuracy: 0.01, "at the end of the row, inside the padding")
        arrow.sendActions(for: .touchUpInside)
        XCTAssertEqual(taps, 1)
        arrowed.onSubcategories = nil
        XCTAssertEqual(buttons(arrowed).count, 1)
    }

    /// Title/Page/Category: paddings 16 at the sides, rows 4 apart; the title row, the results
    /// row with the view switch at its end, the tags.
    func testTheCategoryTitleHasTheRowsOfTheDesign() throws {
        let title = PersonalizationSearchResultsTitle()
        title.text = "Subcategory"
        title.onSubcategories = {}
        title.bottomInset = 0
        title.setResults(prefix: "showed", count: 0, suffix: "products")
        title.setFilters(["42-43", "Black", "50-500 USD"].map { .init(label: $0, onRemove: {}) })
        XCTAssertEqual(KitTest.fit(title, width: 402).height, 112, "40 + 4 + 40 + 4 + 24, nothing above and below")

        let back = try XCTUnwrap(buttons(title).first { $0.iconStart == PersonalizationIcons.angleLargeLeft })
        XCTAssertEqual(KitTest.frame(back, in: title), CGRect(x: 16, y: 0, width: 40, height: 40))
        XCTAssertEqual(back.view, .ghost)
        assertColor(icon(back)?.tintColor, PersonalizationColor.textPrimary)
        let label = try XCTUnwrap(KitTest.label("Subcategory", in: title))
        assertText(label, 20, 32, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(KitTest.frame(label, in: title).minX, 60, accuracy: 0.5)
        let arrow = try XCTUnwrap(buttons(title).first { $0.iconStart == PersonalizationIcons.angleLargeDown })
        XCTAssertEqual(KitTest.frame(arrow, in: title), CGRect(x: 346, y: 0, width: 40, height: 40))

        let filters = try XCTUnwrap(buttons(title).first { $0.iconStart == PersonalizationIcons.equalizerHorizontal })
        let sort = try XCTUnwrap(buttons(title).first { $0.iconStart == PersonalizationIcons.arrowsUpDown })
        XCTAssertEqual(KitTest.frame(filters, in: title), CGRect(x: 16, y: 44, width: 40, height: 40))
        XCTAssertEqual(KitTest.frame(sort, in: title), CGRect(x: 60, y: 44, width: 40, height: 40))
        for button in [filters, sort] {
            XCTAssertEqual(button.view, .ghost)
            assertColor(icon(button)?.tintColor, PersonalizationColor.textPrimary)
        }
        let showed = try XCTUnwrap(KitTest.label("showed", in: title))
        assertText(showed, 14, 20, .regular, PersonalizationColor.textSecondary)
        assertText(KitTest.label("0", in: title), 14, 20, .semibold, PersonalizationColor.textSecondary)
        assertText(KitTest.label("products", in: title), 14, 20, .semibold, PersonalizationColor.textSecondary)
        XCTAssertEqual(KitTest.frame(showed, in: title).minX, 112, accuracy: 0.5, "12 after the buttons")
        XCTAssertEqual(KitTest.frame(showed, in: title).midY, 64, accuracy: 0.5)
        let group = try XCTUnwrap(KitTest.visible(PersonalizationButtonGroup.self, in: title).first)
        XCTAssertEqual(KitTest.frame(group, in: title), CGRect(x: 308, y: 44, width: 78, height: 40), "the switch ends the results row")
        XCTAssertEqual(group.items.map(\.icon), [PersonalizationIcons.grid2x2, PersonalizationIcons.list])
        XCTAssertEqual(group.items.map(\.activeIcon), [PersonalizationIcons.grid2x2, PersonalizationIcons.list], "no filled variant")

        let tags = KitTest.visible(PersonalizationTag.self, in: title)
        XCTAssertEqual(tags.count, 3)
        XCTAssertEqual(KitTest.frame(tags[0], in: title).origin, CGPoint(x: 16, y: 88))
        XCTAssertEqual(KitTest.frame(tags[1], in: title).minX - KitTest.frame(tags[0], in: title).maxX, 4, accuracy: 0.5)
        XCTAssertTrue(tags.allSatisfy { $0.view == .secondary })
        let cross = try XCTUnwrap(KitTest.visible(UIButton.self, in: tags[0]).first)
        assertColor(cross.tintColor, PersonalizationColor.textHint)
    }

    /// Title/Page/Search results: the rows of the category title and 8 below them.
    func testTheSearchResultsTitleHasThePaddingsOfTheDesign() throws {
        let title = PersonalizationSearchResultsTitle()
        title.text = "Search results"
        title.setResults(prefix: "found", count: 0, suffix: "products")
        title.setFilters(["42-43", "Black"].map { .init(label: $0, onRemove: {}) })
        XCTAssertEqual(KitTest.fit(title, width: 402).height, 120, "40 + 4 + 40 + 4 + 24 + 8")
        let label = try XCTUnwrap(KitTest.label("Search results", in: title))
        assertText(label, 20, 32, .semibold, PersonalizationColor.textPrimary)
        let back = try XCTUnwrap(buttons(title).first)
        XCTAssertEqual(back.iconStart, PersonalizationIcons.angleLargeLeft)
        XCTAssertEqual(KitTest.frame(back, in: title).origin, CGPoint(x: 16, y: 0))
        assertText(KitTest.label("found", in: title), 14, 20, .regular, PersonalizationColor.textSecondary)
        XCTAssertEqual(KitTest.frame(try XCTUnwrap(KitTest.visible(PersonalizationButtonGroup.self, in: title).first), in: title).maxX, 386, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(KitTest.visible(PersonalizationTag.self, in: title)[0], in: title).maxY, 112, accuracy: 0.5)
    }

    func testTheCategoryScreenTitleHasNoPaddingBelow() {
        let screen = PersonalizationCategoryScreen(categoryId: "1")
        XCTAssertEqual(screen.title.bottomInset, 0)
        XCTAssertEqual(PersonalizationSearchResultsScreen().title.bottomInset, 8)
    }

    func testTheBackButtonOfTheTitleIsReadAsBack() throws {
        let title = PersonalizationSearchResultsTitle()
        title.text = "Sneakers"
        KitTest.fit(title, width: 402)
        let back = try XCTUnwrap(buttons(title).first { $0.iconStart == PersonalizationIcons.angleLargeLeft })
        XCTAssertEqual(back.accessibilityLabel, "Back")
        title.backLabel = "Назад"
        XCTAssertEqual(back.accessibilityLabel, "Назад")
    }

    func testTheViewSwitchWorksInTheResultsRowEvenWithoutAResultsCount() throws {
        let title = PersonalizationSearchResultsTitle()
        title.text = "Sneakers"
        title.bottomInset = 0
        XCTAssertEqual(KitTest.fit(title, width: 402).height, 40, "nothing to show below the title")
        XCTAssertEqual(KitTest.visible(PersonalizationButtonGroup.self, in: title).count, 0)

        var views: [Int] = []
        title.onViewChanged = { views.append($0) }
        title.selectedViewIndex = 1
        XCTAssertEqual(KitTest.fit(title, width: 402).height, 84)
        let group = try XCTUnwrap(KitTest.visible(PersonalizationButtonGroup.self, in: title).first)
        XCTAssertEqual(group.selectedIndex, 1)
        XCTAssertEqual(KitTest.frame(group, in: title).maxX, 386, accuracy: 0.5)
        group.onSelected?(0)
        XCTAssertEqual(views, [0])
        XCTAssertNil(KitTest.label("Found", in: title), "no count")

        title.setResults(prefix: nil, count: nil, suffix: nil)
        XCTAssertEqual(KitTest.visible(PersonalizationButtonGroup.self, in: title).count, 1, "the switch stays")
    }

    /// Tag (243:10993): the cross is paler than the text, Text/Hint on grey and Text/Light Hint on blue.
    func testTheCrossOfATagIsAHint() throws {
        let secondary = PersonalizationTag(text: "Black", view: .secondary, onRemove: {})
        let primary = PersonalizationTag(text: "Nike", view: .primary, onRemove: {})
        for tag in [secondary, primary] { KitTest.fit(tag) }
        assertColor(try XCTUnwrap(KitTest.visible(UIButton.self, in: secondary).first).tintColor, PersonalizationColor.textHint)
        assertColor(try XCTUnwrap(KitTest.visible(UIButton.self, in: primary).first).tintColor, PersonalizationColor.textLightHint)
        assertText(KitTest.label("Black", in: secondary), 12, 16, .regular, PersonalizationColor.textPrimary)
        assertText(KitTest.label("Nike", in: primary), 12, 16, .regular, PersonalizationColor.textLightPrimary)
        XCTAssertEqual(KitTest.fit(primary).height, 24)
    }

    /// Empty state (319:7736): the text 18/28 Text/Secondary, in the middle, 92 above and below.
    func testTheEmptyStateHasTheTextOfTheDesign() throws {
        let state = PersonalizationEmptyState(message: "No results for your request.")
        XCTAssertEqual(KitTest.fit(state, width: 402).height, 92 + 28 + 92)
        let label = try XCTUnwrap(KitTest.label("No results for your request.", in: state))
        assertText(label, 18, 28, .regular, PersonalizationColor.textSecondary)
    }

    /// Accordion (241:10575): the chevron is Text/Hint, the label Text/Primary, the count Text/Secondary.
    func testTheChevronOfTheAccordionIsAHint() throws {
        let accordion = PersonalizationAccordion(text: "Brand", count: 12)
        KitTest.fit(accordion)
        let chevron = try XCTUnwrap(KitTest.visible(UIImageView.self, in: accordion).first)
        assertColor(chevron.tintColor, PersonalizationColor.textHint)
        XCTAssertEqual(chevron.image, PersonalizationIcons.angleDown)
        assertText(KitTest.label("Brand", in: accordion), 16, 24, .regular, PersonalizationColor.textPrimary)
    }

    /// Menuitem/Search/Product and Category, view Image: the photo of 40 with the radius of Button LG.
    func testThePictureOfASuggestionRowIsRounded() {
        for kind in [PersonalizationSuggestionRow.Kind.product, .category] {
            let row = PersonalizationSuggestionRow(kind: kind)
            row.title = "Product"
            row.subtitle = "$875"
            row.showImage = true
            KitTest.fit(row, width: 370)
            XCTAssertEqual(row.imageView.bounds.size, CGSize(width: 40, height: 40))
            XCTAssertEqual(row.imageView.layer.cornerRadius, 12, "\(kind)")
            XCTAssertTrue(row.imageView.clipsToBounds)
        }
    }

    /// Title/Page/Filters (204:8340): the title 20/32 and the cross-large in Text/Hint.
    func testTheTitleOfTheFiltersHasAPaleCross() throws {
        let filters = PersonalizationFilters()
        filters.text = "Filters"
        KitTest.fit(filters, width: 402, height: 600)
        let cross = try XCTUnwrap(buttons(filters).first { $0.iconStart == PersonalizationIcons.crossLarge })
        assertColor(icon(cross)?.tintColor, PersonalizationColor.textHint)
        assertText(KitTest.label("Filters", in: filters), 20, 32, .semibold, PersonalizationColor.textPrimary)
    }

    /// Image/Product photo on its own: the radius of Button LG in every aspect; the cards set their own.
    func testAProductImageOnItsOwnIsRoundedBy12() {
        for aspect in [PersonalizationProductImage.Aspect.square, .landscape, .portrait] {
            let image = PersonalizationProductImage(aspect: aspect)
            XCTAssertEqual(image.layer.cornerRadius, 12)
            XCTAssertTrue(image.clipsToBounds)
        }
        XCTAssertEqual(PersonalizationProductCard(type: .grid).image.layer.cornerRadius, 10)
        XCTAssertEqual(PersonalizationProductCard(type: .list).image.layer.cornerRadius, 8)
        XCTAssertEqual(PersonalizationCartItem().image.layer.cornerRadius, 8)
    }

    // MARK: - Menu item

    func testTheMenuItem() throws {
        let item = PersonalizationMenuItem(text: "Label", icon: PersonalizationIcons.bags, badge: "3")
        XCTAssertEqual(KitTest.fit(item, width: 402).height, 32)
        let icons = KitTest.visible(UIImageView.self, in: item)
        XCTAssertEqual(icons.map { KitTest.frame($0, in: item) }, [CGRect(x: 0, y: 0, width: 32, height: 32), CGRect(x: 370, y: 0, width: 32, height: 32)])
        icons.forEach { assertColor($0.tintColor, PersonalizationColor.textHint) }
        let label = try XCTUnwrap(KitTest.label("Label", in: item))
        assertText(label, 18, 28, .regular, PersonalizationColor.textPrimary)
        XCTAssertEqual(KitTest.frame(label, in: item).minX, 48)
        let badge = try XCTUnwrap(KitTest.visible(PersonalizationBadge.self, in: item).first)
        XCTAssertEqual(badge.size, .md)
        XCTAssertEqual(badge.view, .primary)
        XCTAssertEqual(KitTest.frame(badge, in: item).maxX, 354, accuracy: 0.5)

        XCTAssertEqual(item.accessibilityLabel, "Label")
        XCTAssertEqual(item.accessibilityValue, "3")
        XCTAssertEqual(item.accessibilityTraits, .button)
        var presses = 0
        item.onPress = { presses += 1 }
        item.sendActions(for: .touchUpInside)
        XCTAssertEqual(presses, 1)
    }

    func testTheMenuItemWithoutItsOptionalParts() throws {
        let item = PersonalizationMenuItem(text: "Label", showArrow: false)
        XCTAssertEqual(KitTest.fit(item, width: 402).height, 32)
        XCTAssertEqual(KitTest.visible(UIImageView.self, in: item).count, 0)
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: item).count, 0)
        XCTAssertEqual(KitTest.frame(try XCTUnwrap(KitTest.label("Label", in: item)), in: item), CGRect(x: 0, y: 2, width: 402, height: 28))
    }

    // MARK: - State

    func testTheStateStandsInTheMiddleOfItsPaddings() throws {
        let state = PersonalizationState(icon: PersonalizationIcons.checkCircle, title: "Title", message: "Message", actionText: "Action", theme: .success)
        XCTAssertEqual(KitTest.fit(state, width: 402).height, 304, "224 of the content and the paddings of 16 and 64")
        let icon = try XCTUnwrap(KitTest.visible(UIImageView.self, in: state).first)
        XCTAssertEqual(KitTest.frame(icon, in: state), CGRect(x: 161, y: 16, width: 80, height: 80))
        assertColor(icon.tintColor, PersonalizationColor.semanticSuccess)
        assertText(KitTest.label("Title", in: state), 24, 36, .semibold, PersonalizationColor.textPrimary)
        assertText(KitTest.label("Message", in: state), 18, 28, .regular, PersonalizationColor.textSecondary)
        let button = try XCTUnwrap(buttons(state).first)
        XCTAssertEqual(button.size, .md)
        XCTAssertEqual(button.view, .primary)
        XCTAssertEqual(KitTest.frame(button, in: state).midX, 201, accuracy: 0.5)
        var taps = 0
        state.onAction = { taps += 1 }
        tapAll(state)
        XCTAssertEqual(taps, 1)

        state.theme = .neutral
        assertColor(icon.tintColor, PersonalizationColor.neutralSubtle)
    }

    func testAStretchedStateCentresItsContentBetweenThePaddings() throws {
        let state = PersonalizationState(icon: PersonalizationIcons.checkCircle, title: "Title", message: "Message", actionText: "Action")
        KitTest.fit(state, width: 402, height: 402)
        let icon = try XCTUnwrap(KitTest.visible(UIImageView.self, in: state).first)
        // The content of 224 in the 322 between the paddings of 16 and 64.
        XCTAssertEqual(KitTest.frame(icon, in: state).minY, 65, accuracy: 0.5)
    }

    func testEveryPartOfTheStateIsOptional() {
        XCTAssertEqual(KitTest.fit(PersonalizationState(title: "Title"), width: 402).height, 116)
        XCTAssertEqual(KitTest.fit(PersonalizationState(message: "Message"), width: 402).height, 108)
        XCTAssertEqual(KitTest.fit(PersonalizationState(actionText: "Action"), width: 402).height, 120)
        XCTAssertEqual(KitTest.fit(PersonalizationState(icon: PersonalizationIcons.bags), width: 402).height, 160)
    }

    // MARK: - Bars

    func testTheModalBarIsASlotWithPaddings() {
        let left = UIView()
        let right = PersonalizationButton(text: "Checkout", size: .md)
        left.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        left.heightAnchor.constraint(equalToConstant: 56).isActive = true
        let bar = PersonalizationModalBar(content: [left, right])
        XCTAssertEqual(KitTest.fit(bar, width: 381).height, 88)
        XCTAssertEqual(bar.overrideUserInterfaceStyle, .dark, "dark in both themes")
        assertColor(bar.backgroundColor, PersonalizationColor.backgroundModal)
        XCTAssertEqual(bar.layer.cornerRadius, 24)
        XCTAssertEqual(bar.layer.maskedCorners, [.layerMinXMinYCorner, .layerMaxXMinYCorner])
        XCTAssertTrue(bar.clipsToBounds)
        XCTAssertEqual(KitTest.frame(left, in: bar).origin, CGPoint(x: 20, y: 16))
        XCTAssertEqual(KitTest.frame(right, in: bar).maxX, 361, accuracy: 0.01)
        XCTAssertEqual(KitTest.frame(right, in: bar).minX - KitTest.frame(left, in: bar).maxX, 20, accuracy: 0.01)
        bar.content = [right]
        XCTAssertNil(left.superview)
    }

    func testTheAlertBarIsDarkInBothThemes() throws {
        let text = "Keep at least one channel, or we will not be able to tell you about the delivery"
        let alert = PersonalizationAlertBar(text: text)
        XCTAssertEqual(KitTest.fit(alert, width: 381).height, 104, "three lines of 24 and the paddings")
        XCTAssertEqual(alert.overrideUserInterfaceStyle, .dark)

        let icon = try XCTUnwrap(KitTest.visible(UIImageView.self, in: alert).first)
        XCTAssertEqual(KitTest.frame(icon, in: alert), CGRect(x: 20, y: 16, width: 48, height: 48))
        assertColor(icon.tintColor, PersonalizationColor.semanticWarningHeavy)
        let label = try XCTUnwrap(KitTest.label(text, in: alert))
        assertText(label, 16, 24, .regular, PersonalizationColor.textSecondary)
        XCTAssertEqual(KitTest.frame(label, in: alert), CGRect(x: 76, y: 16, width: 245, height: 72))
        let cross = try XCTUnwrap(KitTest.visible(PersonalizationIconControl.self, in: alert).first)
        XCTAssertEqual(KitTest.frame(cross, in: alert), CGRect(x: 329, y: 16, width: 32, height: 32))
        XCTAssertEqual(cross.accessibilityLabel, "Close")
        assertColor(cross.tintColor, PersonalizationColor.textSecondary)
        XCTAssertEqual(icon.alpha, 0.65, accuracy: 0.001)
        XCTAssertEqual(cross.alpha, 0.65, accuracy: 0.001)
        XCTAssertEqual(label.alpha, 1, "the text is not faded")
        var closed = 0
        alert.onClose = { closed += 1 }
        cross.sendActions(for: .touchUpInside)
        XCTAssertEqual(closed, 1)
    }
}
