import UIKit

/// Сторис для просмотрщика кита: имя, аватар и слайды.
///
/// Данные — от хоста или от виджета `PersonalizationStories`, который собирает их из ответа
/// `stories/{code}`. Строки уже отформатированы сервером, картинки компоненты не грузят сами —
/// загрузчик приходит от хоста (у виджета есть встроенный).
public struct PersonalizationStory {
    public let id: String
    public let name: String
    public let avatarUrl: String?
    /// Видео-превью кампании в ленте (`avatar_video` ленты v3): http(s)-ссылка на mp4, без звука
    /// и по кругу вместо `avatarUrl`, который остаётся постером. Плеер, папка «Сохраненные» и
    /// соседние кампании показывают `avatarUrl`. Нет видео — `nil`.
    public internal(set) var avatarVideoUrl: String?
    /// Закреплена в ленте правилами блока (`pinned`): кольцо Semantic/Warning и метка «Закреплена»
    /// (`PersonalizationPinnedBadge`) — и после просмотра тоже. Не путать с `favorite` («Сохранить»).
    public let pinned: Bool
    /// Просмотрена по данным сервера.
    public let viewed: Bool
    /// С какого слайда открывать нетронутую сторис.
    public let startPosition: Int
    public let slides: [PersonalizationStorySlide]
    /// Кампанией можно делиться (`shareable`); без поля в ответе — можно.
    public let shareable: Bool
    /// Ссылка кампании для «Поделиться» (`share_url`, API v3) — у слайдов без своей.
    public let shareUrl: String?

    /// Тип кампании ленты v3 (`type`): обычная, товарная или кампания-ссылка (`link_campaigns.md`).
    public enum CampaignType: String {
        case `default`, product, link
    }

    /// Тип кампании (`type` ленты v3); без поля — `default`.
    public internal(set) var type: CampaignType = .default
    /// Ссылка кампании-ссылки для iOS: `link_ios`, без него — `link` сайта. У других типов — `nil`.
    public internal(set) var link: String?

    /// Кампания-ссылка: слайдов нет, тап на превью ведёт по `link`, плеер её пропускает.
    public var isLink: Bool { type == .link }

    /// Реакция посетителя на кампанию (API v3): одна на кампанию.
    public enum Reaction: String {
        case like, dislike
    }

    /// Реакция посетителя (`reaction` ленты v3); `nil` — нет. Меняет `PersonalizationStories.setReaction`.
    public internal(set) var reaction: Reaction?
    /// Кампания сохранена посетителем — кнопка «Сохранить», папка «Сохраненные» (`favorite` ленты
    /// v3). Меняют кнопка плеера и `PersonalizationStories.setFavorite`.
    public internal(set) var favorite = false
    /// Сумма баллов посетителя за ответы на виджеты кампании (`widget_score` ленты v3 и ответа на
    /// виджет); `nil` — сервер её не прислал (у вариантов нет баллов или ответов ещё не было).
    public internal(set) var widgetScore: Double?

    public init(
        id: String,
        name: String,
        avatarUrl: String? = nil,
        pinned: Bool = false,
        viewed: Bool = false,
        startPosition: Int = 0,
        slides: [PersonalizationStorySlide]
    ) {
        self.init(
            id: id, name: name, avatarUrl: avatarUrl, pinned: pinned, viewed: viewed,
            startPosition: startPosition, slides: slides, shareable: true, shareUrl: nil
        )
    }

    /// То же со ссылками «Поделиться» API v3.
    public init(
        id: String,
        name: String,
        avatarUrl: String? = nil,
        pinned: Bool = false,
        viewed: Bool = false,
        startPosition: Int = 0,
        slides: [PersonalizationStorySlide],
        shareable: Bool = true,
        shareUrl: String? = nil
    ) {
        self.id = id
        self.name = name
        self.avatarUrl = avatarUrl
        self.pinned = pinned
        self.viewed = viewed
        self.startPosition = startPosition
        self.slides = slides
        self.shareable = shareable
        self.shareUrl = shareUrl
    }

