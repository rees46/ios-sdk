import UIKit
import REES46

/// The controls of the kit on the "Components" page: the fields, the choices and what shows a value.
enum KitControlExhibits {

    static func fields() -> [ShowcaseViewController.Exhibit] {
        [
            ("Input Field — search, input, select, number, password; LG / MD / SM", {
                Exhibits.column([PersonalizationInputField.Size.lg, .md, .sm].flatMap { size in
                    [
                        PersonalizationInputField(size: size, type: .search, placeholder: "Search"),
                        field(size: size, type: .input, text: "Running shoes"),
                        field(size: size, type: .select, text: "Size 42"),
                        numberField(size: size),
                        field(size: size, type: .password, text: "secret")
                    ]
                })
            }),
            ("Input Field — label and message: default, danger, disabled", {
                let disabled = PersonalizationInputField(size: .md, type: .input, placeholder: "Not available", label: "Promo code", message: "Codes are off today")
                disabled.isEnabled = false
                return Exhibits.column([
                    PersonalizationInputField(size: .lg, type: .input, placeholder: "Name", label: "Name", message: "As in the passport"),
                    PersonalizationInputField(size: .md, type: .input, placeholder: "Email", label: "Email", message: "Wrong address", danger: true),
                    PersonalizationInputField(size: .sm, type: .select, placeholder: "City", label: "City"),
                    disabled
                ])
            }),
            ("Input Field — danger and disabled of every type", {
                let types: [PersonalizationInputField.FieldType] = [.search, .input, .select, .number, .password]
                let danger = types.map { type -> UIView in
                    let field = field(size: .md, type: type, text: "1")
                    field.danger = true
                    return field
                }
                let disabled = types.map { type -> UIView in
                    let field = field(size: .md, type: type, text: "1")
                    field.isEnabled = false
                    return field
                }
                return Exhibits.column(danger + disabled)
            }),
            ("Code Field — 6 digits in two groups of 3, 4 typed", {
                let field = PersonalizationCodeField()
                field.code = "1234"
                field.onComplete = { code in PersonalizationToast.show("Code \(code)") }
                return field
            }),
            ("Code Field — error: Wrong code; 4 digits in one group; disabled", {
                let wrong = PersonalizationCodeField()
                wrong.code = "123455"
                wrong.danger = true
                let short = PersonalizationCodeField(length: 4)
                short.code = "12"
                let disabled = PersonalizationCodeField()
                disabled.code = "123"
                disabled.isEnabled = false
                return Exhibits.column([wrong, short, disabled])
            }),
            ("Field Label, Field Message — LG / MD / SM, default · danger · disabled", {
                let states: [PersonalizationFieldState] = [.normal, .danger, .disabled]
                return Exhibits.column([PersonalizationFieldLabel.Size.lg, .md, .sm].flatMap { size in
                    [
                        Exhibits.row(states.map { PersonalizationFieldLabel(text: "Label", size: size, state: $0) }),
                        Exhibits.row(states.map { PersonalizationFieldMessage(text: "Message", size: size, state: $0) })
                    ]
                })
            })
        ]
    }

    static func choices() -> [ShowcaseViewController.Exhibit] {
        [
            ("Checkbox — unchecked, checked, indeterminate, disabled", {
                let states: [PersonalizationCheckbox.State] = [.unchecked, .checked, .indeterminate]
                let disabled = states.map { state -> UIView in
                    let checkbox = PersonalizationCheckbox(state: state)
                    checkbox.isEnabled = false
                    return checkbox
                }
                return Exhibits.row(states.map { PersonalizationCheckbox(state: $0) } + disabled)
            }),
            ("Checkbox with Label — MD / SM, disabled", {
                Exhibits.column([PersonalizationCheckboxWithLabel.Size.md, .sm].flatMap { size -> [UIView] in
                    let disabled = PersonalizationCheckboxWithLabel(text: "Sold out", state: .checked, size: size)
                    disabled.isEnabled = false
                    return [
                        PersonalizationCheckboxWithLabel(text: "In stock only", state: .checked, size: size),
                        PersonalizationCheckboxWithLabel(text: "With discount", size: size),
                        disabled
                    ]
                })
            }),
            ("Radio — off, on, disabled", {
                let disabled = [false, true].map { checked -> UIView in
                    let radio = PersonalizationRadio(checked: checked)
                    radio.isEnabled = false
                    return radio
                }
                return Exhibits.row([PersonalizationRadio(), PersonalizationRadio(checked: true)] + disabled)
            }),
            ("Radio with Label — MD / SM group with one choice", {
                Exhibits.column([PersonalizationRadioWithLabel.Size.md, .sm].map { size in
                    PersonalizationRadioGroup(
                        items: [
                            .init(id: "courier", text: "Courier"),
                            .init(id: "pickup", text: "Pickup"),
                            .init(id: "post", text: "Post, not available", isEnabled: false)
                        ],
                        selectedId: "courier",
                        size: size
                    )
                })
            }),
            ("Toggle — MD / SM, on · off · disabled", {
                Exhibits.column([PersonalizationToggle.Size.md, .sm].map { size in
                    let disabled = [true, false].map { checked -> UIView in
                        let toggle = PersonalizationToggle(checked: checked, size: size)
                        toggle.isEnabled = false
                        return toggle
                    }
                    return Exhibits.row([PersonalizationToggle(checked: true, size: size), PersonalizationToggle(size: size)] + disabled)
                })
            }),
            ("Dropdown — the menu, and one under its button", { DropdownExhibit() })
        ]
    }

