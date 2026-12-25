import Foundation
import REES46

/// SDK product → kit card, for the screen that fetches its product itself (the product page) and for
/// the card a heart puts into the favorites.
///
/// The kit maps products inside its data-bound widgets, but that mapper is internal, so the demo
/// keeps a small one with the same rules:
/// - price — `price_formatted`, otherwise the number with its grouping and the currency
///   (`ShopPriceFormat`, the cart's sums are written the same way);
/// - old price — only when the old price is above the price: `oldprice_formatted`, otherwise the
///   number in the price's format (`products/get` sends the number alone);
/// - discount badge — only next to the old price and only for a positive `discount`, otherwise
///   `discount_percent`; its text is `discount_formatted` (it describes `discount`), otherwise
///   "<number>%", with exactly one "-" in front;
/// - image — `picture` (the resized copy), otherwise the original; no rating in the API.
enum ShopProductMapper {

    struct Fields {
        var id: String
        var name: String
        var price: Double
        var priceFormatted: String?
        var currency: String?
        var oldPrice: Double?
        var oldPriceFormatted: String?
        var discount: Int?
        var discountFormatted: String?
        var discountPercent: Int?
        var picture: String?
        var imageUrl: String?
        var brand: String?
        var url: String?
        var deeplink: String?
    }

    static func card(_ fields: Fields, actionText: String? = Shop.actionText) -> PersonalizationProduct {
        let oldPriceText = ShopPriceFormat.oldPriceText(
            fields.oldPrice, formatted: text(fields.oldPriceFormatted), price: fields.price, currency: text(fields.currency)
        )
        let hasOldPrice = oldPriceText != nil
        var discountText: String?
        if hasOldPrice {
            if let discount = fields.discount, discount > 0 {
                discountText = badge(fields.discountFormatted, discount)
            } else if let percent = fields.discountPercent, percent > 0 {
                discountText = badge(nil, percent)
            }
        }
        return PersonalizationProduct(
            id: fields.id,
            name: fields.name,
            price: text(fields.priceFormatted) ?? ShopPriceFormat.text(fields.price, currency: text(fields.currency)),
            imageUrl: text(fields.picture) ?? text(fields.imageUrl),
            brand: text(fields.brand),
            oldPrice: hasOldPrice ? oldPriceText : nil,
            discount: discountText,
            actionText: actionText,
            url: text(fields.url),
            deeplink: text(fields.deeplink)
        )
    }

    /// "6%", "-6%" and "--6%" all become "-6%"; nothing formatted — the number with "%".
    private static func badge(_ formatted: String?, _ number: Int) -> String {
        let body = (formatted ?? "").trimmingCharacters(in: .whitespaces).drop { $0 == "-" || $0 == "\u{2212}" }
        return "-" + (body.isEmpty ? "\(number)%" : String(body))
    }

    /// Missing strings come as `nil` or as "" depending on the model — both mean "none".
    static func text(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }
}

extension CategoryProduct {
    /// The product of a category as kit card data — what the favorites keep of it.
    var shopCard: PersonalizationProduct { ShopProductMapper.card(shopFields) }

    var shopFields: ShopProductMapper.Fields {
        ShopProductMapper.Fields(
            id: id ?? "", name: name ?? "", price: price ?? 0, priceFormatted: priceFormatted, currency: currency,
            oldPrice: oldPrice, oldPriceFormatted: oldPriceFormatted,
            discount: discount, discountFormatted: discountFormatted, discountPercent: discountPercent,
            picture: picture, imageUrl: imageUrl, brand: brand, url: url, deeplink: deeplinkIos
        )
    }
}

extension Product {
    /// The product of search results as kit card data — what the favorites keep of it.
    var shopCard: PersonalizationProduct { ShopProductMapper.card(shopFields) }

    var shopFields: ShopProductMapper.Fields {
        ShopProductMapper.Fields(
            id: id, name: name, price: price, priceFormatted: priceFormatted, currency: currency,
            oldPrice: oldPrice, oldPriceFormatted: oldPriceFormatted,
            discount: discount, discountFormatted: discountFormatted, discountPercent: discountPercent,
            picture: resizedImageUrl, imageUrl: imageUrl, brand: brand, url: url, deeplink: deeplinkIos
        )
    }
}

extension ProductInfo {
    /// The product of `getProductInfo` as kit card data — the product page renders its fields.
    var shopCard: PersonalizationProduct {
        ShopProductMapper.card(shopFields)
    }

    var shopFields: ShopProductMapper.Fields {
        ShopProductMapper.Fields(
            id: id, name: name, price: price, priceFormatted: priceFormatted, currency: currency,
            oldPrice: oldPrice, oldPriceFormatted: oldPriceFormatted,
            discount: discount, discountFormatted: discountFormatted, discountPercent: discountPercent,
            picture: resizedImageUrl, imageUrl: imageUrl, brand: brand, url: url, deeplink: deeplinkIos
        )
    }
}
