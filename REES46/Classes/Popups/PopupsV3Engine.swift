import Foundation

// Движок попапов v3 одного инстанса SDK: список, экраны, триггеры, частота, очередь, промокод.
// Логика — как у веба (`v3/src/popups-v3/controller.ts`), но вместо страниц — экраны приложения:
// хост зовёт `screenOpened(name)`, а маркетолог пишет эти имена в `target_screens`.
//
// Триггеры:
//   app_start       — при загрузке списка и на каждом открытом экране (частота решает, показывать ли);
//                     экран не из `target_screens` — ждём подходящего;
//   screen_open     — на `screenOpened(name)`, имя из списка или список пуст;
//   time_on_screen  — через `trigger_value` секунд на том же экране; смена экрана отменяет,
//                     уход в фон сбрасывает, при возврате отсчёт заново;
//   track_event     — на событии SDK `trackEvent` с именем `trigger_event`, если экран подходит
//                     (событийный триггер экрана не ждёт);
//   manual          — только `show(id:)`: без экранов, частоты и лимитов; показ не пишется ни в частоту,
//                     ни в счётчики лимитов (как веб).
//
// Боттомшит занимает слот модалки (ждёт её закрытия в очереди), тост — свой слот на один тост
// (показывается вместе с модалкой и баннерами, второй ждёт закрытия первого).
//
// Встроенные баннеры (`inline`, DEV-4875) на триггеры не встают: их берёт отрисованная группа
// (`PersonalizationBannerGroupView`) — `banners(group:)`, с частотой и лимитами на устройстве, без
// экранов и конкуренции окон.
//
// Пока игра (`PersonalizationGames`) на экране — открывается, открыта или ещё уходит, — попапы в
// своих окнах не показываются: ни по триггерам, ни ручные. Они ждут её ухода и показываются, если
// ещё подходят (тот же экран, передний план, частота и лимиты); `show` уходит в момент показа. Веб
// так не делает — это отличие мобильных: окно попапа встало бы над игрой или под ней. Встроенные
// баннеры — часть экрана приложения, их это не касается.
//
// Список живёт `ttl` ответа (300 с, 60 с у ленты с общими лимитами показов): по его истечении на
// переднем плане — запрос заново. Картинки попапов, которые могут показаться, грузятся заранее, а
// показ ждёт их не дольше 3 с (`PopupsV3Preload`).
//
// Все методы — на главном потоке.

protocol PopupsV3Timer {
    func cancel()
}

/// Часы и таймеры движка; в тестах — виртуальное время.
protocol PopupsV3Clock: AnyObject {
    var now: Date { get }
    func schedule(after delay: TimeInterval, _ block: @escaping () -> Void) -> PopupsV3Timer
}

final class PopupsV3SystemClock: PopupsV3Clock {
    private struct Work: PopupsV3Timer {
        let item: DispatchWorkItem
        func cancel() { item.cancel() }
    }

    var now: Date { Date() }

    func schedule(after delay: TimeInterval, _ block: @escaping () -> Void) -> PopupsV3Timer {
        let item = DispatchWorkItem(block: block)
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay), execute: item)
        return Work(item: item)
    }
}

/// Что показать: попап, его дизайн, витринные переменные и обратная связь с движком.
struct PopupV3Presentation {
    let popup: PopupV3
    let design: PopupV3Design
    let runtime: [String: String]
    /// Событие попапа (`click`, `close`, `submit`, `subscribe` с каналом).
    let onEvent: (String, String?) -> Void
    /// Попап закрыт (уже без события): слот свободен.
    let onClose: () -> Void
    /// Колёса фортуны показа: попытка на сервере после события формы (DEV-4955, DEV-4972).
    var wheels: PopupV3WheelSession?
}

/// Группа баннеров на экране: список изменился — отрисоваться заново.
protocol PopupsV3BannerGroupObserver: AnyObject {
    func bannersChanged()
}

