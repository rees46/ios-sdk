# REES46 iOS SDK changelog

## Unreleased

### Features

* Stories on API v3: the font of the project in a text block (`font_family`) — a font built into the app, found by its PostScript name (`UIFont(name:size:)`) or its family name, case-insensitive; `bold` / `italic` are the faces of that family when it has them. Without the font the block keeps the system font of `font_type` of the same size, with one warning per name in the log. Any `font_size` 8–96 (clamped). `PersonalizationStorySlide.TextBlock.fontName`, `PersonalizationStoryTextBlock.fontName`.
* Stories on API v3: the video preview of a campaign in the feed (`avatar_video`) — muted, looped, inside the cover over the `avatar` poster (the poster until the first frame and on an error). Not played on Low Data Mode, 2G/3G or with Reduce Motion; only the previews on the screen play (a player per visible preview, released off the screen, in the background and under the full-screen player), the audio session is not touched. The player, the next campaigns and the "Saved" folder keep the `avatar`. `PersonalizationStory.avatarVideoUrl`, `PersonalizationStoriesBar.Item.videoUrl`.
* Stories on API v3 follow the player behavior of the block theme: `close_swipe` (`any` / `down` / `up`) — the vertical swipe that closes the player; `slow_network_video: poster` — a video slide with a `preview` is shown by its poster (timer by `duration`, no sound button) on Low Data Mode or 2G, and when its video gets no data for 3 s (the next videos of this opening too) or gets data but does not start in 10 s (this slide only); `viewed_order: end` — pinned, then not viewed, then viewed campaigns, reordered on load and after the player closes.
* Stories on API v3: link campaigns (`type: link`, the feed is asked with `campaign_types=link`). A tap on the preview does not open the player: `preview_click`, `view` and `click` go with the slide `{id}_0` (`link_open` with `url` to the SDK event listener) and `link_ios` (else `link`) is opened the way of a slide button. A link campaign without a link for iOS is not shown; the player skips link campaigns. `PersonalizationStory.type`, `link`, `isLink`.
* Stories on API v3: the player buttons "Like", "Dislike" and "Save" switched on in the block theme (`like_button` / `dislike_button` / `save_button`, colors `action_color` / `action_active_color`), their state restored from `reaction` / `favorite` of the feed; the "Saved" folder at the end of the feed (`saved_count`, `GET …/saved`), counted locally after "Save". `PersonalizationStoriesSettings.actions`, `actionActiveColor`, `showsSavedFolder`, `PersonalizationStoryAction`, texts `likeLabel` / `dislikeLabel` / `saveLabel` / `savedFolderTitle`.
* Stories on API v3 send `preview_click` (a campaign opened from the feed or by `show`, not by a share link), `complete` (the last slide is over), `close`, `view_time` with `duration` (ms) and `progress` (%) when a slide is left or the app goes to the background, and `like` / `dislike` / `unlike`, `favorite` / `unfavorite`; all of them reach the SDK event listener too. A campaign has `reaction` and `favorite` from the feed, set by `PersonalizationStories.setReaction(_:storyId:slideId:)` / `setFavorite(_:storyId:slideId:)`; the theme of the v3 feed is `PersonalizationStories.settings` (`PersonalizationStoriesSettings`: player buttons, `action_color`, `close_swipe`, `slow_network_video`, `viewed_order`, `saved_count`).
* SDK events for an external analytics (AppMetrica and the like): `sdk.setEventListener(source:_:)` (one closure per source, returns a `Cancellable`), `addEventListener(_:source:)` / `removeEventListener(_:source:)` with `PersonalizationEventListener` (the same listener on the same source is added once). `PersonalizationEvent` has the format and the type names of the web SDK (`event.json`): stories (`slide_view`, `click`, `share`, `shared_open`, `widget_answer`…) and popups v3 (`show`, `click`, `close`, `submit`, `subscribe`); called on the main thread, a subscription may come before the SDK init.
* Stories on API v3 and popups v3 are public API, no `@_spi(PersonalizationV3)` import: the v3 feed (block rules, polls, "Share") is switched on by `PersonalizationStories.apiV3Domain = "app.rees46.ru"` (or the dashboard's own domain), and `PersonalizationStories.handleLink(url) -> Bool` opens a stories link (`r46_stories` / `r46_story` / `r46_slide`) from a Universal Link, on a cold start too. The v3 feed request waits for the stories events still in flight, so a block shown again right after its last slide sees that view.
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

### Deprecations

* `PersonalizationFavoritesBadge` — use `PersonalizationPinnedBadge`: the star marks a campaign pinned in the feed, not a saved one.
* `Event.orderCreated` — use `trackPurchase` with `PurchaseTrackingRequest` instead.

## Earlier releases

See release tags and commit history for versions prior to this file.