    /// Ссылка «Поделиться» слайда, как в вебе: своя ссылка слайда (`share_url`), без неё —
    /// ссылка кампании как есть. Только `http(s)`; кампания с `shareable: false`, слайд без
    /// ссылок или ссылка другой схемы — `nil`, и кнопки на слайде нет.
    public func shareUrl(of slide: PersonalizationStorySlide) -> URL? {
        guard shareable else { return nil }
        let link: String
        if let own = slide.shareUrl, !own.isEmpty {
            link = own
        } else if let campaign = shareUrl, !campaign.isEmpty {
            link = campaign
        } else {
            return nil
        }
        let lowercased = link.lowercased()
        guard lowercased.hasPrefix("http://") || lowercased.hasPrefix("https://") else { return nil }
        return URL(string: link)
    }
}

/// Слайд сторис.
///
/// `image` и `video` — медиа-слайды: по умолчанию фото или ролик вписан в экран целиком, поля вокруг —
/// `backgroundColor` (без него чёрные); поверх — текстовые блоки, кнопки и товары; они всегда
/// в тёмной теме кита. `content` — слайд без медиа (в API тип `""`): с товаром это карточка
/// товара (Card/Story View = Product / Promo / Discount) на Background/Card в теме приложения.
public struct PersonalizationStorySlide {

    public enum Kind {
        case image, video, content
    }

    /// Медиа слайда: что вписывать в экран.
    public enum Media: Equatable {
        case image(String)
        case video(String)
    }

    /// Кнопка слайда: в ките всегда Primary LG, стили админки не применяются — кроме скругления и
    /// рамки ленты v3 (`appearance.md`).
    public struct Button {
        /// Действие кнопки (`action` ленты v3): ссылка или игра.
        public enum Action: String {
            case link
            /// Открыть игру `gameCode` поверх плеера (DEV-4889); ссылки кнопки — запасные для SDK без игр.
            case game
        }

        public let title: String
        /// Своя ссылка кнопки для iOS: `link_ios`, иначе `link`.
        public let link: String?
        /// Элемент ответа: его получает `StoriesCommunicationProtocol`, как у старых сторис.
        public let element: StoriesElement?
        /// Анимация появления (`animation` ленты v3); `nil` — видна сразу.
        public internal(set) var animation: PersonalizationStoryAnimation?
        /// Скругление (`border_radius` ленты v3, 0–28); `nil` — кита.
        public internal(set) var cornerRadius: CGFloat?
        /// Рамка (`border_width` 1–4 с `border_color` ленты v3); 0 — без рамки.
        public internal(set) var borderWidth: CGFloat = 0
        public internal(set) var borderColor: UIColor?
        /// Рамка на холсте свободной раскладки; `nil` — кнопка внизу слайда, как раньше.
        public internal(set) var frame: Frame?
        /// `link` по умолчанию; `game` — только с кодом игры (`game_code`).
        public internal(set) var action: Action = .link
        /// Код игры кнопки «Игра».
        public internal(set) var gameCode: String?

        public init(title: String, link: String? = nil, element: StoriesElement? = nil) {
            self.title = title
            self.link = link
            self.element = element
        }
    }

    /// Шапка слайда — элемент `header` (лента API v3): иконка, заголовок и подзаголовок;
    /// нажатие — `click` и ссылка, как в вебе. Вид — кита.
    public struct Header: Equatable {
        public let iconUrl: String?
        public let title: String?
        public let subtitle: String?
        /// Ссылка для iOS: `link_ios`, иначе `link`; без неё нажатие только шлёт `click`.
        public let link: String?

        public init(iconUrl: String? = nil, title: String? = nil, subtitle: String? = nil, link: String? = nil) {
            self.iconUrl = iconUrl
            self.title = title
            self.subtitle = subtitle
            self.link = link
        }
    }

    /// Товар: элемент `product` слайда или карточка карусели `products`.
    public struct Offer {

        /// Откуда товар — для делегата те же типы, что у старых сторис.
        public enum Source {
            /// Элемент `product` слайда; сам товар — его `product` (`StoriesPromoCodeElement`).
            case product(StoriesElement)
            /// Карточка карусели `products`.
            case carousel(StoriesProduct)
        }