/// Окна попапов: слоты (одна модалка на процесс, баннер сверху и снизу) и показ.
protocol PopupsV3Presenting: AnyObject {
    func isOpen(_ id: Int) -> Bool
    func canOpen(_ popup: PopupV3) -> (ok: Bool, reason: String?)
    /// Показ; `completion(false)` — показывать негде (нет сцены).
    func present(_ presentation: PopupV3Presentation, completion: @escaping (Bool) -> Void)
}

final class PopupsV3Engine {

    /// Пауза перед перезапросом списка после смены контекста.
    static let invalidateDelay: TimeInterval = 2

    var enabled = false {
        didSet { maybeStart() }
    }
    var ignoreInitFlag = false {
        didSet { maybeStart() }
    }
    var testMode = false
    var debug = false {
        didSet { PopupsV3Log.verbose = debug }
    }
    /// Показывать ли попапы самим (`enableAutoPopupPresentation` SDK); ручной показ — всегда.
    var autoPresentation: () -> Bool = { true }
    /// Игра на экране (`PersonalizationGames.isOnScreen`): попапы ждут её ухода (`gameLeftScreen`).
    var gameOnScreen: () -> Bool = { false }
    /// Событие попапа ушло на сервер — слушателям событий SDK (`popup`): id, событие, канал.
    var onEvent: (Int, String, String?) -> Void = { _, _, _ in }

    private let backend: PopupsV3Backend
    private let presenter: PopupsV3Presenting
    private let clock: PopupsV3Clock
    private let frequency: PopupsV3Frequency
    private let sid: () -> String
    private let images: PopupsV3ImageLoading

    /// Флаг `popups_v3` из `/init`; `nil` — инициализация ещё не закончилась.
    private(set) var initFlag: Bool?
    private(set) var started = false
    /// Попапы с триггером (без ручных и встроенных) в порядке списка.
    private(set) var popups: [PopupV3] = []
    /// Встроенные баннеры групп в порядке списка.
    private(set) var inline: [PopupV3] = []
    private let groups = NSHashTable<AnyObject>.weakObjects()
    /// Очередь баннеров с равным приоритетом по коду группы (ротация `priority`).
    private var rotation: [String: Int] = [:]
    /// Баннеры, закрытые крестиком, — до конца сеанса.
    private var dismissed: (sid: String, ids: Set<Int>) = ("", [])
    private var refreshTimer: PopupsV3Timer?
    private var armed = Set<Int>()
    private(set) var currentScreen: String?
    private var screenOpenedAt: Date?
    private(set) var isForeground = true
    private var timers: [Int: PopupsV3Timer] = [:]
    private(set) var queue: [Int] = []
    /// Отложенные на время игры, по порядку; ручные — со своим попапом (их нет в списке).
    private(set) var heldForGame: [(popup: PopupV3, manual: Bool)] = []
    private var showing = Set<Int>()
    private var listCache = PopupsV3ListCache()
    private var loading = false
    private var invalidateTimer: PopupsV3Timer?
    /// Последние данные смены контекста в этом сеансе: повтор тех же данных список не сбрасывает.
    private var signatures: [String: String] = [:]

    init(
        backend: PopupsV3Backend,
        presenter: PopupsV3Presenting,
        clock: PopupsV3Clock,
        frequency: PopupsV3Frequency,
        sid: @escaping () -> String,
        images: PopupsV3ImageLoading = PopupsV3Images.shared
    ) {
        self.backend = backend
        self.presenter = presenter
        self.clock = clock
        self.frequency = frequency
        self.sid = sid
        self.images = images
    }

    // MARK: - Старт и список

    /// `/init` закончился: флаг `popups_v3` из ответа.
    func initFinished(flag: Bool) {
        PopupsV3Log.log("init: popups_v3 \(flag)")
        initFlag = flag
        maybeStart()
    }

    /// Работает, если хост включил движок и `/init` прислал флаг (или хост велел его не ждать).
    var isActive: Bool {
        enabled && initFlag != nil && (ignoreInitFlag || initFlag == true)
    }

