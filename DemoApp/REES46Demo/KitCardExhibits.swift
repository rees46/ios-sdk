import UIKit
import REES46

/// The cards of the kit on the "Blocks" page: the cart and the orders, the messages, the profile,
/// the product gallery and the reviews. The data is invented and fixed, pictures ship with the demo.
enum KitCardExhibits {

    static func all() -> [ShowcaseViewController.Exhibit] {
        cart() + messages() + profile() + gallery() + reviews()
    }

    // MARK: Cart and orders

    private static func cart() -> [ShowcaseViewController.Exhibit] {
        [
            ("Cart and orders — cart item: everything; sold out; without callbacks", {
                let full = cartItem("Trail running jacket", price: "$175", oldPrice: "$210", picture: "jacket")
                full.selected = true
                full.isFavorite = true
                full.maxQuantity = 10
                let soldOut = cartItem("Everyday backpack 20 L with a padded laptop sleeve and a water-resistant zip", price: "$89", picture: "backpack")
                soldOut.quantityEnabled = false
                let bare = PersonalizationCartItem()
                bare.price = "$35"
                bare.name = "Insulated bottle 750 ml"
                bare.image.imageView.image = picture("bottle")
                return Exhibits.column([full, soldOut, bare])
            }),
            ("Cart and orders — cart item on a narrow screen", {
                let item = cartItem("Trail running jacket", price: "$175", oldPrice: "$210", picture: "jacket")
                item.actionText = "Add to order"
                item.widthAnchor.constraint(equalToConstant: 260).isActive = true
                return Exhibits.column([item], alignment: .leading)
            }),
            ("Cart and orders — cart bar, dark in both themes", {
                Exhibits.column([
                    PersonalizationCartBar(caption: "5 products for:", total: "$8 450", oldTotal: "$12 450", actionText: "Checkout"),
                    narrow(PersonalizationCartBar(caption: "5 products for:", total: "$8 450 000", oldTotal: "$12 450 000", actionText: "Checkout"), width: 280)
                ])
            }),
            ("Cart and orders — order card: five states", {
                let statuses: [(PersonalizationOrderCard.Status, String, String)] = [
                    (.success, "Received on 30 September", "Courier"), (.info, "Expected on 7 October", "Pickup point"),
                    (.neutral, "Being assembled", "Courier"), (.warning, "Cancelled on 3 September", "Courier"), (.danger, "Not delivered", "Post")
                ]
                return Exhibits.column(statuses.enumerated().map { index, status in
                    let card = PersonalizationOrderCard()
                    card.status = status.0
                    card.title = status.1
                    card.delivery = status.2
                    card.products = orderProducts(index == 0 ? 5 : index)
                    if index < 2 {
                        card.actionText = index == 0 ? "Rate the products" : "Track the order"
                        card.onAction = {}
                    }
                    card.onProductTap = { _ in }
                    return card
                })
            }),
            ("Cart and orders — order product", {
                Exhibits.row([
                    orderProduct("jacket", "$175", "2 pcs"), orderProduct("bottle", "$35", nil), PersonalizationOrderProduct(price: "$ 500", quantityText: "1 pc")
                ])
            }),
            ("Cart and orders — category card", {
                let cards = [("jacket", "Clothing"), ("headphones", "Audio, video and headphones")].map { name, title -> UIView in
                    let card = PersonalizationCategoryCard(title: title, onTap: {})
                    card.image.imageView.image = picture(name)
                    return card
                }
                let row = UIStackView(arrangedSubviews: cards)
                row.distribution = .fillEqually
                row.alignment = .top
                row.spacing = 16
                return row
            })
        ]
    }

    private static func cartItem(_ name: String, price: String, oldPrice: String? = nil, picture: String) -> PersonalizationCartItem {
        let item = PersonalizationCartItem()
        item.name = name
        item.price = price
        item.oldPrice = oldPrice
        item.actionText = "Buy"
        item.image.imageView.image = Self.picture(picture)
        item.onSelectedChange = { _ in }
        item.onFavoriteChange = { _ in }
        item.onRemove = {}
        item.onQuantityChange = { _ in }
        item.onAction = {}
        item.onTap = {}
        return item
    }