        public let id: String
        public let brand: String?
        public let name: String
        public let imageUrl: String?
        /// Цена, отформатированная сервером.
        public let price: String
        /// Старая цена — только если она численно больше текущей.
        public let oldPrice: String?
        /// Скидка в процентах, дробная как есть (12.5); 0 — без скидки.
        public let discountPercent: Double
        public let promoCode: String?
        /// Цена с промокодом, отформатированная сервером.
        public let priceWithPromoCode: String?
        /// Подпись над промокодом из админки (`title` элемента); `nil` — текст хоста.
        public let promoCaption: String?
        /// Ссылка на товар: `deeplink_ios`, иначе `url`.
        public let link: String?
        public let source: Source?

        public init(
            id: String,
            brand: String? = nil,
            name: String,
            imageUrl: String? = nil,
            price: String,
            oldPrice: String? = nil,
            discountPercent: Double = 0,
            promoCode: String? = nil,
            priceWithPromoCode: String? = nil,
            promoCaption: String? = nil,
            link: String? = nil,
            source: Source? = nil
        ) {
            self.id = id
            self.brand = brand
            self.name = name
            self.imageUrl = imageUrl
            self.price = price
            self.oldPrice = oldPrice
            self.discountPercent = discountPercent
            self.promoCode = promoCode
            self.priceWithPromoCode = priceWithPromoCode
            self.promoCaption = promoCaption
            self.link = link
            self.source = source
        }

        private var hasPromoCode: Bool {
            !(promoCode ?? "").isEmpty
        }

        /// Вид блока цены: промокод → `promoCode`, иначе скидка больше нуля → `discount`
        /// («N%», дробная остаётся дробной), иначе `price`.
        public var priceKind: PersonalizationStoryPrice.Kind {
            if let promoCode, hasPromoCode { return .promoCode(promoCode) }
            if discountPercent > 0 { return .discount(Self.percentText(discountPercent)) }
            return .price
        }

        /// Крупная цена: с промокодом — цена с промокодом, если сервер её прислал.
        public var displayedPrice: String {
            if hasPromoCode, let priceWithPromoCode, !priceWithPromoCode.isEmpty {
                return priceWithPromoCode
            }
            return price
        }

        /// Зачёркнутая цена. Старая цена, если она есть; с промокодом без старой цены —
        /// обычная цена, когда она выше цены с промокодом (F10: меньшую не зачёркиваем).
        /// Без чисел в строках решает их неравенство.
        public var crossedOutPrice: String? {
            if let oldPrice { return oldPrice }
            guard hasPromoCode, displayedPrice != price else { return nil }
            if let regular = Self.amount(price), let promo = Self.amount(displayedPrice) {
                return regular > promo ? price : nil
            }
            return price
        }

        /// Число из отформатированной цены: «1 190 900 ₽» → 1190900, «12,99 €» → 12.99.
        static func amount(_ text: String) -> Double? {
            var digits = text.filter { $0.isNumber || $0 == "," || $0 == "." }
            guard !digits.isEmpty else { return nil }
            // Последний разделитель с 1–2 цифрами после него — дробная часть, остальные — группы.
            if let last = digits.lastIndex(where: { $0 == "," || $0 == "." }) {
                let fraction = digits[digits.index(after: last)...]
                let whole = digits[..<last].filter(\.isNumber)
                digits = (1...2).contains(fraction.count) ? whole + "." + fraction : whole + fraction
            }
            return Double(digits)
        }

        /// Тот же товар с промокодом текстового блока слайда, если своего кода у товара нет (H2).
        /// Цена с промокодом относится только к своему коду товара, поэтому крупно остаётся
        /// обычная цена, а зачёркнута лишь старая — она уже выше обычной (H3). Промокод сильнее
        /// скидки, как и у своего кода.
        func withTextBlockPromoCode(_ code: String?) -> Offer {
            guard !hasPromoCode, let code, !code.isEmpty else { return self }
            return Offer(
                id: id,
                brand: brand,
                name: name,
                imageUrl: imageUrl,
                price: price,
                oldPrice: oldPrice,
                discountPercent: discountPercent,
                promoCode: code,
                priceWithPromoCode: nil,
                promoCaption: promoCaption,
                link: link,
                source: source
            )
        }

        /// Процент без лишних нулей: 10 → «10%», 12.5 → «12.5%».
        public static func percentText(_ value: Double) -> String {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = 2
            formatter.usesGroupingSeparator = false
            return (formatter.string(from: NSNumber(value: value)) ?? String(value)) + "%"
        }

