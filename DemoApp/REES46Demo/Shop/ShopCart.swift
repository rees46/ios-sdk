import UIKit
import REES46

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
    /// the numbers the cart sums, so the product is asked by its id first (`getProductInfo`, as the
    /// product page does). Without an answer the line comes from the card: its texts as shown and the
    /// numbers read back from them; a card whose price has no number is not added.
    ///
    /// A repeat tap on the product while its answer is pending adds nothing. The event carries the
    /// block of the tap that started the add (`source`), and the toast shows only while `host`, the
    /// screen that asked, is still on screen.
    static func addToCart(recommended product: PersonalizationProduct, source: TrackingSource?, from host: UIViewController?) {
        guard !product.id.isEmpty, pendingAdds.begin(product.id) else { return }
        weak var host = host
        withSDK { sdk in
            sdk.getProductInfo(id: product.id) { result in
                DispatchQueue.main.async {
                    defer { pendingAdds.end(product.id) }
                    let line: ShopCartProduct?
                    switch result {
                    case .success(let found) where !found.id.isEmpty:
                        line = found.cartProduct
                    case .success:
                        print("[demo shop] the product \(product.id) was not found: the card's texts go into the cart")
                        line = ShopCartProduct(card: product)
                    case .failure(let error):
                        print("[demo shop] the product \(product.id) did not load (\(error)): the card's texts go into the cart")
                        line = ShopCartProduct(card: product)
                    }
                    let onScreen = host?.viewIfLoaded?.window != nil
                    guard let line else {
                        print("[demo shop] the card of \(product.id) has no price: not added to the cart")
                        if onScreen { PersonalizationToast.show("Could not add to cart") }
                        return
                    }
                    cart.add(line, source: source)
                    if onScreen { PersonalizationToast.show("Added to cart") }
                }
            }
        }
    }

    /// The recommender products on their way to the cart.
    private static let pendingAdds = ShopPendingAdds()

    /// The server's cart once per launch, when the stored one is empty.
    static func restoreCart() {
        withSDK { sdk in
            cart.restoreIfEmpty(from: ShopCartRemoteAdapter<ProductInfo>(
                cartItems: { done in sdk.getProductsFromCart(completion: done) },
                productInfo: { id, done in sdk.getProductInfo(id: id, completion: done) },
                productId: \.id,
                cartProduct: \.cartProduct
            ))
        }
    }
}

/// The cart's events as the SDK's public tracking calls. A failed call is only logged: the demo does
/// not wait for the answers.
final class ShopSDKEvents: ShopCartEvents {

    static let shared = ShopSDKEvents()

    func addToCart(_ item: TrackingItem, source: TrackingSource?) {
        Shop.withSDK { sdk in sdk.tracking.addToCart(item: item, source: source, completion: Self.log("addToCart")) }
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

extension PersonalizationRecommenderBlock {
    /// The block as the source of an event: `dynamic` with its code, as the block remembers itself.
    var trackingSource: TrackingSource? {
        guard case .recommendations(let code, _, _, _) = source, !code.isEmpty else { return nil }
        return TrackingSource(type: .dynamic, code: code)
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
