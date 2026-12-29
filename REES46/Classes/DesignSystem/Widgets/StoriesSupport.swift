import UIKit

// Данные Stories V2: блок `stories/{code}` разбирается здесь, прямо из JSON. Модели старых
// сторис (`StoryContent` → `Slide`) при создании сами качают все картинки и ролики блока,
// поэтому V2 их не строит — иначе каждый файл качался бы дважды. Типы элементов старых сторис
// (`StoriesElement`, `StoriesProduct`, `StoriesPromoCodeElement`) побочных эффектов не имеют —
// они собираются из тех же словарей и уходят делегату, как у старых сторис.

/// Значения JSON ответа: числа и строки сервер присылает вперемешку.
enum StoriesJSON {

    /// Непустая строка без пробелов по краям; число — его запись. JSON `null` (в API v3 так
    /// приходят `background` и `preview` товарных слайдов) — `nil`, а не строка `"null"`.
    static func string(_ value: Any?) -> String? {
        let raw: String?
        switch value {
        case let text as String: raw = text
        case let number as NSNumber where !(number === kCFBooleanTrue || number === kCFBooleanFalse): raw = number.stringValue
        default: raw = nil
        }
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// Число с дробной частью: из числа или строки (`"19990.5"`, `"12,5"`), никогда не обрезается до целого.
    static func number(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber where !(number === kCFBooleanTrue || number === kCFBooleanFalse):
            return number.doubleValue
        case let text as String:
            let cleaned = text
                .replacingOccurrences(of: ",", with: ".")
                .components(separatedBy: .whitespacesAndNewlines).joined()
            return Double(cleaned)
        default:
            return nil
        }
    }

    static func bool(_ value: Any?) -> Bool? {
        switch value {
        case let flag as Bool: return flag
        case let number as NSNumber: return number.boolValue
        case let text as String: return ["true", "1"].contains(text.lowercased()) ? true : (["false", "0"].contains(text.lowercased()) ? false : nil)
        default: return nil
        }
    }

    static func object(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    static func objects(_ value: Any?) -> [[String: Any]] {
        value as? [[String: Any]] ?? []
    }
}

extension PersonalizationStory {

    /// Сторис блока. Сторис без слайдов показывать нечем — они отбрасываются, кроме кампаний-ссылок
    /// с ссылкой для iOS (кампания-ссылка без неё не показывается). Повтор id тоже:
    /// сервер иногда отдаёт одну сторис дважды; остаётся первая, иначе просмотренность склеивается.
    /// `v3` — лента API v3: слайды живут по правилам веба (`PersonalizationStorySlide.isV3`).
    static func list(json: [String: Any], v3: Bool = false) -> [PersonalizationStory] {
        var ids = Set<String>()
        return StoriesJSON.objects(json["stories"])
            .compactMap { PersonalizationStory(json: $0, v3: v3) }
            .filter { ($0.isLink ? $0.link != nil : !$0.slides.isEmpty) && ids.insert($0.id).inserted }
    }

    /// У ленты v3 слайд без медиа (`type` не `image` и не `video`) и без элемента `product` веб
    /// пропускает: он остаётся в сторис со своим сегментом прогресса (`isSkipped`), а показа у
    /// него нет — его проходит просмотрщик. Слайд без id отбрасывается, `start_position` за ним
    /// сдвигается на его место.
    init?(json: [String: Any], v3: Bool = false) {
        guard let id = StoriesJSON.string(json["id"]) else { return nil }
        var start = StoriesJSON.number(json["start_position"]).map { Int($0) } ?? 0
        var slides: [PersonalizationStorySlide] = []
        for (index, object) in StoriesJSON.objects(json["slides"]).enumerated() {
            if let slide = PersonalizationStorySlide(json: object, v3: v3) {
                slides.append(slide)
            } else if v3, index < start {
                start -= 1
            }
        }
        self.init(
            id: id,
            name: StoriesJSON.string(json["name"]) ?? "",
            avatarUrl: StoriesJSON.string(json["avatar"]),
            pinned: StoriesJSON.bool(json["pinned"]) ?? false,
            viewed: StoriesJSON.bool(json["viewed"]) ?? false,
            startPosition: start,
            slides: slides,
            shareable: StoriesJSON.bool(json["shareable"]) ?? true,
            shareUrl: StoriesJSON.string(json["share_url"])
        )
        // Состояние посетителя ленты v3: реакция и избранное.
        reaction = StoriesJSON.string(json["reaction"]).flatMap(Reaction.init(rawValue:))
        favorite = StoriesJSON.bool(json["favorite"]) ?? false
        widgetScore = StoriesJSON.number(json["widget_score"]).flatMap { $0.isFinite ? $0 : nil }
        avatarVideoUrl = Self.avatarVideo(json["avatar_video"])
        type = StoriesJSON.string(json["type"]).flatMap(CampaignType.init(rawValue:)) ?? .default
        // Кампания-ссылка: диплинк iOS, без него — ссылка сайта; пустая строка — ссылки нет.
        if isLink { link = StoriesJSON.string(json["link_ios"]) ?? StoriesJSON.string(json["link"]) }
    }
}

extension PersonalizationStory {

    /// Видео-превью (`avatar_video`): только http(s)-ссылка, как `avatarVideo` веба.
    static func avatarVideo(_ value: Any?) -> String? {
        guard let link = StoriesJSON.string(value) else { return nil }
        let lowercased = link.lowercased()
        return lowercased.hasPrefix("http://") || lowercased.hasPrefix("https://") ? link : nil
    }

    /// Есть ли у слайда элемент `product` — как `elements.find(x => x.type === 'product')` веба.
    static func hasProduct(_ slide: [String: Any]) -> Bool {
        StoriesJSON.objects(slide["elements"]).contains { StoriesJSON.string($0["type"]) == "product" }
    }
}

extension PersonalizationStorySlide {

