import Foundation

/// Попап v3 из ответа `GET /api/v3/storefront/popups` (канал mobile): макет, триггер, частота и
/// дизайн. Разбор терпимый: числа строками, `null` в частоте, паузе и экранах — умолчания.
/// Неизвестный для mobile макет или триггер — `nil` и строка в лог.
struct PopupV3 {

    enum Layout: String {
        case banner, modal, fullscreen
        /// Боттомшит (DEV-4871): прижат к низу, затемнение по умолчанию, слот модалки.
        case bottomSheet = "bottom_sheet"
        /// Тост (DEV-4871): у края `placement`, без затемнения, автоскрытие, свой слот на один тост.
        case toast
        /// Встроенный баннер группы на экране приложения (`placement: slot`, DEV-4875): рисует его
        /// `PersonalizationBannerGroupView`, триггер и экраны у него не действуют.
        case inline
    }

    enum Trigger: String {
        case appStart = "app_start"
        case screenOpen = "screen_open"
        case timeOnScreen = "time_on_screen"
        case trackEvent = "track_event"
        case manual
    }

    enum Frequency: String {
        case onceSession = "once_session"
        case onceLife = "once_life"
        case onceDay = "once_day"
        case onceWeek = "once_week"
        case onceMonth = "once_month"
        case everyPage = "every_page"
    }

    enum Placement: String {
        case top, bottom, center
        /// Место в группе баннеров (`inline`).
        case slot
    }

    /// Лимиты показов одному посетителю (`show_limits`): за локальные сутки и всего; `nil` — без лимита.
    struct ShowLimits: Equatable {
        let userDay: Int?
        let userTotal: Int?

        init(userDay: Int?, userTotal: Int?) {
            self.userDay = userDay
            self.userTotal = userTotal
        }

        /// Только целые ≥ 1; `null`, 0 и мусор — без лимита. Нет ни одного лимита — `nil`. Число, не
        /// влезающее в `Int` (`1e19`), — `Int.max`: преобразование не падает.
        init?(json: Any?) {
            guard let object = json as? [String: Any] else { return nil }
            func limit(_ value: Any?) -> Int? {
                guard let number = PopupV3Value.number(value), number >= 1, number.isFinite else { return nil }
                // `Double(Int.max)` — это 2^63, уже за пределом `Int`: всё меньше него преобразуется.
                return number < Double(Int.max) ? Int(number.rounded(.down)) : Int.max
            }
            userDay = limit(object["user_day"])
            userTotal = limit(object["user_total"])
            if userDay == nil && userTotal == nil { return nil }
        }
    }

    /// Группа встроенного баннера (`banner_group`): код места на экране, ротация и интервал карусели.
    struct BannerGroup: Equatable {
        enum Rotation: String {
            /// Один баннер с наибольшим `priority`; при равных — следующий по кругу на каждую отрисовку.
            case priority
            /// Все баннеры по убыванию `priority`, смена через `interval_seconds` и свайпом.
            case carousel
        }

        /// Интервал карусели по умолчанию и нижняя граница, с.
        static let defaultInterval: TimeInterval = 5
        static let minInterval: TimeInterval = 1

        let code: String
        let rotation: Rotation
        let intervalSeconds: TimeInterval

        init(code: String, rotation: Rotation, intervalSeconds: TimeInterval = BannerGroup.defaultInterval) {
            self.code = code
            self.rotation = rotation
            self.intervalSeconds = intervalSeconds
        }

        init?(json: Any?) {
            guard let object = json as? [String: Any], let code = PopupV3Value.string(object["code"]) else { return nil }
            self.code = code
            rotation = (object["rotation"] as? String).flatMap(Rotation.init(rawValue:)) ?? .priority
            let interval = PopupV3Value.num(object["interval_seconds"], Self.defaultInterval)
            intervalSeconds = interval.isFinite && interval > 0 ? max(Self.minInterval, interval) : Self.defaultInterval
        }
    }

    let id: Int
    let layout: Layout
    let placement: Placement
    let trigger: Trigger
    /// Секунды у `time_on_screen`.
    let triggerValue: Double
    /// Имя события у `track_event`.
    let triggerEvent: String?
    let frequency: Frequency
    let cooldownMinutes: Double
    let promoCodeListId: String?
    /// Экраны показа; пусто — любой.
    let targetScreens: [String]
    let design: [String: Any]
    /// Лимиты показов на устройстве; `nil` — без лимитов.
    let showLimits: ShowLimits?
    /// Группа баннеров — только у `inline`.
    let bannerGroup: BannerGroup?
    /// Приоритет баннера в группе, 0–1000: больше — раньше.
    let priority: Int

