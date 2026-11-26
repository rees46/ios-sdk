import UIKit
@_spi(Bridge) import REES46

/// The cart and the favorites of the shop, wired to the SDK: one of each for the shop.
extension Shop {

    static let cart = ShopCartStore(events: ShopSDKEvents.shared)
    static let favorites = ShopFavoritesStore(events: ShopSDKEvents.shared)

    /// "Add to cart" from a card or a page: one more of the product in the cart and the toast.
    static func addToCart(_ product: ShopCartProduct) {
        cart.add(product)
        PersonalizationToast.show("Added to cart")
    }

    /// "Add to cart" from a recommender block: the block hands over the card's texts only, without
    /// the numbers the cart sums, so the product is asked by its id first (`products.getInfo`). The
    /// block has already remembered itself as the source of the event.
    static func addToCart(recommended product: PersonalizationProduct) {
        withSDK { sdk in
            sdk.products.getInfo(itemId: product.id) { result in
                DispatchQueue.main.async {
                    switch result {
                    case .success(let found?):
                        addToCart(found.cartProduct)
                    case .success(nil), .failure:
                        print("[demo shop] the product \(product.id) was not found: not added to the cart")
                        PersonalizationToast.show("Could not add to cart")
                    }
                }
            }
        }
    }

    /// The server's cart once per launch, when the stored one is empty.
    static func restoreCart() {
        withSDK { sdk in cart.restoreIfEmpty(from: ShopSDKCartRemote(sdk: sdk)) }
    }
}

/// The cart's events as the SDK's public tracking calls. A failed call is only logged: the demo does
/// not wait for the answers.
final class ShopSDKEvents: ShopCartEvents {

    static let shared = ShopSDKEvents()

    func addToCart(_ item: TrackingItem) {
        Shop.withSDK { sdk in sdk.tracking.addToCart(item: item, completion: Self.log("addToCart")) }
    }

    func syncCart(_ items: [TrackingItem]) {
        Shop.withSDK { sdk in sdk.tracking.syncCart(items: items, completion: Self.log("syncCart")) }
    }

    func removeFromCart(_ id: String) {
        Shop.withSDK { sdk in sdk.tracking.removeFromCart(itemId: id, completion: Self.log("removeFromCart")) }
    }

    func purchase(_ request: PurchaseTrackingRequest) {
        Shop.withSDK { sdk in sdk.tracking.purchase(request, completion: Self.log("purchase")) }
    }

    func addToFavorites(_ id: String) {
        Shop.withSDK { sdk in sdk.tracking.addToFavorites(itemId: id, completion: Self.log("addToFavorites")) }
    }

    func removeFromFavorites(_ id: String) {
        Shop.withSDK { sdk in sdk.tracking.removeFromFavorites(itemId: id, completion: Self.log("removeFromFavorites")) }
    }

    private static func log(_ name: String) -> (Result<Void, SdkError>) -> Void {
        { result in
            if case .failure(let error) = result { print("[demo shop] \(name) failed: \(error)") }
        }
    }
}

/// The server's cart and its products, through the SDK (`cart.get`, `products.getInfo`).
struct ShopSDKCartRemote: ShopCartRemote {

    let sdk: PersonalizationSDK

    func cart(_ done: @escaping (Result<[(id: String, quantity: Int)], Error>) -> Void) {
        sdk.cart.get { result in
            done(result.map { items in items.map { (id: $0.productId, quantity: $0.quantity) } }.mapError { $0 })
        }
    }

    func product(_ id: String, _ done: @escaping (ShopCartProduct?) -> Void) {
        sdk.products.getInfo(itemId: id) { result in
            switch result {
            case .success(let product?):
                done(product.cartProduct)
            case .success(nil):
                done(nil)
            case .failure(let error):
                print("[demo shop] the product \(id) of the server's cart did not load: \(error)")
                done(nil)
            }
        }
    }
}

// MARK: - Products as cart lines

extension ShopProductMapper {

    /// The product as the cart takes it: the numbers, and the texts its card shows.
    static func cartProduct(_ fields: Fields) -> ShopCartProduct {
        let card = card(fields, actionText: nil)
        return ShopCartProduct(
            id: fields.id,
            name: fields.name,
            imageUrl: card.imageUrl,
            price: fields.price,
            priceText: card.price,
            oldPrice: card.oldPrice == nil ? nil : fields.oldPrice,
            oldPriceText: card.oldPrice,
            currency: text(fields.currency)
        )
    }
}

extension ProductInfo {
    var cartProduct: ShopCartProduct { ShopProductMapper.cartProduct(shopFields) }
}

extension CategoryProduct {
    var cartProduct: ShopCartProduct {
        ShopProductMapper.cartProduct(ShopProductMapper.Fields(
            id: id ?? "", name: name ?? "", price: price ?? 0, priceFormatted: priceFormatted, currency: currency,
            oldPrice: oldPrice, oldPriceFormatted: oldPriceFormatted,
            discount: discount, discountFormatted: discountFormatted, discountPercent: discountPercent,
            picture: picture, imageUrl: imageUrl, brand: brand, url: url, deeplink: deeplinkIos
        ))
    }
}

extension Product {
    var cartProduct: ShopCartProduct {
        ShopProductMapper.cartProduct(ShopProductMapper.Fields(
            id: id, name: name, price: price, priceFormatted: priceFormatted, currency: currency,
            oldPrice: oldPrice, oldPriceFormatted: oldPriceFormatted,
            discount: discount, discountFormatted: discountFormatted, discountPercent: discountPercent,
            picture: resizedImageUrl, imageUrl: imageUrl, brand: brand, url: url, deeplink: deeplinkIos
        ))
    }
}

extension Rees46.Product {
    var cartProduct: ShopCartProduct {
        ShopProductMapper.cartProduct(ShopProductMapper.Fields(
            id: id, name: name, price: price, priceFormatted: priceFormatted, currency: currency,
            oldPrice: oldPrice, oldPriceFormatted: oldPriceFormatted,
            discount: nil, discountFormatted: discountFormatted, discountPercent: discountPercent,
            picture: picture, imageUrl: imageUrl, brand: brand, url: url, deeplink: deeplinkIos
        ))
    }
}