    init?(json: [String: Any], v3: Bool = false) {
        guard let id = StoriesJSON.string(json["id"]) else { return nil }
        let elements = StoriesJSON.objects(json["elements"])
        func of(_ type: String) -> [[String: Any]] {
            elements.filter { StoriesJSON.string($0["type"]) == type }
        }
        // Свободная раскладка (`layout: 2`) — только у ленты v3: элементы с рамкой встают на холст.
        let free = v3 && Self.isFreeLayout(json)
        /// Рамка элемента на холсте; не свободная раскладка или рамки нет — `nil`.
        func frame(_ element: [String: Any], autoHeight: Bool) -> Frame? {
            free ? Frame(json: element["frame"], autoHeight: autoHeight) : nil
        }
        // Кнопка товарного слайда несёт товар слайда (`item`), если своего у неё нет: делегат
        // получает элемент кнопки, и хост открывает товар по `productId`, а не разбирает ссылку.
        // У слайда v3 — нет: кнопка без ссылки ничего не открывает, как в вебе.
        let item = v3 ? nil : of("product").lazy.compactMap { StoriesJSON.object($0["item"]) }.first
        // Элементы с теми же индексами, что в списках слайда: по ним стоят слои холста.
        var buttons: [Button] = [], textBlocks: [TextBlock] = [], polls: [PersonalizationStoryPoll] = []
        var products: Products?
        var layers: [(element: Int, layer: Layer)] = []
        for (index, element) in elements.enumerated() {
            switch StoriesJSON.string(element["type"]) {
            case "button":
                let json = item.map { item in element["item"] == nil ? element.merging(["item": item]) { own, _ in own } : element } ?? element
                guard var button = Button(json: json, v3: v3) else { continue }
                button.frame = frame(element, autoHeight: false)
                if button.frame != nil { layers.append((index, .button(buttons.count))) }
                buttons.append(button)
            case "text_block":
                guard var block = TextBlock(json: element, v3: v3) else { continue }
                block.frame = frame(element, autoHeight: true)
                if block.frame != nil { layers.append((index, .textBlock(textBlocks.count))) }
                textBlocks.append(block)
            case "poll":
                guard var poll = PersonalizationStoryPoll(json: element) else { continue }
                poll.frame = frame(element, autoHeight: true)
                if poll.frame != nil { layers.append((index, .poll(polls.count))) }
                polls.append(poll)
            case "products":
                // Карусель — первая с товарами, как раньше.
                guard products == nil, var carousel = Products(json: element) else { continue }
                carousel.frame = frame(element, autoHeight: false)
                if carousel.frame != nil { layers.append((index, .products)) }
                products = carousel
            default:
                continue
            }
        }
        self.init(
            id: id,
            kind: Self.kind(of: StoriesJSON.string(json["type"]) ?? ""),
            background: StoriesJSON.string(json["background"]),
            backgroundColor: v3
                ? PersonalizationStoryColors.parse(css: StoriesJSON.string(json["background_color"]))
                : PersonalizationStoryColors.parse(StoriesJSON.string(json["background_color"])),
            preview: StoriesJSON.string(json["preview"]),
            duration: StoriesJSON.number(json["duration"]) ?? Self.defaultDuration,
            buttons: buttons,
            offer: of("product").lazy.compactMap { Offer(element: $0) }.first,
            products: products,
            textBlocks: textBlocks,
            shareUrl: StoriesJSON.string(json["share_url"]),
            poll: polls.first
        )
        self.polls = polls
        isV3 = v3
        if v3, let fit = json["background_fit"] as? String {
            backgroundFit = BackgroundFit(rawValue: fit) ?? .contain
        }
        // Слайд без медиа и без товара веб пропускает (`show()`: `this.next()`).
        isSkipped = v3 && kind == .content && !PersonalizationStory.hasProduct(json)
        // Шапка слайда есть только у ленты v3: старая лента её не рисует.
        if v3 { header = of("header").lazy.compactMap { Header(json: $0) }.first }
        if v3 { overlay = PersonalizationStoryAppearance.overlay(json["overlay"]) }
        guard free else { return }
        isFreeLayout = true
        // Картинки и виджеты — только на холсте: без рамки их нет.
        for (index, element) in elements.enumerated() {
            switch StoriesJSON.string(element["type"]) {
            case "image":
                guard let frame = frame(element, autoHeight: false), let image = Image(json: element, frame: frame) else { continue }
                layers.append((index, .image(images.count)))
                images.append(image)
            case "widget":
                guard let frame = frame(element, autoHeight: true),
                      let widget = PersonalizationStoryWidget(json: element, frame: frame) else { continue }
                layers.append((index, .widget(widgets.count)))
                widgets.append(widget)
            default:
                continue
            }
        }
        // Порядок слоёв — порядок `elements`: первый снизу.
        self.layers = layers.sorted { $0.element < $1.element }.map(\.layer)
    }

    /// Тип слайда API: `image`, `video`, всё прочее (`""`) — слайд без медиа.
    static func kind(of type: String) -> Kind {
        switch type {
        case "image": return .image
        case "video": return .video
        default: return .content
        }
    }
}

extension PersonalizationStorySlide.Header {

    /// Шапка без иконки, заголовка и подзаголовка не рисуется. Ссылка — `link_ios`, иначе `link`.
    init?(json: [String: Any]) {
        let icon = StoriesJSON.string(json["icon"])
        let title = StoriesJSON.string(json["title"])
        let subtitle = StoriesJSON.string(json["subtitle"])
        guard icon != nil || title != nil || subtitle != nil else { return nil }
        self.init(
            iconUrl: icon,
            title: title,
            subtitle: subtitle,
            link: StoriesJSON.string(json["link_ios"]) ?? StoriesJSON.string(json["link"])
        )
    }
}

extension PersonalizationStorySlide.Button {

    /// Кнопка без подписи не рисуется. Ссылка — `link_ios`, иначе `link`. У кнопки ленты v3 —
    /// анимация появления, скругление 0–28 и рамка 1–4 (`appearance.md`): рамка — только с hex-цветом.
    init?(json: [String: Any], v3: Bool = false) {
        guard let title = StoriesJSON.string(json["title"]) else { return nil }
        self.init(
            title: title,
            link: StoriesJSON.string(json["link_ios"]) ?? StoriesJSON.string(json["link"]),
            element: StoriesElement(json: json)
        )
        guard v3 else { return }
        // Кнопка «Игра»: без кода игры — обычная ссылка.
        if StoriesJSON.string(json["action"]) == Action.game.rawValue, let code = StoriesJSON.string(json["game_code"]) {
            action = .game
            gameCode = code
        }
        typealias Appearance = PersonalizationStoryAppearance
        animation = PersonalizationStoryAnimation(json: json)
        cornerRadius = Appearance.clamped(json["border_radius"], Appearance.buttonRadiusRange)
        if let width = Appearance.clamped(json["border_width"], Appearance.buttonBorderRange), width > 0,
           let color = Appearance.hex(json["border_color"]) {
            borderWidth = width
            borderColor = color
        }
    }
}

extension PersonalizationStorySlide.Offer {