    private func maybeStart() {
        guard !started, enabled, let flag = initFlag else { return }
        guard flag || ignoreInitFlag else {
            PopupsV3Log.log("the init response has no popups_v3 flag, popups are off")
            return
        }
        started = true
        PopupsV3Log.log("started\(testMode ? " in test mode" : "")")
        load(force: false)
    }

    private func load(force: Bool) {
        let now = clock.now
        if !force, let cached = listCache.valid(now: now, sid: sid(), testMode: testMode) {
            return apply(cached)
        }
        guard !loading else { return }
        loading = true
        backend.fetchList(testMode: testMode, debug: debug) { [weak self] result in
            guard let self else { return }
            self.loading = false
            switch result {
            case .list(let list):
                self.listCache.store(list.popups, ttl: list.ttl, now: self.clock.now, sid: self.sid(), testMode: self.testMode)
                for item in list.excluded {
                    PopupsV3Log.log("popup \(item.id) excluded by the server: \(item.reason)")
                }
                self.scheduleRefresh()
                self.apply(list.popups)
            case .clientError:
                self.listCache.store([], ttl: PopupsV3List.defaultTTL, now: self.clock.now, sid: self.sid(), testMode: self.testMode)
                self.scheduleRefresh()
                self.apply([])
            case .failure:
                break
            }
        }
    }

    /// Список устареет через `ttl` ответа: тогда, на переднем плане, — запрос заново. Так попап,
    /// исчерпавший общий лимит (лента с `ttl: 60`), пропадает и у того, кто не уходил с экрана.
    private func scheduleRefresh() {
        refreshTimer?.cancel()
        refreshTimer = nil
        guard started, isForeground, let expires = listCache.expires else { return }
        refreshTimer = clock.schedule(after: max(0, expires.timeIntervalSince(clock.now))) { [weak self] in
            guard let self else { return }
            self.refreshTimer = nil
            guard self.isForeground else { return }
            PopupsV3Log.log("list expired")
            self.load(force: false)
        }
    }

    /// Свежий список: исчезнувшие попапы снимаются, новые встают на триггеры. Открытый попап остаётся.
    /// Группы баннеров перерисовываются; картинки тех, кто может показаться, грузятся заранее.
    private func apply(_ list: [PopupV3]) {
        inline = list.filter(\.isInline)
        let next = list.filter { $0.trigger != .manual && !$0.isInline }
        let ids = Set(next.map(\.id))
        for id in armed where !ids.contains(id) {
            timers.removeValue(forKey: id)?.cancel()
            armed.remove(id)
        }
        queue.removeAll { !ids.contains($0) }
        heldForGame.removeAll { !$0.manual && !ids.contains($0.popup.id) }
        popups = next
        PopupsV3Log.log("\(next.count) popup(s) armed, \(list.count - next.count) manual or inline")
        // Сначала — загрузка заранее: показ, сработавший сразу, лишь поднимет её приоритет.
        preloadAhead(next + inline)
        for popup in next where !armed.contains(popup.id) {
            armed.insert(popup.id)
            arm(popup)
        }
        notifyGroups()
    }

    /// Картинки попапов, которые могут показаться (частота и лимиты), — заранее, с низким приоритетом.
    private func preloadAhead(_ list: [PopupV3]) {
        for popup in list where frequency.canShow(popup, onScreen: false).ok {
            PopupsV3Preload.ahead(PopupsV3Preload.imageUrls(PopupV3Design(json: popup.design)), images: images)
        }
    }

    private func arm(_ popup: PopupV3) {
        switch popup.trigger {
        case .appStart:
            fire(popup)
        case .screenOpen:
            // Экран уже открыт, когда пришёл список, — он и считается открытым.
            if currentScreen != nil { fire(popup) }
        case .timeOnScreen:
            if currentScreen != nil, isForeground {
                let elapsed = screenOpenedAt.map { clock.now.timeIntervalSince($0) } ?? 0
                startTimer(popup, delay: popup.triggerValue - elapsed)
            }
        case .trackEvent, .manual:
            break
        }
    }

    // MARK: - Экраны, события, фон