    private static func orderProducts(_ count: Int) -> [PersonalizationOrderCard.Product] {
        let all = [("jacket", "$175"), ("bottle", "$35"), ("watch", "$449"), ("sneakers", "$95"), ("backpack", "$89")]
        return all.prefix(count).enumerated().map { index, item in
            .init(image: .image(picture(item.0)), quantityText: "\(index + 1) pcs", price: item.1)
        }
    }

    private static func orderProduct(_ name: String, _ price: String, _ badge: String?) -> PersonalizationOrderProduct {
        let product = PersonalizationOrderProduct(price: price, quantityText: badge)
        product.image.imageView.image = picture(name)
        return product
    }

    // MARK: Messages

    private static func messages() -> [ShowcaseViewController.Exhibit] {
        [
            ("Messages — groups with avatars, unread and read", {
                let groups: [(PersonalizationAvatar.View, String, String, Int)] = [
                    (.info, "Orders", "Changes of the states of orders and returns", 5),
                    (.danger, "Promotions and discounts", "New promotions and discounts, new arrivals and special offers", 128),
                    (.warning, "Bonuses", "Accrual and write-off of bonuses", 0)
                ]
                return Exhibits.column(groups.map { view, title, details, unread in
                    let group = PersonalizationMessageGroup(title: title, details: details, time: "Now", unreadCount: unread)
                    group.avatar.initials = String(title.prefix(1))
                    group.avatar.view = view
                    group.onTap = {}
                    return group
                })
            }),
            ("Messages — messages of a day", {
                Exhibits.column([
                    PersonalizationMessageDate(text: "20 December 2026"),
                    PersonalizationMessage(title: "Order 120 is placed", text: "We will tell you when it is handed over to the courier. You can follow it on the page of the order.", time: "9:00"),
                    PersonalizationMessage(title: "Order 120", text: "Delivered", time: "11:25"),
                    PersonalizationMessage(text: "Thank you!")
                ])
            })
        ]
    }

    // MARK: Profile

    private static func profile() -> [ShowcaseViewController.Exhibit] {
        [
            ("Profile — profile card", {
                let initials = PersonalizationProfileCard(name: "Anna Volkova", details: "+1 (123) 123-45-67")
                initials.avatar.initials = "AV"
                initials.onEdit = {}
                let picture = PersonalizationProfileCard(name: "Anna Volkova")
                picture.avatar.image = Self.picture("jacket")
                return Exhibits.column([initials, picture])
            })
        ]
    }

    // MARK: Product gallery

    private static func gallery() -> [ShowcaseViewController.Exhibit] {
        [
            ("Product gallery — pages, badge and heart", {
                let gallery = PersonalizationProductGallery(images: ["jacket", "backpack", "watch", "bottle", "sneakers"].map { .image(picture($0)) })
                gallery.badgeText = "Sale 2+1"
                gallery.onFavoriteChange = { _ in }
                return gallery
            }),
            ("Product gallery — one image; no images", {
                let one = PersonalizationProductGallery(images: [.image(picture("headphones"))])
                let none = PersonalizationProductGallery()
                none.badgeText = "New"
                none.badgeView = .success
                let row = UIStackView(arrangedSubviews: [one, none])
                row.distribution = .fillEqually
                row.alignment = .top
                row.spacing = 16
                return row
            })
        ]
    }

    // MARK: Reviews