    static func indicators() -> [ShowcaseViewController.Exhibit] {
        [
            ("Rating — short and full, with and without reviews", {
                let short = [("4.7", 257), ("0", 0)].map { value, reviews -> UIView in
                    let rating = PersonalizationRating()
                    rating.set(value: value, reviews: reviews)
                    return rating
                }
                let full = [("4.7", 4.7, 257), ("0", 0, 0)].map { value, stars, reviews -> UIView in
                    let rating = PersonalizationRatingFull()
                    rating.set(value: value, rating: stars, reviews: reviews)
                    return rating
                }
                return Exhibits.column(short + full, alignment: .leading)
            }),
            ("Review Stars — LG / MD / SM; tap or drag the last ones", {
                let sizes: [PersonalizationReviewStars.Size] = [.lg, .md, .sm]
                let shown: [UIView] = sizes.map { PersonalizationReviewStars(rating: 3, size: $0) }
                return Exhibits.column(shown + [PersonalizationReviewStars(rating: 0, size: .lg, onChange: { _ in })], alignment: .leading)
            }),
            ("Heart Badge — MD and LG: default, checked, tappable", {
                Exhibits.column([PersonalizationHeartBadge.Size.md, .lg].map { size in
                    Exhibits.row([
                        PersonalizationHeartBadge(size: size),
                        PersonalizationHeartBadge(checked: true, size: size),
                        PersonalizationHeartBadge(size: size, onChange: { _ in })
                    ])
                })
            }),
            ("Status — five colours, LG / MD / SM, without a label", {
                let statuses: [(PersonalizationStatus.Status, String)] = [
                    (.success, "Success"), (.danger, "Danger"), (.warning, "Warning"), (.info, "Info"), (.disabled, "Disabled")
                ]
                let rows = [PersonalizationStatus.Size.lg, .md, .sm].map { size in
                    Exhibits.scrollableRow(statuses.map { PersonalizationStatus(text: $0.1, status: $0.0, size: size) })
                }
                let dots = Exhibits.row(statuses.map { PersonalizationStatus(text: $0.1, status: $0.0, size: .lg, showLabel: false) })
                return Exhibits.column(rows + [dots])
            }),
            ("Avatar — LG / MD / SM, initials and image, five backgrounds", {
                let image = UIImage(named: "uikit-jacket")
                return Exhibits.column([
                    Exhibits.row([PersonalizationAvatar.Size.lg, .md, .sm].map { PersonalizationAvatar(initials: "AV", size: $0) }),
                    Exhibits.row([PersonalizationAvatar.Size.lg, .md, .sm].map { PersonalizationAvatar(initials: "AV", size: $0, image: image) }),
                    Exhibits.row([PersonalizationAvatar.View.neutral, .info, .success, .warning, .danger].map { PersonalizationAvatar(initials: "AV", size: .sm, view: $0) })
                ])
            }),
            ("Progress Bar — 0, 50, 100 %", {
                Exhibits.column([0, 0.5, 1].map { PersonalizationProgressBar(value: $0) })
            })
        ]
    }

    private static func field(size: PersonalizationInputField.Size, type: PersonalizationInputField.FieldType, text: String) -> PersonalizationInputField {
        let field = PersonalizationInputField(size: size, type: type, placeholder: "Value")
        field.text = text
        return field
    }

    private static func numberField(size: PersonalizationInputField.Size) -> PersonalizationInputField {
        let field = PersonalizationInputField(size: size, type: .number)
        field.minimum = 1
        field.maximum = 10
        field.number = 1
        return field
    }
}

/// The parts of a screen on the "Components" page.
enum KitScreenExhibits {