    func screenOpened(_ name: String) {
        currentScreen = name
        screenOpenedAt = clock.now
        frequency.newScreen()
        cancelTimers()
        // Отложенные на время игры — для экрана, с которого ушли; триггеры нового сработают ниже.
        if !heldForGame.isEmpty {
            PopupsV3Log.log("\(heldForGame.count) popup(s) held for a game dropped: the screen changed")
            heldForGame.removeAll()
        }
        guard started else { return }
        PopupsV3Log.log("screen \(name)")
        for popup in popups {
            switch popup.trigger {
            case .appStart, .screenOpen:
                fire(popup)
            case .timeOnScreen:
                if popup.matches(screen: name), isForeground { startTimer(popup, delay: popup.triggerValue) }
            case .trackEvent, .manual:
                break
            }
        }
    }

    func trackEvent(_ name: String) {
        guard started else { return }
        for popup in popups where popup.trigger == .trackEvent && popup.triggerEvent == name {
            fire(popup)
        }
    }

    func enteredBackground() {
        isForeground = false
        cancelTimers()
        refreshTimer?.cancel()
        refreshTimer = nil
    }

    func enteredForeground() {
        guard !isForeground else { return }
        isForeground = true
        guard started else { return }
        if listCache.valid(now: clock.now, sid: sid(), testMode: testMode) == nil { load(force: false) } else { scheduleRefresh() }
        guard let screen = currentScreen else { return }
        for popup in popups where popup.trigger == .timeOnScreen && popup.matches(screen: screen) {
            startTimer(popup, delay: popup.triggerValue)
        }
    }

    /// Профиль, подписка или сегмент изменились: список заново через 2 с. Те же данные в этом
    /// сеансе повторно список не сбрасывают.
    func contextChanged(_ kind: String, signature: String) {
        guard signatures[kind] != signature else { return }
        signatures[kind] = signature
        invalidate()
    }

    /// Покупка: список заново всегда.
    func purchased() {
        invalidate()
    }

    private func invalidate() {
        guard started else { return }
        invalidateTimer?.cancel()
        invalidateTimer = clock.schedule(after: Self.invalidateDelay) { [weak self] in
            guard let self else { return }
            self.invalidateTimer = nil
            PopupsV3Log.log("list invalidated")
            self.listCache.clear()
            self.load(force: true)
        }
    }

    private func startTimer(_ popup: PopupV3, delay: TimeInterval) {
        timers.removeValue(forKey: popup.id)?.cancel()
        timers[popup.id] = clock.schedule(after: max(0, delay)) { [weak self] in
            self?.timers.removeValue(forKey: popup.id)
            self?.fire(popup)
        }
    }

    private func cancelTimers() {
        timers.values.forEach { $0.cancel() }
        timers.removeAll()
    }

    // MARK: - Показ

    /// Ручной показ: попап по id с сервера, без экранов, частоты и лимитов; в них не учитывается.
    /// Встроенный баннер так не показывается: его рисует группа на экране приложения, а в своём окне
    /// его прозрачная подложка глотала бы все касания и не закрывалась бы.
    func show(id: Int) {
        guard enabled else {
            PopupsV3Log.log("popup \(id) is not shown: popups are not enabled")
            return
        }
        backend.fetchPopup(id: id, testMode: testMode) { [weak self] popup in
            guard let popup else { return }
            guard !popup.isInline else {
                PopupsV3Log.log("popup \(id) skipped: an inline banner is shown by its banner group")
                return
            }
            self?.show(popup, manual: true)
        }
    }

    /// Триггер сработал: экран и частота.
    private func fire(_ popup: PopupV3) {
        guard popup.matches(screen: currentScreen) else {
            PopupsV3Log.log("popup \(popup.id) waits: screen \(currentScreen ?? "nil") is not in its target screens")
            return
        }
        let check = frequency.canShow(popup)
        guard check.ok else {
            PopupsV3Log.log("popup \(popup.id) skipped: \(check.reason ?? "")")
            return
        }
        show(popup, manual: false)
    }