        /// Карточка карусели кита. Скидка бейджем — только при старой цене.
        func cardProduct(id: String) -> PersonalizationProduct {
            PersonalizationProduct(
                id: id,
                name: name,
                price: price,
                imageUrl: imageUrl,
                brand: brand,
                oldPrice: oldPrice,
                discount: oldPrice != nil && discountPercent > 0 ? "-" + Self.percentText(discountPercent) : nil
            )
        }
    }

    /// Карусель товаров слайда и подписи её переключателя.
    public struct Products {
        /// Подпись свёрнутого переключателя (`labels.show_carousel`).
        public let showLabel: String?
        /// Подпись развёрнутого (`labels.hide_carousel`).
        public let hideLabel: String?
        public let items: [Offer]
        /// Рамка переключателя на холсте свободной раскладки; `nil` — переключатель внизу слайда.
        /// Карусель открывается как раньше — листом внизу.
        public internal(set) var frame: Frame?

        public init(showLabel: String? = nil, hideLabel: String? = nil, items: [Offer]) {
            self.showLabel = showLabel
            self.hideLabel = hideLabel
            self.items = items
        }
    }

    /// Рамка элемента свободной раскладки (`frame`): проценты холста 9:16 — левый верхний угол
    /// (`x`, `y`), ширина `w` и высота `h`. У текста, опроса и виджета высоты нет — она по содержимому.
    public struct Frame: Equatable {
        public let x: CGFloat
        public let y: CGFloat
        public let w: CGFloat
        public let h: CGFloat?

        public init(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat? = nil) {
            self.x = x
            self.y = y
            self.w = w
            self.h = h
        }
    }

    /// Картинка поверх фона — элемент `image` свободной раскладки. Касания проходят сквозь неё к
    /// слайду, как у фона.
    public struct Image: Equatable {
        /// Как картинка ложится в рамку, как `object-fit`.
        public enum Fit: String {
            case contain, cover
        }

        /// `uniqid` элемента.
        public let id: String
        /// http(s)-ссылка на файл.
        public let src: String
        public let fit: Fit
        /// Скругление в px холста шириной 400 (0–200).
        public let cornerRadius: CGFloat
        public let frame: Frame
        /// Анимация появления (`animation`); `nil` — видна сразу.
        public internal(set) var animation: PersonalizationStoryAnimation?

        public init(id: String, src: String, fit: Fit = .contain, cornerRadius: CGFloat = 0, frame: Frame) {
            self.id = id
            self.src = src
            self.fit = fit
            self.cornerRadius = cornerRadius
            self.frame = frame
        }
    }

    /// Слой холста свободной раскладки: элемент слайда по индексу в своём списке.
    public enum Layer: Equatable {
        case textBlock(Int)
        case button(Int)
        case poll(Int)
        case products
        case image(Int)
        case widget(Int)
    }

    /// Текстовый блок, см. `PersonalizationStoryTextBlock`.
    public struct TextBlock {
        public let text: String
        public let style: PersonalizationStoryTextBlock.Style
        public let fontFamily: PersonalizationStoryTextBlock.FontFamily
        public let bold: Bool
        public let italic: Bool
        public let alignment: NSTextAlignment
        /// `nil` — цвет по умолчанию для вида блока.
        public let textColor: UIColor?
        /// Заливка вместе с прозрачностью; `nil` или прозрачная — без рамки.
        public let fill: UIColor?
        /// Верх блока в процентах высоты слайда.
        public let yOffset: CGFloat
        /// Промокод блока: нажатие копирует его.
        public let promoCode: String?
        /// Анимация появления (`animation` ленты v3); `nil` — виден сразу.
        public internal(set) var animation: PersonalizationStoryAnimation?
        /// Шрифт проекта (`font_family` ленты v3): PostScript-имя или имя семейства шрифта,
        /// встроенного в приложение. Нет такого шрифта — `fontFamily` (`font_type`).
        public let fontName: String?
        /// Рамка на холсте свободной раскладки (высота — по тексту); `nil` — блок по `yOffset`.
        public internal(set) var frame: Frame?