    private static func reviews() -> [ShowcaseViewController.Exhibit] {
        [
            ("Reviews — reviewed product", { product() }),
            ("Reviews — photos: to add, uploaded, all filled, not edited", {
                let show = PersonalizationReviewPhotos(photos: photos(3))
                show.onPhotoTap = { _ in }
                return Exhibits.column([EditablePhotos(count: 0), EditablePhotos(count: 4), EditablePhotos(count: 5), show])
            }),
            ("Reviews — the photo viewer", { PhotoViewerExhibit() }),
            ("Reviews — my review", {
                let review = PersonalizationUserReview()
                review.product.brand = "Salomon"
                review.product.name = "Trail running jacket, size M, black, water-resistant"
                review.product.image.imageView.image = picture("jacket")
                review.rating = 5
                review.date = "19 September 2025"
                review.time = "10:35"
                review.recommendation = "I recommend this product"
                review.sections = [
                    .init(title: "Pros", text: "Light, does not let the wind through, the pockets are deep enough for a phone."),
                    .init(title: "Cons", text: "None")
                ]
                review.photos = photos(3)
                review.onPhotoTap = { _ in }
                review.onProductTap = {}
                return review
            }),
            ("Reviews — a review of a product", {
                let review = PersonalizationProductReview()
                review.avatar.initials = "UN"
                review.author = "Username"
                review.date = "25.09.2026 | 10:35"
                review.rating = 4
                review.recommendation = "I recommend this product"
                review.sections = [
                    .init(title: "Pros:", text: "Light and warm."),
                    .init(title: "Cons:", text: "A bit expensive"),
                    .init(title: "Comment:", text: "Bought it for the autumn and wear it every day. The sleeves are a little long.")
                ]
                return review
            }),
            ("Reviews — summary and bars of the ratings", {
                Exhibits.column([
                    PersonalizationRatingSummary(value: "4.9", rating: 4.9, countText: "12 reviews"),
                    PersonalizationRatingBars(counts: [11, 0, 1, 0, 0])
                ])
            }),
            ("Reviews — fields of a new review", {
                let filled = PersonalizationInputField(size: .md, type: .input, label: "Pros", multiline: true)
                filled.text = "A wonderful product, reliable and well made"
                let disabled = PersonalizationInputField(size: .md, type: .input, placeholder: "Not available", label: "Comment", multiline: true)
                disabled.isEnabled = false
                return Exhibits.column([
                    filled,
                    PersonalizationInputField(size: .md, type: .input, placeholder: "What did not suit you", label: "Cons", message: "Tell us more", danger: true, multiline: true),
                    disabled
                ])
            })
        ]
    }

    private static func product() -> PersonalizationReviewedProduct {
        let product = PersonalizationReviewedProduct(brand: "Salomon", name: "Trail running jacket, size M, black, water-resistant, with a hood and two deep pockets")
        product.image.imageView.image = picture("jacket")
        return product
    }

    // MARK: Samples

    static func picture(_ name: String) -> UIImage {
        UIImage(named: "uikit-\(name)") ?? UIImage()
    }

    static func photos(_ count: Int) -> [PersonalizationImageSource] {
        ["jacket", "watch", "sneakers", "backpack", "bottle"].prefix(count).map { .image(picture($0)) }
    }

    private static func narrow(_ view: UIView, width: CGFloat) -> UIView {
        view.widthAnchor.constraint(equalToConstant: width).isActive = true
        let row = UIStackView(arrangedSubviews: [view, UIView()])
        return row
    }
}

/// The tiles of a new review: a tap on the plus adds a photo, on the corner removes it.
private final class EditablePhotos: UIView {

    private let tiles: PersonalizationReviewPhotos