    private func show(_ popup: PopupV3, manual: Bool) {
        let id = popup.id
        guard !popup.isInline, !showing.contains(id), !presenter.isOpen(id) else { return }
        if !manual {
            let check = frequency.canShow(popup)
            guard check.ok else {
                PopupsV3Log.log("popup \(id) skipped: \(check.reason ?? "")")
                return
            }
            guard autoPresentation() else {
                PopupsV3Log.log("popup \(id) skipped: automatic popup presentation is off")
                return
            }
        }
        guard !gameOnScreen() else { return holdForGame(popup, manual: manual) }
        let slot = presenter.canOpen(popup)
        guard slot.ok else {
            PopupsV3Log.log("popup \(id) postponed: \(slot.reason ?? "")")
            if !manual { enqueue(id) }
            return
        }
        let design = PopupV3Design(json: popup.design, layout: popup.layout)
        guard !design.isEmpty else {
            PopupsV3Log.log("popup \(id) skipped: the design has nothing to draw")
            return
        }
        guard !design.countdownEnded(at: clock.now) else {
            PopupsV3Log.log("popup \(id) skipped: its countdown is over")
            return
        }
        showing.insert(id)
        prepare(popup, design: design) { [weak self] runtime in
            guard let self else { return }
            guard let runtime else {
                self.showing.remove(id)
                PopupsV3Log.log("popup \(id) skipped: no promo code")
                return
            }
            self.present(popup, design: design, runtime: runtime, manual: manual)
        }
    }

    /// Перед показом: картинки (не дольше 3 с) и персональный промокод — параллельно, как веб.
    /// `nil` — промокода нет, попап не показывается. Без промокода и с картинками в памяти — сразу.
    private func prepare(_ popup: PopupV3, design: PopupV3Design, completion: @escaping ([String: String]?) -> Void) {
        let promoList = popup.needsPromoCode ? popup.promoCodeListId : nil
        var runtime: [String: String]? = promoList == nil ? [:] : nil
        var imagesReady = false
        var done = false
        let proceed = {
            guard !done, imagesReady, let value = runtime else { return }
            done = true
            completion(value)
        }
        if let promoList {
            backend.fetchPromoCode(listId: promoList) { code in
                guard !done else { return }
                guard let code else {
                    done = true
                    return completion(nil)
                }
                runtime = ["promo_code": code]
                proceed()
            }
        }
        PopupsV3Preload.wait(PopupsV3Preload.imageUrls(design), images: images, clock: clock) {
            imagesReady = true
            proceed()
        }
    }

    private func present(_ popup: PopupV3, design: PopupV3Design, runtime: [String: String], manual: Bool) {
        let id = popup.id
        // Пока ждали картинки и промокод, отсчёт мог кончиться: такой попап не показывается.
        guard !design.countdownEnded(at: clock.now) else {
            showing.remove(id)
            PopupsV3Log.log("popup \(id) skipped: its countdown is over")
            return
        }
        // Подготовка идёт до 3 с: приложение могло уйти в фон или на экран, которого нет в целевых.
        // Попап по триггеру тогда не показывается — его триггер сработает снова на своём экране.
        if !manual {
            guard isForeground else {
                showing.remove(id)
                PopupsV3Log.log("popup \(id) skipped: the app went to the background while it was prepared")
                return
            }
            guard popup.matches(screen: currentScreen) else {
                showing.remove(id)
                PopupsV3Log.log("popup \(id) skipped: screen \(currentScreen ?? "nil") is not in its target screens")
                return
            }
            // Приложение могло выключить автопоказ (`enableAutoPopupPresentation`) — например, на время
            // своего экрана поверх всего: попап по триггеру тогда не показывается, `show` не уходит.
            guard autoPresentation() else {
                showing.remove(id)
                PopupsV3Log.log("popup \(id) skipped: automatic popup presentation was switched off while it was prepared")
                return
            }
        }
        // Пока ждали картинки и промокод, могла открыться игра.
        guard !gameOnScreen() else {
            showing.remove(id)
            return holdForGame(popup, manual: manual)
        }
        // Пока ждали промокод, могла открыться другая модалка.
        let slot = presenter.canOpen(popup)
        guard slot.ok else {
            showing.remove(id)
            PopupsV3Log.log("popup \(id) postponed: \(slot.reason ?? "")")
            if !manual { enqueue(id) }
            return
        }
        let wheels = wheelSession(popupId: id)
        let presentation = PopupV3Presentation(
            popup: popup,
            design: design,
            runtime: runtime,
            onEvent: { [weak self] event, channel in self?.sendEvent(id, event, channel: channel, sent: wheels.formEvent(event)) },
            onClose: { [weak self] in
                wheels.dispose()
                PopupsV3Log.log("popup \(id) closed")
                self?.processQueue()
            },
            wheels: wheels
        )
        presenter.present(presentation) { [weak self] shown in
            guard let self else { return }
            self.showing.remove(id)
            guard shown else {
                PopupsV3Log.log("popup \(id) is not shown: no window scene on screen")
                return
            }
            if !manual { self.frequency.record(popup) }
            self.sendEvent(id, "show", channel: nil)
            PopupsV3Log.log("popup \(id) shown")
        }
    }