    init?(json: [String: Any]) {
        guard let id = PopupV3Value.number(json["id"]).flatMap({ $0 == $0.rounded() ? Int(exactly: $0) : nil }) else {
            PopupsV3Log.log("popup without id skipped")
            return nil
        }
        guard let layout = (json["layout"] as? String).flatMap(Layout.init(rawValue:)) else {
            PopupsV3Log.log("popup \(id) skipped: layout \(json["layout"] ?? "nil") is not for mobile")
            return nil
        }
        // У встроенного баннера триггера нет: его показывает отрисованная группа.
        let parsedTrigger = (json["trigger_type"] as? String).flatMap(Trigger.init(rawValue:))
        guard let trigger = layout == .inline ? parsedTrigger ?? .manual : parsedTrigger else {
            PopupsV3Log.log("popup \(id) skipped: trigger \(json["trigger_type"] ?? "nil") is not for mobile")
            return nil
        }
        let group = BannerGroup(json: json["banner_group"])
        if layout == .inline && group == nil {
            PopupsV3Log.log("popup \(id) skipped: an inline banner without a banner group")
            return nil
        }
        self.id = id
        self.layout = layout
        switch layout {
        case .banner, .toast: placement = (json["placement"] as? String) == "bottom" ? .bottom : .top
        case .bottomSheet: placement = .bottom
        case .modal, .fullscreen: placement = .center
        case .inline: placement = .slot
        }
        self.trigger = trigger
        triggerValue = max(0, PopupV3Value.num(json["trigger_value"], 0))
        triggerEvent = PopupV3Value.string(json["trigger_event"])
        frequency = (json["frequency"] as? String).flatMap(Frequency.init(rawValue:)) ?? .onceSession
        cooldownMinutes = max(0, PopupV3Value.num(json["cooldown_minutes"], 0))
        promoCodeListId = PopupV3Value.string(json["promo_code_list_id"])
        targetScreens = (json["target_screens"] as? [Any] ?? []).compactMap { PopupV3Value.string($0) }
        design = json["design"] as? [String: Any] ?? [:]
        showLimits = ShowLimits(json: json["show_limits"])
        bannerGroup = layout == .inline ? group : nil
        priority = layout == .inline ? Int(max(0, min(1000, PopupV3Value.num(json["priority"], 0))).rounded(.down)) : 0
    }

    /// Модалка, фуллскрин и боттомшит — одно окно на процесс; баннер — свой слот сверху или снизу;
    /// тост — свой слот на один тост; встроенный баннер окон не занимает.
    var isModal: Bool { layout == .modal || layout == .fullscreen || layout == .bottomSheet }

    /// Тост: поверх модалки и баннеров, одновременно один.
    var isToast: Bool { layout == .toast }

    /// Встроенный баннер группы.
    var isInline: Bool { layout == .inline }

    /// Экран подходит: список пуст или экран в нём.
    func matches(screen: String?) -> Bool {
        targetScreens.isEmpty || screen.map(targetScreens.contains) == true
    }

    /// Нужен персональный промокод до показа: задан список и в дизайне есть `{{promo_code}}` или
    /// элемент `promoCode` не со статическим кодом.
    var needsPromoCode: Bool {
        guard promoCodeListId != nil else { return false }
        if let data = try? JSONSerialization.data(withJSONObject: design),
           let text = String(data: data, encoding: .utf8),
           PopupV3Variables.contains("promo_code", in: text) {
            return true
        }
        let elements = (design["elements"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        return elements.contains { raw in
            guard raw["type"] as? String == "promoCode" else { return false }
            let element = PopupV3Element(id: "", type: "promoCode", style: raw["style"] as? [String: Any] ?? [:])
            return element.string("promoSource") != "static"
        }
    }
}

/// Список попапов из ответа: `ttl` (строкой тоже, по умолчанию 300), попапы и `excluded`.
struct PopupsV3List {
    static let defaultTTL: TimeInterval = 300

    let ttl: TimeInterval
    let popups: [PopupV3]
    let excluded: [(id: String, reason: String)]

    init(payload: [String: Any]) {
        let ttl = PopupV3Value.num(payload["ttl"], Self.defaultTTL)
        self.ttl = ttl > 0 ? ttl : Self.defaultTTL
        popups = (payload["popups"] as? [Any] ?? []).compactMap { ($0 as? [String: Any]).flatMap(PopupV3.init(json:)) }
        excluded = (payload["excluded"] as? [Any] ?? []).compactMap { item in
            guard let object = item as? [String: Any], let id = PopupV3Value.string(object["id"]) else { return nil }
            return (id, PopupV3Value.string(object["reason"]) ?? "")
        }
    }

    init(ttl: TimeInterval, popups: [PopupV3]) {
        self.ttl = ttl
        self.popups = popups
        self.excluded = []
    }
}