    /// Товар элемента `product`. Без названия товара нет. Подпись промокода — `title` элемента.
    init?(element json: [String: Any]) {
        guard let item = StoriesJSON.object(json["item"]), let name = StoriesJSON.string(item["name"]) else { return nil }
        let resized = StoriesJSON.object(item["image_url_resized"]).flatMap { StoriesJSON.string($0["520"]) }
        self.init(
            id: StoriesJSON.string(item["id"]) ?? "",
            brand: StoriesJSON.string(item["brand"]),
            name: name,
            imageUrl: resized ?? StoriesJSON.string(item["image_url"]) ?? StoriesJSON.string(item["picture"]),
            price: Self.price(item),
            oldPrice: Self.oldPrice(item),
            discountPercent: max(0, StoriesJSON.number(item["discount_percent"]) ?? 0),
            promoCode: StoriesJSON.string(item["promocode"]),
            priceWithPromoCode: StoriesJSON.string(item["price_with_promocode_formatted"]),
            promoCaption: StoriesJSON.string(json["title"]),
            link: StoriesJSON.string(item["deeplink_ios"]) ?? StoriesJSON.string(item["url"]),
            source: .product(StoriesElement(json: json))
        )
    }

    /// Товар карусели `products`. Скидка — `discount_percent`, а без неё считается по ценам.
    init?(carousel item: [String: Any], index: Int) {
        guard let name = StoriesJSON.string(item["name"]) else { return nil }
        let oldPrice = Self.oldPrice(item)
        var percent = StoriesJSON.number(item["discount_percent"]) ?? 0
        if percent <= 0, oldPrice != nil,
           let price = StoriesJSON.number(item["price"]), let old = StoriesJSON.number(item["oldprice"]), old > 0 {
            percent = ((old - price) / old * 100).rounded()
        }
        self.init(
            id: StoriesJSON.string(item["id"]) ?? StoriesJSON.string(item["url"]) ?? String(index),
            brand: StoriesJSON.string(item["brand"]),
            name: name,
            imageUrl: StoriesJSON.string(item["picture"]) ?? StoriesJSON.string(item["image_url"]),
            price: Self.price(item),
            oldPrice: oldPrice,
            discountPercent: max(0, percent),
            link: StoriesJSON.string(item["deeplink_ios"]) ?? StoriesJSON.string(item["url"]),
            source: .carousel(StoriesProduct(json: item))
        )
    }

    /// Цена строкой сервера; без неё — число и валюта.
    private static func price(_ item: [String: Any]) -> String {
        if let formatted = StoriesJSON.string(item["price_formatted"]) { return formatted }
        guard let number = StoriesJSON.string(item["price"]) else { return "" }
        return [number, StoriesJSON.string(item["currency"])].compactMap { $0 }.joined(separator: " ")
    }

    /// Старая цена — только если она численно больше цены; числа сравниваются с дробной частью.
    private static func oldPrice(_ item: [String: Any]) -> String? {
        guard let old = StoriesJSON.number(item["oldprice"]),
              let price = StoriesJSON.number(item["price"]),
              old > price else { return nil }
        return StoriesJSON.string(item["oldprice_formatted"])
    }
}

extension PersonalizationStorySlide.Products {

    init?(json: [String: Any]) {
        let items = StoriesJSON.objects(json["products"]).enumerated().compactMap {
            PersonalizationStorySlide.Offer(carousel: $0.element, index: $0.offset)
        }
        guard !items.isEmpty else { return nil }
        let labels = StoriesJSON.object(json["labels"])
        self.init(
            showLabel: StoriesJSON.string(labels?["show_carousel"]),
            hideLabel: StoriesJSON.string(labels?["hide_carousel"]),
            items: items
        )
    }
}

extension PersonalizationStorySlide.TextBlock {

    /// Пустой блок пропускается. Кегль по умолчанию — Small; интерлиньяж в админке —
    /// множитель кегля, без него — интерлиньяж пресета для этого кегля.
    ///
    /// Блок ленты v3 — по одному правилу на всех платформах: кегль по умолчанию — основной текст
    /// кита (Base/Default 16/24); жирность — `bold`, без него — старое `text_bold`; курсив —
    /// `italic`, без него — `text_italic` (истина — `true`, `1` и `"true"`); гарнитура
    /// `sans-serif`, `serif`, `monospace` (и `monospaced`); прозрачность заливки — проценты, как
    /// `calculateOpacity` веба (`PersonalizationStoryColors.cssOpacity`); кегль — любой 8–96
    /// (`fonts_palette.md`), шрифт проекта — `font_family`.
    init?(json: [String: Any], v3: Bool = false) {
        guard let text = StoriesJSON.string(json["text_input"]) else { return nil }
        let fontSize = StoriesJSON.number(json["font_size"]).map { v3 ? Self.fontSize($0) : CGFloat($0) }
        let body = PersonalizationTypography.baseDefault
        let size = fontSize ?? (v3 ? body.size : PersonalizationStoryTextBlock.Style.small.size)
        let spacing = CGFloat(StoriesJSON.number(json["text_line_spacing"]) ?? 0)
        let lineHeight: CGFloat
        if spacing > 0 {
            lineHeight = (size * spacing).rounded()
        } else if v3, fontSize == nil {
            lineHeight = body.lineHeight
        } else {
            lineHeight = PersonalizationStoryTextBlock.Style.presetLineHeight(for: size)
        }
        let bold = v3
            ? Self.flag(json["bold"]) ?? Self.flag(json["text_bold"])
            : StoriesJSON.bool(json["text_bold"]) ?? StoriesJSON.bool(json["bold"])
        let italic = v3
            ? Self.flag(json["italic"]) ?? Self.flag(json["text_italic"])
            : StoriesJSON.bool(json["italic"]) ?? StoriesJSON.bool(json["text_italic"])
        let fill = v3
            ? Self.fill(css: StoriesJSON.string(json["text_background_color"]), opacity: json["text_background_color_opacity"])
            : Self.fill(color: StoriesJSON.string(json["text_background_color"]), opacity: StoriesJSON.string(json["text_background_color_opacity"]))
        self.init(
            text: text,
            style: PersonalizationStoryTextBlock.Style(size: size, lineHeight: lineHeight),
            fontFamily: Self.family(StoriesJSON.string(json["font_type"]), v3: v3),
            bold: bold ?? false,
            italic: italic ?? false,
            alignment: Self.alignment(StoriesJSON.string(json["text_align"])),
            textColor: v3
                ? PersonalizationStoryColors.parse(css: StoriesJSON.string(json["text_color"]))
                : PersonalizationStoryColors.parse(StoriesJSON.string(json["text_color"])),
            fill: fill,
            yOffset: CGFloat(StoriesJSON.number(json["y_offset"]) ?? 0),
            promoCode: StoriesJSON.string(json["promocode"]),
            fontName: v3 ? StoriesJSON.string(json["font_family"]) : nil
        )
        if v3 { animation = PersonalizationStoryAnimation(json: json) }
    }

    /// Кегли блока ленты v3: целые 8–96.
    static let fontSizes: ClosedRange<CGFloat> = 8...96

    static func fontSize(_ value: Double) -> CGFloat {
        min(max(CGFloat(value.rounded()), fontSizes.lowerBound), fontSizes.upperBound)
    }

