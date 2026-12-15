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
