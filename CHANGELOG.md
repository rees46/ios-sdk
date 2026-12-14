# REES46 iOS SDK changelog

## Unreleased

### Features

* Category with a price range and sorting: `getCategory(category:limit:page:brands:locations:filters:priceMin:priceMax:sortBy:sortDir:completion:)` sends `price_min` / `price_max` and `sort_by` / `sort_dir` along with brands and facets. A new protocol requirement with a default implementation, so existing conformers keep compiling; the old `getCategory` calls are unchanged.
* `SearchResponse.brandCounts`: how many found products each brand has, from `brands[].count` (the response had it, the model dropped it).
* `ProductsListResponse.categories`: categories of the listed products with product counts, as in `CategoryResponse.categories` (the response had them, the model dropped them).
* Stories: the product callbacks carry the product id — `StoriesElement.productId`, `StoriesProduct.id` and `StoriesPromoCodeElement.id` are public, so a host opens the tapped product by id instead of parsing its link.
* Purchase tracking: optional `isGiftPackage` on `PurchaseTrackingRequest` — sent as `gift_package` only when `true`, the way `tax_free` is.
* Strict purchase tracking: `trackPurchase(_:recommendedBy:completion:)` with `PurchaseTrackingRequest` / `PurchaseItemRequest` (camelCase API; snake_case on the wire). Validation before send; `tax_free` only when `isTaxFree` is true; optional properties omitted when unset. Demo buttons for minimal and full payloads.
* The stories block collapses when a load brings nothing to show — a block switched off in the dashboard, or a failed request — instead of leaving an empty row on the screen. New `StoriesView.hasStories`, `onStoriesCollapse`, `StoriesView.defaultHeight` and `StoriesWidget.onCollapse(_:)` for hosts that pin the height themselves or draw their own header around the block.

### Behaviour changes

* A popup whose position is missing or not one of `centered`, `fixed_bottom`, `top` is shown fullscreen, as on Android; it used to come out centred. Every way of closing it reports the dismissal once.

### Fixes

* Stories: the loaded list is handed to the collection view on the main queue, which closes a crash (`Index out of range`) when the placeholder row outlived a shorter or empty list.
* The search agent (`search.agentDialog`, `search.agent`) now reads the server's answer: the server sends the common API v3 answer `{"status": "success", "payload": {…}}`, which the released versions did not read. An answer without `payload`, with a `status` other than `success` (a `fail` that came with a 2xx code) or without a body — `agentDialog` used to read it as a dialog without sessions — is `decoding`, as on Android.

### Deprecations

* `Event.orderCreated` — use `trackPurchase` with `PurchaseTrackingRequest` instead.

## Earlier releases

See release tags and commit history for versions prior to this file.