    /// Заливка блока: цвет с прозрачностью из админки. Без цвета заливки нет,
    /// без прозрачности — непрозрачная.
    static func fill(color: String?, opacity: String?) -> UIColor? {
        guard let base = PersonalizationStoryColors.parse(color) else { return nil }
        return base.withAlphaComponent(PersonalizationStoryColors.opacity(opacity) ?? 1)
    }

    /// Заливка блока ленты v3, как `calculateOpacity` веба: прозрачность — проценты; без неё или
    /// с негодной — цвет как есть (без своей альфы — непрозрачный).
    static func fill(css color: String?, opacity: Any?) -> UIColor? {
        guard let base = PersonalizationStoryColors.parse(css: color) else { return nil }
        guard let alpha = PersonalizationStoryColors.cssOpacity(opacity) else { return base }
        return base.withAlphaComponent(alpha)
    }

    /// Флаг блока ленты v3: истина — `true`, `1` и `"true"`; прочее заданное — ложь; нет или
    /// `null` — `nil`, и читается старый ключ.
    static func flag(_ value: Any?) -> Bool? {
        guard let value, !(value is NSNull) else { return nil }
        return PersonalizationStoryPoll.flag(value)
    }

    /// Гарнитура: `sans-serif`, `serif`, `monospaced`; у блока v3 и `monospace`, как в вебе.
    private static func family(_ type: String?, v3: Bool) -> PersonalizationStoryTextBlock.FontFamily {
        switch type {
        case "monospaced": return .monospaced
        case "monospace" where v3: return .monospaced
        case "serif": return .serif
        case "sans-serif": return .sansSerif
        default: return .default
        }
    }

    /// `left`/`start`, `center`, `right`/`end`; `start` и `end` — по направлению письма.
    static func alignment(_ value: String?) -> NSTextAlignment {
        let rightToLeft = UIView.userInterfaceLayoutDirection(for: .unspecified) == .rightToLeft
        switch value?.lowercased() {
        case "left": return .left
        case "right": return .right
        case "center": return .center
        case "end": return rightToLeft ? .left : .right
        default: return .natural
        }
    }
}

// MARK: - Просмотренность

/// Просмотренные слайды сторис — общее хранилище SDK по магазину (`localState`), то же,
/// что у старых сторис: кольца обеих лент сходятся. Слайд просмотрен, как только стал
/// текущим на остановившейся странице.
struct StoriesSeenState {
    let sdk: PersonalizationSDK?

    func seen(_ story: PersonalizationStory) -> Set<String> {
        let ids = Set(story.slides.map(\.id))
        return Set(sdk?.localState?.viewedSlides(storyId: story.id) ?? []).intersection(ids)
    }

    func markSeen(_ slide: PersonalizationStorySlide, of story: PersonalizationStory) {
        guard let state = sdk?.localState else { return }
        var ids = state.viewedSlides(storyId: story.id)
        guard !ids.contains(slide.id) else { return }
        ids.append(slide.id)
        state.setViewedSlides(ids, storyId: story.id)
    }

    func barItem(_ story: PersonalizationStory) -> PersonalizationStoriesBar.Item {
        Self.barItem(story, seen: seen(story))
    }

    func startSlide(_ story: PersonalizationStory) -> Int {
        Self.startSlide(story, seen: seen(story))
    }

    /// Сторис просмотрена: так сказал сервер или просмотрены все её слайды.
    static func isViewed(_ story: PersonalizationStory, seen: Set<String>) -> Bool {
        story.viewed || (!story.slides.isEmpty && story.slides.allSatisfy { seen.contains($0.id) })
    }

    /// Превью ленты. Просмотренная незакреплённая — сплошное кольцо Neutral Subtle без сегментов.
    /// Закреплённая всегда остаётся закреплённой (кольцо Semantic/Warning и звезда), досмотренная
    /// закреплённая — тоже сплошное кольцо. Начатая — сегменты по слайдам, просмотренные
    /// подсвечены по своему номеру, а не по счёту.
    static func barItem(_ story: PersonalizationStory, seen: Set<String>) -> PersonalizationStoriesBar.Item {
        let viewed = isViewed(story, seen: seen)
        let state: PersonalizationStoryCover.State = story.pinned ? .pinned : (viewed ? .viewed : .default)
        let lit = Set(story.slides.indices.filter { seen.contains(story.slides[$0].id) })
        return PersonalizationStoriesBar.Item(
            id: story.id,
            title: story.name,
            imageUrl: story.avatarUrl,
            state: state,
            segments: viewed ? 0 : story.slides.count,
            seen: viewed ? [] : lit
        )
    }

    /// С какого слайда открыть сторис: просмотренную — с начала; начатую — с первого
    /// непросмотренного по порядку; нетронутую — с `startPosition` сервера в пределах сторис.
    static func startSlide(_ story: PersonalizationStory, seen: Set<String>) -> Int {
        guard !story.slides.isEmpty else { return 0 }
        if isViewed(story, seen: seen) { return 0 }
        if let first = story.slides.firstIndex(where: { !seen.contains($0.id) }), !seen.isEmpty {
            return first
        }
        return min(max(story.startPosition, 0), story.slides.count - 1)
    }

    /// С какого слайда открыть сторис, открытые по ссылке: первую сторис ответа (`shared`) — со
    /// слайда ссылки, если он в ней есть, иначе со `startPosition` (в обход просмотренности);
    /// остальные — как в ленте (`startSlide(_:seen:)`).
    static func startSlide(_ story: PersonalizationStory, seen: Set<String>, shared: PersonalizationStory, linkSlide: String?) -> Int {
        guard story.id == shared.id else { return startSlide(story, seen: seen) }
        return linkSlide.flatMap { id in story.slides.firstIndex { $0.id == id } } ?? story.startPosition
    }
}

/// Сторис ленты API v3 за время жизни загруженной ленты — как веб ведёт свою ленту в памяти:
/// сторис открывается на `start_position` ленты (продолжение считает сервер), кольцо обложки —
/// по `viewed` ленты. Сторис, из которой ушли вперёд — досмотрели последний слайд или свайпнули
/// к следующей, — до перезагрузки ленты считается просмотренной; открывается снова со слайда,
/// на котором из неё ушли, а досмотренная — с начала. На устройство ничего не пишется.
final class StoriesFeedProgress {

    private var viewed: Set<String> = []
    private var positions: [String: Int] = [:]
    /// Ответы на виджеты слайдов, отправленные за ход ленты: до её перезагрузки.
    let widgetAnswers = StoryWidgetAnswers()

    /// С какого слайда открыть сторис: где из неё ушли, иначе `start_position` ленты.
    func startSlide(_ story: PersonalizationStory) -> Int {
        positions[story.id] ?? story.startPosition
    }