        public init(
            text: String,
            style: PersonalizationStoryTextBlock.Style = .medium,
            fontFamily: PersonalizationStoryTextBlock.FontFamily = .default,
            bold: Bool = false,
            italic: Bool = false,
            alignment: NSTextAlignment = .natural,
            textColor: UIColor? = nil,
            fill: UIColor? = nil,
            yOffset: CGFloat = 0,
            promoCode: String? = nil,
            fontName: String? = nil
        ) {
            self.text = text
            self.style = style
            self.fontFamily = fontFamily
            self.bold = bold
            self.italic = italic
            self.alignment = alignment
            self.textColor = textColor
            self.fill = fill
            self.yOffset = yOffset
            self.promoCode = promoCode
            self.fontName = fontName
        }

        /// Пустой или из одних пробелов блок не рисуется.
        public var isBlank: Bool {
            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public let id: String
    public let kind: Kind
    /// Картинка или видео фона.
    public let background: String?
    /// Цвет полей вокруг вписанного медиа. Слайд без медиа его не использует.
    public let backgroundColor: UIColor?
    /// Постер видео.
    public let preview: String?
    /// Длительность показа, секунды. У видео — пока длина ролика неизвестна.
    public let duration: TimeInterval
    public let buttons: [Button]
    public let offer: Offer?
    public let products: Products?
    public let textBlocks: [TextBlock]
    /// Своя ссылка слайда для «Поделиться» (`share_url`, API v3); у товарных слайдов её нет.
    public let shareUrl: String?
    /// Опрос слайда (элемент `poll`, только API v3) — первый из `polls`; рисуется и на товарном
    /// слайде.
    public let poll: PersonalizationStoryPoll?

    /// Все опросы слайда, как веб рисует каждый элемент `poll`: каждый — своей карточкой на своём
    /// `y_offset`. У слайда хоста — его `poll`.
    public internal(set) var polls: [PersonalizationStoryPoll]

    /// Шапка слайда (элемент `header`, лента API v3); рисуется над содержимым слайда.
    public internal(set) var header: Header?

    /// Затемнение фона (`overlay` ленты v3): цвет с непрозрачностью `opacity / 100` на весь кадр —
    /// над медиа и цветом подложки, под элементами. `nil` — нет.
    public internal(set) var overlay: UIColor?

    /// Свободная раскладка (`layout: 2` ленты v3, `free_layout.md`): элементы с рамкой стоят на
    /// холсте 9:16 по своим `frame` в порядке слоёв `layers`; элементы без рамки рисуются как раньше.
    public internal(set) var isFreeLayout = false
    /// Элементы холста свободной раскладки в порядке `elements` ленты: первый — снизу. Индексы — в
    /// `textBlocks`, `buttons`, `polls`, `images`, `widgets`.
    public internal(set) var layers: [Layer] = []
    /// Картинки поверх фона (элемент `image`, только свободная раскладка).
    public internal(set) var images: [Image] = []
    /// Интерактивные виджеты (элемент `widget`, только свободная раскладка ленты v3).
    public internal(set) var widgets: [PersonalizationStoryWidget] = []

    /// Слайд ленты API v3: что на нём происходит — как в веб-SDK. Медиа — по `type`;
    /// `background_color` красит слайд без медиа; кнопка без своей ссылки ничего не открывает;
    /// у ролика кнопка звука — только при звуковой дорожке. Вид — кита. Ставит разбор ленты v3;
    /// слайды старой ленты и хоста живут по прежним правилам.
    var isV3 = false

    enum BackgroundFit: String { case contain, cover }
    var backgroundFit: BackgroundFit = .contain

    /// Слайд ленты v3, который веб пропускает: без медиа (`type` не `image` и не `video`) и без
    /// элемента `product`. Его сегмент прогресса остаётся и заполняется сразу; вперёд его
    /// проходят, назад через него шагают, `view` он не шлёт. Ставит разбор ленты v3.
    var isSkipped = false

    public init(
        id: String,
        kind: Kind,
        background: String? = nil,
        backgroundColor: UIColor? = nil,
        preview: String? = nil,
        duration: TimeInterval = PersonalizationStorySlide.defaultDuration,
        buttons: [Button] = [],
        offer: Offer? = nil,
        products: Products? = nil,
        textBlocks: [TextBlock] = []
    ) {
        self.init(
            id: id, kind: kind, background: background, backgroundColor: backgroundColor, preview: preview,
            duration: duration, buttons: buttons, offer: offer, products: products, textBlocks: textBlocks,
            shareUrl: nil, poll: nil
        )
    }

    /// То же со ссылкой «Поделиться» и опросом API v3.
    public init(
        id: String,
        kind: Kind,
        background: String? = nil,
        backgroundColor: UIColor? = nil,
        preview: String? = nil,
        duration: TimeInterval = PersonalizationStorySlide.defaultDuration,
        buttons: [Button] = [],
        offer: Offer? = nil,
        products: Products? = nil,
        textBlocks: [TextBlock] = [],
        shareUrl: String? = nil,
        poll: PersonalizationStoryPoll? = nil
    ) {
        self.id = id
        self.kind = kind
        self.background = background
        self.backgroundColor = backgroundColor
        self.preview = preview
        self.duration = duration > 0 ? duration : Self.defaultDuration
        self.buttons = buttons
        self.offer = offer
        self.products = products
        self.textBlocks = textBlocks
        self.shareUrl = shareUrl
        self.poll = poll
        self.polls = poll.map { [$0] } ?? []
    }

    /// Длительность слайда, когда API её не прислал или прислал ноль — одна на всех платформах.
    public static let defaultDuration: TimeInterval = 10

    /// Медиа слайда. Видео — у слайда `video` с адресом; картинка — у любого другого слайда
    /// с картинкой фона, а у слайда v3 — только у `image`: медиа решает `type`, как в вебе.
    /// Без адреса медиа нет.
    public var media: Media? {
        guard let url = background?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty else { return nil }
        switch kind {
        case .video: return .video(url)
        case .image: return .image(url)
        case .content: return isV3 ? nil : .image(url)
        }
    }

    /// Медиа-слайд: фото или видео, вписанные в экран.
    public var isMedia: Bool {
        media != nil
    }

    /// Текстовые блоки, которые рисуются: непустые и не на слайде с товаром — у него
    /// карточка товара вместо текста.
    public var visibleTextBlocks: [TextBlock] {
        offer == nil ? textBlocks.filter { !$0.isBlank } : []
    }

    /// Промокод текстовых блоков слайда: первый непустой код, кроме строки «null» (H2).
    /// На товарном слайде блоки не рисуются, и код уходит в блок цены карточки.
    public var textBlockPromoCode: String? {
        textBlocks.lazy
            .compactMap { $0.promoCode?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && $0 != "null" }
    }

    /// Товар для карточки слайда: свой промокод товара, без него — промокод текстового блока
    /// того же слайда (H2, H3).
    public var cardOffer: Offer? {
        offer?.withTextBlockPromoCode(textBlockPromoCode)
    }

    /// Затемнение сверху и снизу: 50% — у голого медиа (без товара и текстов), иначе 30%.
    public var scrimStrength: CGFloat {
        isMedia && offer == nil && visibleTextBlocks.isEmpty ? 0.5 : 0.3
    }

    /// Цвет полей вокруг вписанного медиа: `background_color` слайда, без него чёрный.
    public var letterboxColor: UIColor {
        backgroundColor ?? .black
    }

    /// Фон слайда: у медиа — поля вокруг кадра; без медиа — Background/Card кита, а у слайда
    /// v3 — `background_color`, если он задан, как в вебе.
    var fillColor: UIColor {
        if isMedia { return letterboxColor }
        return (isV3 ? backgroundColor : nil) ?? PersonalizationColor.backgroundCard
    }

    /// Тема слайда: медиа — тёмная тема кита (светлая шапка и текст поверх фото),
    /// остальные — тема приложения на Background/Card; слайд v3 со своим `background_color` —
    /// тема, чей текст кита контрастнее с этим цветом по WCAG (светлый — тёмная тема, тёмный —
    /// светлая), чтобы шапка и текст читались.
    public var interfaceStyle: UIUserInterfaceStyle {
        if isMedia { return .dark }
        if isV3, let backgroundColor { return PersonalizationStoryColors.interfaceStyle(on: backgroundColor) }
        return .unspecified
    }

    /// Ссылка кнопки: своя; у товарного слайда без неё — ссылка товара, а у слайда v3 кнопка
    /// без ссылки ничего не открывает, как в вебе.
    public func link(of button: Button) -> String? {
        isV3 ? button.link : button.link ?? offer?.link
    }
}