    static func all() -> [ShowcaseViewController.Exhibit] {
        [
            ("Header — cart badge, without the badge and the account", {
                let bare = PersonalizationHeader(text: "Demo Store", showAccount: false)
                return Exhibits.column([PersonalizationHeader(text: "Demo Store", cartCount: 5), bare])
            }),
            ("Page Title — back and close, with actions, details", {
                let actions = PersonalizationPageTitle(text: "Subcategory")
                actions.actions = [Exhibits.buttonGroup(size: .md)]
                let details = PersonalizationPageTitle(text: "Anna Volkova", details: "Online", showClose: true)
                details.avatar = PersonalizationAvatar(initials: "AV")
                return Exhibits.column([PersonalizationPageTitle(text: "Title", showClose: true), actions, details])
            }),
            ("Section Title — plain and with Show all", {
                Exhibits.column([
                    PersonalizationSectionTitle(text: "Recently viewed"),
                    PersonalizationSectionTitle(text: "Recommended for you", showAllText: "Show all")
                ])
            }),
            ("Menu Item — icon, badge, arrow", {
                Exhibits.column([
                    PersonalizationMenuItem(text: "Orders", icon: PersonalizationIcons.bags, badge: "3"),
                    PersonalizationMenuItem(text: "Messages", icon: PersonalizationIcons.envelope),
                    PersonalizationMenuItem(text: "Log out", icon: PersonalizationIcons.logOut, showArrow: false),
                    PersonalizationMenuItem(text: "About the store")
                ])
            }),
            ("Message Date", { PersonalizationMessageDate(text: "20 December 2026") }),
            ("State — success with an action, empty", {
                Exhibits.column([
                    PersonalizationState(
                        icon: PersonalizationIcons.checkCircle, title: "Order placed", message: "We will send the details to your email",
                        actionText: "To the store", theme: .success
                    ),
                    PersonalizationState(icon: PersonalizationIcons.shoppingCart, title: "The cart is empty")
                ])
            }),
            ("Modal Bar — a slot at the bottom of a screen, dark in both themes", {
                let total = UILabel()
                total.attributedText = NSAttributedString(string: "$ 8 450", attributes: PersonalizationTypography.xlEmphasized.attributes.merging([.foregroundColor: PersonalizationColor.textPrimary]) { $1 })
                total.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
                return PersonalizationModalBar(content: [total, PersonalizationButton(text: "Checkout", size: .md)])
            }),
            ("Alert Bar — dark in both themes", {
                PersonalizationAlertBar(text: "Keep at least one channel, or we will not be able to tell you about the delivery")
            }),
            ("Drawer — levels, the active category, the scrollbar", {
                let drawer = PersonalizationDrawer(title: "Catalog", items: DemoCategories.tree, activeId: "ps4")
                drawer.heightAnchor.constraint(equalToConstant: 420).isActive = true
                return drawer
            })
        ]
    }
}

/// The dropdown as the design file draws it, and the same menu opened under a button.
private final class DropdownExhibit: UIStackView {

    private let button = PersonalizationButton(text: "Sort: popular", size: .md, view: .secondary, iconEnd: PersonalizationIcons.angleDown)
    private let menu = PersonalizationDropdown(
        items: [
            .init(id: "popular", text: "Popular"), .init(id: "cheap", text: "Cheap first"),
            .init(id: "new", text: "New"), .init(id: "rating", text: "By rating", isEnabled: false)
        ],
        selectedId: "popular"
    )

    init() {
        super.init(frame: .zero)
        axis = .vertical
        alignment = .leading
        spacing = 12
        let drawn = PersonalizationDropdown(
            items: [.init(id: "1", text: "Menuitem"), .init(id: "2", text: "Menuitem"), .init(id: "3", text: "Disabled", isEnabled: false)],
            selectedId: "1"
        )
        drawn.widthAnchor.constraint(equalToConstant: 173).isActive = true
        addArrangedSubview(drawn)
        addArrangedSubview(button)
        button.addTarget(self, action: #selector(open), for: .touchUpInside)
        menu.onSelected = { [weak self] id in
            let item = self?.menu.items.first { $0.id == id }
            self?.button.text = item.map { "Sort: \($0.text.lowercased())" }
        }
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func open() {
        menu.show(under: button)
    }
}

/// A tree of categories with enough of them for the scrollbar.
private enum DemoCategories {
    static let tree: [PersonalizationDrawer.Item] = [
        .init(id: "games", title: "Games", children: [
            .init(id: "playstation", title: "PlayStation", children: [.init(id: "ps-acc", title: "Accessories")]),
            .init(id: "console", title: "Games for consoles", children: [
                .init(id: "ps4", title: "PlayStation 4"), .init(id: "nintendo", title: "Nintendo"),
                .init(id: "ps5", title: "PlayStation 5"), .init(id: "cards", title: "Gift cards"), .init(id: "xbox-games", title: "Xbox")
            ]),
            .init(id: "xbox", title: "Xbox", children: [.init(id: "xbox-acc", title: "Accessories")]),
            .init(id: "furniture", title: "Furniture", children: [.init(id: "tables", title: "Tables"), .init(id: "chairs", title: "Chairs")])
        ]),
        .init(id: "garden", title: "Garden", children: [.init(id: "tools", title: "Tools"), .init(id: "seeds", title: "Seeds")]),
        .init(id: "tv", title: "TV, audio, video", children: [.init(id: "tvs", title: "TVs")]),
        .init(id: "sport", title: "Sport and travel", children: [.init(id: "bags", title: "Bags")]),
        .init(id: "photo", title: "Photo and drones"),
        .init(id: "cars", title: "Cars"),
        .init(id: "kids", title: "For kids"),
        .init(id: "kitchen", title: "Kitchen"),
        .init(id: "beauty", title: "Beauty and health"),
        .init(id: "home", title: "Furniture and interior"),
        .init(id: "phones", title: "Phones and gadgets")
    ]
}