    /// Сторис уже показывали за этот ход: её слайд был на экране или из неё ушли вперёд.
    func wasShown(_ story: PersonalizationStory) -> Bool {
        positions[story.id] != nil
    }

    /// Слайд показан.
    func shown(_ slide: PersonalizationStorySlide, of story: PersonalizationStory) {
        guard let index = story.slides.firstIndex(where: { $0.id == slide.id }) else { return }
        positions[story.id] = index
    }

    /// Из сторис ушли вперёд: она просмотрена; досмотренная (`throughEnd`) откроется с начала.
    func leftForward(_ story: PersonalizationStory, throughEnd: Bool) {
        viewed.insert(story.id)
        if throughEnd { positions[story.id] = 0 }
    }

    func isViewed(_ story: PersonalizationStory) -> Bool {
        story.viewed || viewed.contains(story.id)
    }

    /// Кампания просмотрена без плеера — переход кампании-ссылки (по `view` сервер отметит её сам).
    func markViewed(_ story: PersonalizationStory) {
        viewed.insert(story.id)
    }

    /// Обложка ленты: просмотренная — сплошное кольцо, остальные — сегменты без подсветки;
    /// закреплённая — всегда закреплённая.
    func barItem(_ story: PersonalizationStory) -> PersonalizationStoriesBar.Item {
        let viewed = isViewed(story)
        let state: PersonalizationStoryCover.State = story.pinned ? .pinned : (viewed ? .viewed : .default)
        return PersonalizationStoriesBar.Item(
            id: story.id,
            title: story.name,
            imageUrl: story.avatarUrl,
            state: state,
            segments: viewed ? 0 : story.slides.count,
            seen: [],
            videoUrl: story.avatarVideoUrl
        )
    }
}

// MARK: - Порядок просмотренных

/// Порядок ленты при `viewed_order: end` (`player_behavior.md`, `orderViewed` веба): закреплённые
/// первыми в своём порядке, затем непросмотренные, затем просмотренные; кампании, просмотренные
/// после прошлой перестановки (их нет в `viewedBefore`), — в самом конце. Перестановка устойчивая.
/// Без `viewedBefore` все просмотренные — старые.
enum StoriesViewedOrder {

    static func order(
        _ stories: [PersonalizationStory],
        isViewed: (PersonalizationStory) -> Bool,
        viewedBefore: Set<String>? = nil
    ) -> [PersonalizationStory] {
        func rank(_ story: PersonalizationStory) -> Int {
            if story.pinned { return 0 }
            if !isViewed(story) { return 1 }
            let old = viewedBefore?.contains(story.id) ?? true
            return old ? 2 : 3
        }
        return stories.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }
}

// MARK: - Загрузка блока

/// Блок сторис с сервера: тот же запрос, что у старых сторис (`stories/{code}`), но без их
/// разбора с загрузкой медиа и без смены сессии SDK; с `v3Domain` — лента API v3 на этом
/// хосте. Ответ приходит на главную очередь.
enum StoriesBlockLoader {

    static func load(
        sdk: PersonalizationSDK,
        code: String,
        v3Domain: String?,
        completion: @escaping (Result<[PersonalizationStory], SdkError>) -> Void
    ) {
        loadFeed(sdk: sdk, code: code, v3Domain: v3Domain) { completion($0.map(\.stories)) }
    }

    /// Лента целиком: сторис и, у API v3, настройки темы блока.
    static func loadFeed(
        sdk: PersonalizationSDK,
        code: String,
        v3Domain: String?,
        completion: @escaping (Result<StoriesFeed, SdkError>) -> Void
    ) {
        if let v3Domain {
            return StoriesApiV3(domain: v3Domain).feed(sdk: sdk, code: code, completion: completion)
        }
        sdk.sessionQueue.addOperation {
            let params = [SdkConstants.shopId: sdk.shopId, SdkConstants.did: sdk.deviceId]
            sdk.getRequest(path: "stories/\(code)", params: params, false) { result in
                let mapped = result.map { StoriesFeed(stories: PersonalizationStory.list(json: $0), settings: nil) }
                MainThread.run { completion(mapped) }
            }
        }
    }
}

/// Лента блока: сторис и настройки темы (`settings` ленты v3; у старого API — `nil`).
struct StoriesFeed {
    let stories: [PersonalizationStory]
    let settings: PersonalizationStoriesSettings?
}

// MARK: - Сессия просмотра

/// Просмотрщик на данных SDK: трекинг, просмотренность, делегат и ссылки — общие у виджета
/// и у `PersonalizationStories.show`. Просмотрщик держит сессию, пока открыт.
///
/// Трекинг (`track/stories`) — всегда с кодом своего блока и своим инстансом SDK: `view`,
/// когда слайд стал текущим, `click` — на кнопку, товар (кнопка товарного слайда, карусель)
/// и копирование промокода. Id не положительным целым (динамические слайды вида `39_0`)
/// не трекаются. Источник `stories` для атрибуции ставит сам трекинг SDK.
///
/// С `v3Domain` события уходят в API v3 (`…/events`), и для виртуальных слайдов товарных
/// кампаний тоже, как у веба; к `view` и `click` добавляются `share` и `shared_open`, а
/// копирование промокода `click` не шлёт. Источник для атрибуции на `view` и `click` ставится
/// так же, как в старом трекинге.
///
/// Ссылки — как у старых сторис: делегат узнаёт о нажатии и решает в
/// `shouldOpenLinkBySdk(url:)`, открыть ли ссылку SDK; просмотрщик закрывается до этого
/// в любом случае. `receiveIosLink` не зовётся, как и у старых сторис.
final class StoriesSession {

    let sdk: PersonalizationSDK?
    let code: String
    /// API v3, если лента пришла оттуда; `nil` — старый трекинг.
    let v3: StoriesApiV3?
    weak var delegate: StoriesCommunicationProtocol?
    var texts = PersonalizationStoriesTexts()
    var imageLoader: ((UIImageView, String) -> Void)?
    /// Ссылка перед окном «Поделиться», как у просмотрщика.
    var shareUrlTransform: ((String) -> String)?
    /// Транспорт опросов вместо клиента API v3 (тесты, офлайн-демо). Опросы есть только с v3.
    var pollTransport: PersonalizationStoryPollTransport?
    /// Транспорт ответов виджетов вместо клиента API v3 (тесты). Виджеты есть только с v3.
    var widgetTransport: StoryWidgetTransport?
    /// Ход по ленте v3: с какого слайда открывать и что просмотрено. Виджет даёт свой — на
    /// время жизни загруженной ленты; у `show` и ссылки — свой на показ.
    var progress = StoriesFeedProgress()
    /// Слайд просмотрен — лента перерисовывает кольца.
    var onSeen: (() -> Void)?
    /// Кнопкой плеера изменилась кампания (`reaction`, `favorite`) — лента переносит её
    /// состояние к себе и пересчитывает папку «Сохраненные».
    var onStoryChange: ((PersonalizationStory, PersonalizationStoryAction) -> Void)?
    /// Открытие ссылки системой; подменяется в тестах.
    var openURL: (URL) -> Void = { UIApplication.shared.open($0) }