    // MARK: - Группы баннеров

    func addBannerGroup(_ group: PopupsV3BannerGroupObserver) {
        groups.add(group)
    }

    func removeBannerGroup(_ group: PopupsV3BannerGroupObserver) {
        groups.remove(group)
    }

    private func notifyGroups() {
        for case let group as PopupsV3BannerGroupObserver in groups.allObjects {
            group.bannersChanged()
        }
    }

    /// Баннеры группы `code`, которые можно показать: встроенные попапы этой группы, прошедшие
    /// частоту и лимиты на устройстве и не закрытые в этом сеансе, — по убыванию `priority`, при
    /// равных — в порядке списка. Пока движок не работает — пусто. `shown` — баннеры, уже показанные
    /// в отрисовке группы: их показ сам записан в частоту и лимиты, и они ими не отсеиваются.
    func bannerCandidates(group code: String, shown: Set<Int> = []) -> [PopupV3] {
        guard started else { return [] }
        if dismissed.sid != sid() { dismissed = (sid(), []) }
        let candidates = inline.enumerated().filter { item in
            let popup = item.element
            guard popup.bannerGroup?.code == code, !dismissed.ids.contains(popup.id) else { return false }
            if PopupV3Design(json: popup.design, layout: .inline).countdownEnded(at: clock.now) {
                PopupsV3Log.log("banner \(popup.id) of the group \(code) skipped: its countdown is over")
                return false
            }
            if shown.contains(popup.id) { return true }
            let check = frequency.canShow(popup, onScreen: false)
            if !check.ok { PopupsV3Log.log("banner \(popup.id) of the group \(code) skipped: \(check.reason ?? "")") }
            return check.ok
        }
        return candidates.sorted { lhs, rhs in
            lhs.element.priority != rhs.element.priority ? lhs.element.priority > rhs.element.priority : lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// Кандидаты с наибольшим приоритетом — из них ротация `priority` берёт по одному.
    func topBanners(group code: String, shown: Set<Int> = []) -> [PopupV3] {
        let candidates = bannerCandidates(group: code, shown: shown)
        guard let first = candidates.first else { return [] }
        return candidates.filter { $0.priority == first.priority }
    }

    /// Баннеры группы `code` на новую отрисовку: `priority` — один с наибольшим приоритетом, при
    /// равных — следующий по кругу на каждый вызов; `carousel` — все кандидаты.
    func banners(group code: String) -> [PopupV3] {
        let candidates = bannerCandidates(group: code)
        guard let first = candidates.first, let group = first.bannerGroup else { return [] }
        switch group.rotation {
        case .carousel:
            return candidates
        case .priority:
            let top = candidates.filter { $0.priority == first.priority }
            let turn = rotation[code, default: 0]
            rotation[code] = turn + 1
            return [top[turn % top.count]]
        }
    }

    /// Картинки и промокоды баннеров перед появлением группы (картинки — не дольше 3 с). Баннер без
    /// нужного ему промокода выпадает.
    func prepareBanners(_ banners: [PopupV3], completion: @escaping ([(popup: PopupV3, design: PopupV3Design, runtime: [String: String])]) -> Void) {
        var results: [Int: (PopupV3Design, [String: String])] = [:]
        var remaining = banners.count
        guard remaining > 0 else { return completion([]) }
        for banner in banners {
            let design = PopupV3Design(json: banner.design, layout: .inline)
            prepare(banner, design: design) { runtime in
                if let runtime { results[banner.id] = (design, runtime) }
                remaining -= 1
                guard remaining == 0 else { return }
                completion(banners.compactMap { banner in results[banner.id].map { (banner, $0.0, $0.1) } })
            }
        }
    }

    /// Баннер группы стал видимым: частота, счётчики лимитов и `show`.
    func bannerShown(_ popup: PopupV3) {
        frequency.record(popup)
        sendEvent(popup.id, "show", channel: nil)
        PopupsV3Log.log("banner \(popup.id) shown")
    }

    /// Колёса одного показа попапа `popupId`: попытка — на сервер, в тестовом режиме — с `testmode`.
    func wheelSession(popupId: Int) -> PopupV3WheelSession {
        PopupV3WheelSession(clock: clock) { [weak self] elementId, completion in
            guard let self else { return completion(.failure(.error)) }
            self.backend.spinWheel(popupId: popupId, elementId: elementId, testMode: self.testMode, completion: completion)
        }
    }

    /// Событие баннера группы (`click`, `close`, `submit`…). `close` убирает его из групп до конца
    /// сеанса. `sent` — запрос события закончился (событие формы перед попыткой колеса).
    func bannerEvent(_ popup: PopupV3, _ event: String, channel: String?, sent: (() -> Void)? = nil) {
        sendEvent(popup.id, event, channel: channel, sent: sent)
        guard event == "close" else { return }
        if dismissed.sid != sid() { dismissed = (sid(), []) }
        dismissed.ids.insert(popup.id)
    }

    /// Событие попапа — на сервер и слушателям событий SDK, как `sendEvent` веба.
    private func sendEvent(_ id: Int, _ event: String, channel: String?, sent: (() -> Void)? = nil) {
        if let sent {
            backend.sendEvent(popupId: id, event: event, channel: channel, completion: sent)
        } else {
            backend.sendEvent(popupId: id, event: event, channel: channel)
        }
        onEvent(id, event, channel)
    }

    private func enqueue(_ id: Int) {
        if !queue.contains(id) { queue.append(id) }
    }

    private func holdForGame(_ popup: PopupV3, manual: Bool) {
        PopupsV3Log.log("popup \(popup.id) postponed: a game is on the screen")
        guard !heldForGame.contains(where: { $0.popup.id == popup.id }) else { return }
        heldForGame.append((popup, manual))
    }

    /// Игра ушла с экрана: отложенные на её время — по порядку, если ещё подходят. Экран за игру
    /// сменился — их уже нет (`screenOpened`); приложение в фоне — не показываются.
    func gameLeftScreen() {
        guard !heldForGame.isEmpty, !gameOnScreen() else { return }
        let held = heldForGame
        heldForGame.removeAll()
        guard isForeground else {
            PopupsV3Log.log("\(held.count) popup(s) held for a game skipped: the app is in the background")
            return
        }
        for item in held {
            // Попап по триггеру — из текущего списка: его могли обновить или снять.
            let popup = item.manual ? item.popup : popups.first { $0.id == item.popup.id }
            guard let popup else { continue }
            show(popup, manual: item.manual)
        }
    }

    /// Слот освободился (закрыт попап, в том числе старый): очередь — по порядку, если частота
    /// ещё позволяет.
    func processQueue() {
        let pending = queue
        queue.removeAll()
        for id in pending {
            guard let popup = popups.first(where: { $0.id == id }) else { continue }
            show(popup, manual: false)
        }
    }
}