    init(count: Int) {
        tiles = PersonalizationReviewPhotos(photos: KitCardExhibits.photos(count))
        super.init(frame: .zero)
        tiles.onPhotoTap = { _ in }
        tiles.onRemove = { [weak self] index in self?.tiles.photos.remove(at: index) }
        tiles.onAdd = { [weak self] in self?.tiles.photos.append(.image(KitCardExhibits.picture("watch"))) }
        tiles.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tiles)
        NSLayoutConstraint.activate([
            tiles.topAnchor.constraint(equalTo: topAnchor),
            tiles.bottomAnchor.constraint(equalTo: bottomAnchor),
            tiles.leadingAnchor.constraint(equalTo: leadingAnchor),
            tiles.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// Opens the viewer of photos, which hands the deleting back.
private final class PhotoViewerExhibit: UIStackView {

    init() {
        super.init(frame: .zero)
        axis = .vertical
        alignment = .leading
        let button = PersonalizationButton(text: "Open the viewer", size: .md, view: .secondary)
        button.addTarget(self, action: #selector(open), for: .touchUpInside)
        addArrangedSubview(button)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func open() {
        let viewer = PersonalizationReviewPhotoViewer(photos: KitCardExhibits.photos(5), selectedIndex: 1)
        viewer.onRemove = { [weak viewer] index in viewer?.photos.remove(at: index) }
        var responder: UIResponder? = self
        while let current = responder, !(current is UIViewController) { responder = current.next }
        (responder as? UIViewController)?.present(viewer, animated: true)
    }
}

/// The account's orders screens with the layout's data (PersonalAccount / Orders): the list — two
/// current orders and three finished, "Rate products" on every card as in the layout — and the details
/// of a received order (Repeat and Return) and of an expected one (Repeat and Cancel), the discount and
/// the free delivery in the success tone, the bonuses in the warning one. They sit in the
/// showcase's scroll at the height of their content, report no screen to popups v3 (`screenName =
/// nil`, so they look no SDK up) and send nothing; a tap shows a toast. Pictures ship with the demo.
enum KitOrderExhibits {

    static func all() -> [ShowcaseViewController.Exhibit] {
        [
            ("Orders screen — Current and Finished, “Rate products” on every card", { Exhibits.fullWidth(ordersScreen()) }),
            ("Order details — received: Repeat and Return", { Exhibits.fullWidth(orderScreen(received, finished: true)) }),
            ("Order details — expected: Repeat and Cancel", { Exhibits.fullWidth(orderScreen(expected, finished: false)) })
        ]
    }

    private static let toast: (String) -> Void = { text in PersonalizationToast.show(text) }

    private static func item(_ picture: String, _ price: String, _ quantity: Int) -> PersonalizationOrderItem {
        PersonalizationOrderItem(id: picture, name: picture.capitalized, price: price, imageUrl: "asset://uikit-\(picture)", quantity: quantity)
    }

    private static let fourItems = [item("jacket", "500 ₽", 2), item("bottle", "1 500 ₽", 1), item("watch", "350 ₽", 5), item("sneakers", "1 500 ₽", 1)]

    /// The received order of the layout's details: 2 items, the discount, the bonuses and the courier.
    static let received = PersonalizationOrder(
        id: "345", number: "345", statusText: "Received on September 30", delivery: "Courier", status: .success, finished: true,
        items: [item("jacket", "500 ₽", 2), item("bottle", "1 500 ₽", 1)],
        totals: PersonalizationOrderTotals(
            title: "2 items",
            rows: [
                .init(label: "Subtotal", value: "2 000 ₽"),
                .init(label: "Discount", value: "−500 ₽", tone: .success),
                .init(label: "Bonuses", value: "−500", tone: .warning),
                .init(label: "Delivery", value: "250 ₽", note: "Courier:")
            ],
            total: .init(label: "Paid", value: "1 250 ₽")
        ),
        actionText: "Rate products"
    )

    /// The expected order of the layout's details: 5 items to the pickup point, to pay.
    static let expected = PersonalizationOrder(
        id: "352", number: "352", statusText: "Expected on October 5", delivery: "Pickup point", status: .info,
        items: [item("jacket", "500 ₽", 2), item("headphones", "1 500 ₽", 1), item("backpack", "23 000 ₽", 1), item("sunglasses", "1 850 ₽", 1)],
        totals: PersonalizationOrderTotals(
            title: "5 items",
            rows: [
                .init(label: "Subtotal", value: "27 350 ₽"),
                .init(label: "Discount", value: "−500 ₽", tone: .success),
                .init(label: "Bonuses", value: "−500", tone: .warning),
                .init(label: "Delivery", value: "Free", note: "Pickup point:", tone: .success)
            ],
            total: .init(label: "To pay", value: "25 000 ₽")
        )
    )

    /// The list of the layout: Current — being assembled and expected; Finished — two received and
    /// a cancelled one.
    static let orders: [PersonalizationOrder] = [
        PersonalizationOrder(
            id: "360", number: "360", statusText: "Being assembled", delivery: "Courier", status: .neutral, items: fourItems,
            actionText: "Rate products"
        ),
        PersonalizationOrder(
            id: "358", number: "358", statusText: "Expected on October 7", delivery: "Pickup point", status: .info,
            items: [item("jacket", "500 ₽", 2)], actionText: "Rate products"
        ),
        received,
        PersonalizationOrder(
            id: "331", number: "331", statusText: "Received on September 15", delivery: "Pickup point", status: .success, finished: true,
            items: fourItems, actionText: "Rate products"
        ),
        PersonalizationOrder(
            id: "327", number: "327", statusText: "Cancelled on September 3", delivery: "Courier", status: .warning, finished: true,
            items: fourItems, actionText: "Rate products"
        )
    ]

    private static func ordersScreen() -> PersonalizationOrdersScreen {
        let screen = PersonalizationOrdersScreen()
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.imageLoader = { view, url in DemoImageLoader.shared.load(url, into: view) }
        screen.onBack = { toast("Back") }
        screen.onOrderClick = { order in toast(PersonalizationOrderScreen.title(of: order)) }
        screen.onProductClick = { _, item in toast(item.name ?? item.id) }
        screen.onOrderAction = { order in toast("Rate products of \(PersonalizationOrderScreen.title(of: order))") }
        screen.onStartShopping = { toast(PersonalizationOrdersScreen.defaultStartShoppingText) }
        let orders = Self.orders
        screen.loader = { orders }
        return screen
    }

    private static func orderScreen(_ order: PersonalizationOrder, finished: Bool) -> PersonalizationOrderScreen {
        let screen = PersonalizationOrderScreen(order: order)
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.imageLoader = { view, url in DemoImageLoader.shared.load(url, into: view) }
        screen.onBack = { toast("Back") }
        screen.onProductClick = { _, item in toast(item.name ?? item.id) }
        screen.onRepeat = { _ in toast(PersonalizationOrderScreen.defaultRepeatText) }
        if finished {
            screen.onReturn = { _ in toast(PersonalizationOrderScreen.defaultReturnText) }
        } else {
            screen.onCancel = { _ in toast(PersonalizationOrderScreen.defaultCancelText) }
        }
        return screen
    }
}

/// The account's messages screens with the demo shop's stub (`ShopMessagesStub`): the groups of the layout —
/// "Mark all as read" clears the badges — and the messages of Orders, 48 of them in pages of 20, in a frame
/// of its own height: the feed opens at its end and scrolls by itself. What is read here is forgotten with the
/// page and is not the shop's. They report no screen to popups v3; a tap shows a toast.
enum KitMessageExhibits {

    /// The height of the feed: a phone's screen under the shop's header.
    private static let feedHeight: CGFloat = 600

    static func all() -> [ShowcaseViewController.Exhibit] {
        [
            ("Messages — the groups of the layout, “Mark all as read”", { Exhibits.fullWidth(messagesScreen()) }),
            ("Message group — Orders: 48 messages, older pages at the top", { Exhibits.fullWidth(groupScreen()) })
        ]
    }

    private static let toast: (String) -> Void = { text in PersonalizationToast.show(text) }

    @MainActor
    private static func inbox() -> ShopInbox {
        ShopInbox(source: ShopMessagesStub(), read: ShopReadMessages(shop: "showcase", phone: "", defaults: nil))
    }

    @MainActor
    private static func messagesScreen() -> PersonalizationMessagesScreen {
        let screen = PersonalizationMessagesScreen()
        let inbox = inbox()
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.onBack = { toast("Back") }
        screen.onGroupClick = { group in toast(group.title) }
        screen.loader = { try await inbox.groups() }
        screen.onReadAll = { inbox.markAllRead() }
        return screen
    }

    @MainActor
    private static func groupScreen() -> PersonalizationMessageGroupScreen {
        let screen = PersonalizationMessageGroupScreen(
            group: PersonalizationInboxGroup(id: "orders", title: "Orders", details: "Order and return status updates", avatarView: .info)
        )
        let inbox = inbox()
        screen.screenName = nil
        screen.onBack = { toast("Back") }
        screen.loader = { page in try await inbox.page(page, of: "orders") }
        screen.onRead = { messages in inbox.markRead(messages.map(\.id)) }
        screen.heightAnchor.constraint(equalToConstant: feedHeight).isActive = true
        return screen
    }
}

/// The account's reviews screens with the demo shop's stub (`ShopReviewsStub`): the list — twelve reviews in two
/// pages, three products wait — and the form for them, with the photos the shop's own form does not have: the
/// stub of a picker gives the bundled pictures. What is sent here is forgotten with the page. They report no
/// screen to popups v3.
enum KitReviewExhibits {

    static func all() -> [ShowcaseViewController.Exhibit] {
        [
            ("Reviews — the waiting products, twelve reviews in two pages, the statuses", { Exhibits.fullWidth(reviewsScreen()) }),
            ("New review — three products, the photos from a stub of a picker", { Exhibits.fullWidth(newReviewScreen()) })
        ]
    }

    private static let toast: (String) -> Void = { text in PersonalizationToast.show(text) }

    @MainActor
    private static func reviews() -> ShopReviews {
        ShopReviews(source: ShopReviewsStub(kept: ShopKeptReviews(owner: "showcase", defaults: nil)), owner: "showcase", memory: ShopReviewsMemory())
    }

    @MainActor
    private static func reviewsScreen() -> PersonalizationReviewsScreen {
        let screen = PersonalizationReviewsScreen()
        let reviews = reviews()
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.imageLoader = { view, url in DemoImageLoader.shared.load(url, into: view) }
        screen.onBack = { toast("Back") }
        screen.onWaitingClick = { toast(PersonalizationReviewsScreen.defaultWaitingText) }
        screen.onProductClick = { review in toast(review.name) }
        screen.loader = { page in try await reviews.page(page) }
        return screen
    }

    @MainActor
    private static func newReviewScreen() -> PersonalizationNewReviewScreen {
        let screen = PersonalizationNewReviewScreen()
        let reviews = reviews()
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.imageLoader = { view, url in DemoImageLoader.shared.load(url, into: view) }
        // The three that wait are the first ones.
        screen.items = Array(reviews.waiting.prefix(3))
        screen.onAddPhotos = { left in Array(KitCardExhibits.photos(5).prefix(min(2, left))) }
        screen.onBack = { toast("Back") }
        screen.submit = { item, form in await reviews.submit(item, form) }
        screen.onFinished = { toast(PersonalizationNewReviewScreen.defaultFinishedText) }
        return screen
    }
}

/// The login and the registration of the kit with the demo shop's stub of codes: no SMS goes out, any
/// code but 000000 signs in; the note under the steps says so. The ends of the flows show a toast. Then
/// the personal info with the layout's customer: the phone verified, the e-mail not, "Confirm e-mail" with
/// a toast, and "Save" on a stub that answers ok in half a second.
enum KitAuthExhibits {

    static func all() -> [ShowcaseViewController.Exhibit] {
        [
            ("Login screen — phone, then the code; the demo's stub: 000000 is a wrong code", { Exhibits.fullWidth(loginScreen()) }),
            ("Registration screen — the form, the code, the success; the same stub", { Exhibits.fullWidth(registrationScreen()) }),
            ("Personal info — the layout's customer; Save is a stub: half a second, then saved", { Exhibits.fullWidth(profileScreen()) })
        ]
    }

    /// The showcase's save: nothing is kept, the answer is ok in half a second.
    private final class ProfileSaveStub: PersonalizationProfileSource {
        func save(form: PersonalizationProfileForm) async -> PersonalizationProfileSaveResult {
            try? await _Concurrency.Task.sleep(nanoseconds: 500_000_000)
            return .ok
        }
    }

    private static func profileScreen() -> PersonalizationProfileEditScreen {
        let screen = PersonalizationProfileEditScreen()
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.source = ProfileSaveStub()
        screen.validatePhone = ShopPhone.validate
        screen.formatPhone = ShopPhone.format
        screen.profile = PersonalizationProfileForm(firstName: "User", lastName: "Name", phone: "+7 (123) 123-45-68", email: "username@mail.ru")
        screen.phoneVerified = true
        screen.emailVerified = false
        screen.onBack = { toast("Back") }
        screen.onConfirmEmail = { email in toast("Confirm \(email)") }
        return screen
    }

    private static let toast: (String) -> Void = { text in PersonalizationToast.show(text) }

    private static func loginScreen() -> PersonalizationLoginScreen {
        let screen = PersonalizationLoginScreen()
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.source = ShopAuthStub()
        screen.formatPhone = ShopPhone.format
        screen.noteText = ShopAuthStub.note
        screen.onBack = { toast("Back") }
        screen.onRegister = { toast(PersonalizationLoginScreen.defaultRegisterText) }
        screen.onSignedIn = { phone in toast("Signed in: \(ShopPhone.format(phone))") }
        return screen
    }

    private static func registrationScreen() -> PersonalizationRegistrationScreen {
        let screen = PersonalizationRegistrationScreen()
        screen.screenName = nil
        screen.isScrollEnabled = false
        screen.source = ShopAuthStub()
        screen.formatPhone = ShopPhone.format
        screen.noteText = ShopAuthStub.note
        screen.onBack = { toast("Back") }
        screen.onRegistered = { form in toast("Registered: \(form.name)\(form.newsletter ? ", with the news" : "")") }
        return screen
    }
}