    /// Последний просмотрщик на данных SDK — ленты, `show` или ссылки. Открытие по ссылке
    /// закрывает его перед показом своего.
    static weak var openViewer: PersonalizationStoriesViewController?

    /// Настройки темы ленты v3 (`settings`); у старого API — `nil`.
    var settings: PersonalizationStoriesSettings?
    /// Просмотрщик этой сессии: доля показанного слайда для `view_time`.
    private weak var viewer: PersonalizationStoriesViewController?
    /// Кампания открыта — `preview_click` ушёл (или открыта ссылкой «Поделиться», там его нет).
    private var opened = false
    /// Время на слайде (`view_time`) — только у ленты v3; заводит `makeViewer`.
    private(set) var viewTimer: StoriesViewTimer?
    private var observers: [NSObjectProtocol] = []

    init(sdk: PersonalizationSDK?, code: String, v3Domain: String? = nil) {
        self.sdk = sdk
        self.code = code
        self.v3 = v3Domain.map { StoriesApiV3(domain: $0) }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    var seenState: StoriesSeenState {
        StoriesSeenState(sdk: sdk)
    }

    /// Просмотрщик на сторис блока, связанный с этой сессией. Сторис открываются с первого
    /// непросмотренного слайда (`StoriesSeenState.startSlide`), у ленты v3 — со `start_position`
    /// и дальше по ходу показа (`StoriesFeedProgress`). `link` — сторис открыты по ссылке: первая
    /// сторис ответа в первый раз — со слайда ссылки, если он в ней есть, иначе со
    /// `start_position` ответа; остальные — как обычно.
    func makeViewer(stories: [PersonalizationStory], startIndex: Int, link: StoriesShareLink? = nil) -> PersonalizationStoriesViewController {
        let viewer = PersonalizationStoriesViewController(stories: stories, startIndex: startIndex)
        viewer.texts = texts
        viewer.imageLoader = imageLoader
        viewer.shareUrlTransform = shareUrlTransform
        // Опросы слайдов — только в ленте v3: ответы уходят на её хост.
        if let v3, let sdk {
            // Ответ, принятый сервером, — слушателям событий SDK (`widget_answer`).
            let events = sdk.sdkEvents, code = self.code
            viewer.pollTransport = StoriesPollAnswerEvents(base: pollTransport ?? StoriesPollsApi(api: v3, sdk: sdk)) { storyId, slideId, answer in
                events.emitStories("widget_answer", code: code, storyId: storyId, slideId: slideId, params: answer)
            }
            viewer.pollShopId = sdk.shopId
            viewer.pollDeviceId = { sdk.deviceId }
            // Ответы — в разделе магазина, рядом с просмотренными слайдами.
            viewer.pollDefaults = (sdk as? SimplePersonalizationSDK)?.storage.partition
            // Виджеты слайдов: ответы — на хост ленты и в память до перезагрузки ленты.
            viewer.widgetTransport = widgetTransport ?? StoriesWidgetsApi(api: v3, sdk: sdk, code: code)
            viewer.widgetAnswers = progress.widgetAnswers
            viewer.onWidgetAnswer = { story, slide, widget, reply in
                // Записанный ответ — слушателям событий SDK, как `widget_answer` веба.
                let answer = reply.answer?.eventFields ?? [:]
                events.emitStories("widget_answer", code: code, storyId: story.id, slideId: slide.id, params: answer.merging([
                    "widget_type": widget.type,
                    "widget_id": widget.id,
                    "score": reply.score as Any
                ]) { _, own in own })
            }
        }
        let seen = seenState
        if v3 != nil {
            // Лента v3 — как веб: `start_position` ленты, а по ссылке первая сторис в первый раз —
            // со слайда ссылки, если он есть в ответе: `start_position` сервер ставит только по
            // своим слайдам, виртуальные слайды товарных кампаний (`39_2`) он не знает. Дальше она,
            // как любая сторис, — с того места, где из неё ушли.
            let progress = self.progress
            let shared = link.flatMap { _ in stories.first }
            viewer.startSlide = { story in
                if let shared, story.id == shared.id, !progress.wasShown(story),
                   let index = link?.slideId.flatMap({ id in story.slides.firstIndex { $0.id == id } }) {
                    return index
                }
                return progress.startSlide(story)
            }
            viewer.onStoryLeftForward = { [self] story, throughEnd in
                progress.leftForward(story, throughEnd: throughEnd)
                onSeen?()
            }
            // Свой выбор звука, отдельный от старых просмотрщиков; кнопкой — в раздел магазина, как
            // веб помнит его по сайту.
            viewer.muteChoice = sdk.map(Self.muteChoice) ?? PersonalizationStoryMuteChoice()
            // Кнопки плеера — из темы ленты v3.
            if let settings {
                viewer.actions = settings.actions
                viewer.actionColor = settings.actionColor
                viewer.actionActiveColor = settings.actionActiveColor
                // Поведение плеера из темы: свайп закрытия и видео на медленной сети.
                viewer.closeSwipe = settings.closeSwipe
                viewer.slowNetworkVideo = settings.slowNetworkVideo
                // Монитор сети — заранее: к первому видео-слайду путь уже известен.
                if settings.slowNetworkVideo == .poster { _ = PersonalizationStoryNetwork.isKnownSlow() }
            }
            viewer.onAction = { [self] story, slide, action in actionTapped(story, slide, action) }
        } else if let link, let shared = stories.first {
            viewer.startSlide = {
                StoriesSeenState.startSlide($0, seen: seen.seen($0), shared: shared, linkSlide: link.slideId)
            }
        } else {
            viewer.startSlide = { seen.startSlide($0) }
        }
        self.viewer = viewer
        // Открыта ссылкой «Поделиться» — `shared_open` вместо `preview_click`.
        opened = link != nil
        if v3 != nil { startViewTimer() }
        viewer.onSlideView = { [self] story, slide in slideShown(story, slide) }
        viewer.onStoryComplete = { [self] story in
            if let last = story.slides.last { track(.complete, story, last) }
        }
        viewer.onDismiss = { [self] story, slide in
            viewTimer?.stop()
            track(.close, story, slide)
        }
        viewer.onButtonTap = { [self, weak viewer] story, slide, button in buttonTapped(story, slide, button, in: viewer) }
        viewer.onHeaderTap = { [self, weak viewer] story, slide, header in headerTapped(story, slide, header, in: viewer) }
        viewer.onProductTap = { [self, weak viewer] story, slide, offer in productTapped(story, slide, offer, in: viewer) }
        viewer.onPromoCopied = { [self] story, slide, code in promoCopied(story, slide, code) }
        viewer.onShare = { [self] story, slide in track(.share, story, slide) }
        Self.openViewer = viewer
        return viewer
    }

    /// Выбор звука просмотрщика ленты v3: в разделе магазина под ключом с магазином, если раздел
    /// общий у нескольких (`StoragePartition.keyScope`, как у прочих ключей магазина).
    static func muteChoice(_ sdk: PersonalizationSDK) -> PersonalizationStoryMuteChoice {
        let storage = (sdk as? SimplePersonalizationSDK)?.storage
        let partition = storage?.partition ?? StoragePartition.store(ofShop: sdk.shopId)
        let scope = storage.map(\.keyScope)
            ?? StoragePartition.keyScope(shopId: sdk.shopId, storageKey: StoragePartition.storageKey(ofShop: sdk.shopId))
        return PersonalizationStoryMuteChoice(defaults: partition, key: StoragePartition.scoped(PersonalizationStoryAudio.rememberedKey, scope))
    }

    /// Старый трекинг шлёт только положительные целые id.
    static func isTrackable(_ id: String) -> Bool {
        Int(id).map { $0 > 0 } ?? false
    }

    func slideShown(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide) {
        // Прежний слайд ушёл — сначала его время, как в вебе; доля — с полосы прогресса, пока она его.
        viewTimer?.finish()
        // Открытие кампании — тапом по превью или программно: слайд, с которого она открылась.
        if !opened {
            opened = true
            track(.previewClick, story, slide)
        }
        track(.view, story, slide)
        viewTimer?.start(story, slide) { [weak self] in Double(self?.viewer?.slideProgress ?? 0) * 100 }
        if v3 != nil {
            progress.shown(slide, of: story)
        } else {
            seenState.markSeen(slide, of: story)
        }
        onSeen?()
    }

    /// Тап на превью кампании-ссылки: плеер не открывается. Серверу — `preview_click`, `view` и
    /// `click` с виртуальным слайдом `{id}_0`, слушателям — одно `link_open` (`url`), как в вебе;
    /// кампания просмотрена; потом переход по ссылке тем же путём, что у кнопки слайда (делегат,
    /// `shouldOpenLinkBySdk`). События не ждут ответа: переход в приложении процесс не прерывает.
    func followLink(_ story: PersonalizationStory) {
        guard let link = story.link else { return }
        let slideId = Self.linkSlideId(story)
        sdk?.sdkEvents.emitStories("click", type: "link_open", code: code, storyId: story.id, slideId: slideId, params: ["url": link])
        for event in [StoriesApiV3.Event.previewClick, .view, .click] {
            send(event, storyId: story.id, slideId: slideId)
        }
        progress.markViewed(story)
        onSeen?()
        open(link)
    }

    /// Виртуальный слайд кампании-ссылки в событиях.
    static func linkSlideId(_ story: PersonalizationStory) -> String {
        "\(story.id)_0"
    }

    /// Кампания открыта по ссылке и показана: `shared_open` на слайд ссылки.
    func sharedOpened(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide) {
        track(.sharedOpen, story, slide)
    }

    /// `click`: слушателям — ссылка перехода (`url`) и товар (`product_id`), как в вебе.
    private func trackClick(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, url: String? = nil, productId: String? = nil) {
        track(.click, story, slide, params: ["url": url as Any, "product_id": productId as Any])
    }

    /// Событие слайда: в API v3, если лента оттуда, иначе — `view` и `click` старым трекингом
    /// (остальных событий старый API не знает). Слушатели событий SDK получают его при любом API,
    /// как в вебе: оно о посетителе, а не о сервере. `params` — слушателям, `fields` — серверу.
    func track(
        _ event: StoriesApiV3.Event,
        _ story: PersonalizationStory,
        _ slide: PersonalizationStorySlide,
        params: [String: Any] = [:],
        fields: [String: Any] = [:]
    ) {
        guard let sdk else { return }
        sdk.sdkEvents.emitStories(event.rawValue, code: code, storyId: story.id, slideId: slide.id, params: params)
        send(event, storyId: story.id, slideId: slide.id, fields: fields)
    }

    /// Событие на сервер без слушателей SDK.
    private func send(_ event: StoriesApiV3.Event, storyId: String, slideId: String, fields: [String: Any] = [:]) {
        guard let sdk else { return }
        if let v3 {
            if event == .view || event == .click, !code.isEmpty {
                sdk.trackingSourceStore.store(type: TrackingSourceType.stories.rawValue, code: code)
            }
            v3.track(sdk: sdk, code: code, event: event, storyId: storyId, slideId: slideId, fields: fields)
            return
        }
        guard Self.isTrackable(storyId), Self.isTrackable(slideId) else { return }
        switch event {
        case .view: sdk.tracking.storyView(storyId: storyId, slideId: slideId, code: code)
        case .click: sdk.tracking.storyClick(storyId: storyId, slideId: slideId, code: code)
        default: break
        }
    }

    /// Время на слайде: `view_time` с `duration` (мс) и `progress` (%) — серверу и слушателям
    /// (`slide_time`). Уход приложения в фон отправляет слайд сразу, возврат начинает отсчёт заново.
    private func startViewTimer() {
        guard viewTimer == nil else { return }
        viewTimer = StoriesViewTimer { [weak self] story, slide, duration, progress in
            let fields: [String: Any] = ["duration": duration, "progress": progress]
            self?.track(.viewTime, story, slide, params: fields, fields: fields)
        }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                self?.viewTimer?.suspend()
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
                self?.viewTimer?.resume()
            }
        ]
    }

    /// Реакция на кампанию: `like`, `dislike` или `nil` — `unlike`, на слайд на экране.
    func setReaction(_ reaction: PersonalizationStory.Reaction?, _ story: PersonalizationStory, _ slide: PersonalizationStorySlide) {
        let event: StoriesApiV3.Event
        switch reaction {
        case .like?: event = .like
        case .dislike?: event = .dislike
        case nil: event = .unlike
        }
        track(event, story, slide)
    }

    /// Кампания в сохранённые (`favorite`) или из них (`unfavorite`), на слайд на экране.
    func setFavorite(_ favorite: Bool, _ story: PersonalizationStory, _ slide: PersonalizationStorySlide) {
        track(favorite ? .favorite : .unfavorite, story, slide)
    }

    /// Кнопка плеера: кампания уже с новым состоянием — событие и лента.
    func actionTapped(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, _ action: PersonalizationStoryAction) {
        switch action {
        case .like, .dislike: setReaction(story.reaction, story, slide)
        case .save: setFavorite(story.favorite, story, slide)
        }
        onStoryChange?(story, action)
    }

    /// Открытие игры кнопкой «Игра»; в тестах — подмена.
    var openGame: (_ code: String, _ sdk: PersonalizationSDK, _ storyId: String, _ apiHost: String?, _ viewer: UIViewController?,
                   _ onClose: @escaping () -> Void) -> Bool = { code, sdk, storyId, apiHost, viewer, onClose in
        PersonalizationGames.open(code, sdk: sdk, source: .story, sourceId: storyId, apiHost: apiHost, from: viewer, onClose: onClose)
    }

    /// Кнопка слайда: ссылка кнопки, у товарного слайда без неё — ссылка товара. Кнопка «Игра» — как
    /// в вебе: плеер на паузу, `click` (со ссылкой, если она есть), игра поверх плеера с `source=story`
    /// и id кампании; закрыли игру — плеер продолжает (если его не держит что-то ещё).
    func buttonTapped(
        _ story: PersonalizationStory,
        _ slide: PersonalizationStorySlide,
        _ button: PersonalizationStorySlide.Button,
        in viewer: PersonalizationStoriesViewController?
    ) {
        // Один `click` на нажатие: и когда игра открылась, и когда кнопка сработала как ссылка.
        trackClick(story, slide, url: slide.link(of: button))
        if button.action == .game, let code = button.gameCode, let sdk {
            viewer?.setPaused(.game, true)
            let opened = openGame(code, sdk, story.id, v3?.domain, viewer) { [weak viewer] in viewer?.setPaused(.game, false) }
            if opened { return }
            viewer?.setPaused(.game, false)
        }
        let element = button.element ?? slide.offer.flatMap { offer -> StoriesElement? in
            if case .product(let element)? = offer.source { return element }
            return nil
        }
        // Замыкания разовые и держат сессию сами: после `show` её больше никто не держит.
        leave(viewer, link: slide.link(of: button)) { [self] in
            if let element { delegate?.receiveSelectedProductData(products: element) }
        }
    }

    /// Шапка слайда: `click`, потом ссылка шапки, если она есть, как в вебе.
    func headerTapped(
        _ story: PersonalizationStory,
        _ slide: PersonalizationStorySlide,
        _ header: PersonalizationStorySlide.Header,
        in viewer: PersonalizationStoriesViewController?
    ) {
        trackClick(story, slide, url: header.link)
        leave(viewer, link: header.link) {}
    }

    /// Товар: кнопка товарного слайда без своих кнопок, карточка карусели. Картинка товара
    /// не нажимается.
    func productTapped(
        _ story: PersonalizationStory,
        _ slide: PersonalizationStorySlide,
        _ offer: PersonalizationStorySlide.Offer,
        in viewer: PersonalizationStoriesViewController?
    ) {
        trackClick(story, slide, url: offer.link, productId: offer.id)
        leave(viewer, link: offer.link) { [self] in
            switch offer.source {
            case .product(let element)?: delegate?.receiveSelectedProductData(products: element)
            case .carousel(let product)?: delegate?.receiveSelectedCarouselProductData(products: product)
            case nil: break
            }
        }
    }

    /// Промокод скопирован — из цены товара или из текстового блока. В API v3 это не `click`:
    /// клик — только кнопка, шапка и товар карусели, как в вебе.
    func promoCopied(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, _ code: String) {
        if v3 == nil { trackClick(story, slide) }
        delegate?.receiveSelectedPromocodeProductData(promoCodeSlide: Self.promoElement(code, on: slide))
    }

    /// Промокод для делегата: товар слайда, если код его; иначе — элемент с одним кодом.
    static func promoElement(_ code: String, on slide: PersonalizationStorySlide) -> StoriesPromoCodeElement {
        if let offer = slide.offer, offer.promoCode == code, case .product(let element)? = offer.source, let item = element.product {
            return item
        }
        return StoriesPromoCodeElement(json: ["promocode": code])
    }

    /// Со ссылкой — закрыть просмотрщик, потом сообщить делегату и открыть ссылку, если
    /// он не против; без ссылки — только сообщить.
    private func leave(_ viewer: PersonalizationStoriesViewController?, link: String?, notify: @escaping () -> Void) {
        guard let link else {
            notify()
            return
        }
        let finish = { [self] in
            notify()
            open(link)
        }
        guard let viewer else {
            finish()
            return
        }
        viewer.close(completion: finish)
    }

    func open(_ link: String) {
        guard let url = URL(string: link), delegate?.shouldOpenLinkBySdk(url: link) ?? true else { return }
        openURL(url)
    }
}

// MARK: - Время на слайде

/// Время на слайде для `view_time`, как `ViewTimer` веба: сколько слайд был на экране (`duration`,
/// мс, 0–3 600 000) и какая его доля показана (`progress`, %, 0–100). Считается один слайд: старт
/// следующего отправляет прежний. Уход в фон отправляет слайд сразу, возврат считает его заново.
final class StoriesViewTimer {

    /// Дольше сервер не принимает: приложение оставили открытым.
    static let maxDuration = 3_600_000

    typealias Send = (_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, _ duration: Int, _ progress: Int) -> Void

    private struct Timing {
        let story: PersonalizationStory
        let slide: PersonalizationStorySlide
        /// Текущая доля слайда, %.
        let progress: () -> Double
    }

    private var current: (timing: Timing, startedAt: TimeInterval)?
    private var suspended: Timing?
    private let send: Send
    private let now: () -> TimeInterval

    /// - Parameter now: часы в секундах, монотонные; подменяются в тестах.
    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, send: @escaping Send) {
        self.now = now
        self.send = send
    }

    /// Слайд на экране: прежний отправлен.
    func start(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, progress: @escaping () -> Double) {
        finish()
        suspended = nil
        current = (Timing(story: story, slide: slide, progress: progress), now())
    }

    /// Отправить слайд и больше его не считать.
    func finish() {
        guard let current else { return }
        self.current = nil
        let elapsed = ((now() - current.startedAt) * 1000).rounded()
        let duration = elapsed.isFinite ? Int(min(max(elapsed, 0), Double(Self.maxDuration))) : 0
        let share = current.timing.progress().rounded()
        let progress = share.isFinite ? Int(min(max(share, 0), 100)) : 0
        send(current.timing.story, current.timing.slide, duration, progress)
    }

    /// Просмотрщик закрыт: до следующего слайда ничего не считается.
    func stop() {
        finish()
        suspended = nil
    }

    /// Приложение ушло в фон: слайд отправлен сразу, после возврата считается заново.
    func suspend() {
        guard let timing = current?.timing else { return }
        finish()
        suspended = timing
    }

    /// Приложение вернулось.
    func resume() {
        guard let timing = suspended else { return }
        suspended = nil
        current = (timing, now())
    }
}
