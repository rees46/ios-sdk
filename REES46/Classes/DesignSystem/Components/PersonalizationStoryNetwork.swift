import Foundation
import Network
#if os(iOS)
import CoreTelephony
#endif

/// Медленная сеть, известная заранее, для видео-слайдов сторис (`slow_network_video`,
/// `player_behavior.md`): режим экономии трафика (`NWPath.isConstrained`, Low Data Mode) или
/// радиосеть 2G у сотовой сети (GPRS, EDGE, CDMA 1x). 3G — не медленная: на ней видео обычно
/// играет. На медленной сети видео-слайд с постером видео не грузит вовсе.
///
/// Монитор пути запускается при первом обращении; до первого пути сеть считается обычной:
/// ложное срабатывание отключило бы видео у всех.
final class PersonalizationStoryNetwork {

    static let shared = PersonalizationStoryNetwork()

    /// Медленная ли сеть сейчас; подменяется в тестах.
    static var isKnownSlow: () -> Bool = { shared.isSlow }

    /// Медленная ли сеть для видео-превью ленты (`avatar_video.md`): ещё и 3G, как
    /// `effectiveType: 3g` веба. Подменяется в тестах.
    static var isSlowForPreview: () -> Bool = { shared.isSlowForPreview }

    /// Сменился путь сети (на главной очереди): видео-превью ленты проверяют, можно ли играть.
    static let didChange = Notification.Name("PersonalizationStoryNetworkDidChange")

    /// Радиосети 2G (`CTRadioAccessTechnology…`).
    static let slowRadios: Set<String> = [
        "CTRadioAccessTechnologyGPRS",
        "CTRadioAccessTechnologyEdge",
        "CTRadioAccessTechnologyCDMA1x"
    ]

    /// Радиосети 2G и 3G (UMTS/HSPA, CDMA EV-DO): на них видео-превью ленты не играют.
    static let previewSlowRadios: Set<String> = slowRadios.union([
        "CTRadioAccessTechnologyWCDMA",
        "CTRadioAccessTechnologyHSDPA",
        "CTRadioAccessTechnologyHSUPA",
        "CTRadioAccessTechnologyCDMAEVDORev0",
        "CTRadioAccessTechnologyCDMAEVDORevA",
        "CTRadioAccessTechnologyCDMAEVDORevB",
        "CTRadioAccessTechnologyeHRPD"
    ])

    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var constrained = false
    private var cellularOnly = false

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self.constrained = path.isConstrained
            // Радиосеть важна, только когда данные идут через неё: на Wi-Fi 2G-сота не мешает.
            self.cellularOnly = path.usesInterfaceType(.cellular) && !path.usesInterfaceType(.wifi)
                && !path.usesInterfaceType(.wiredEthernet)
            self.lock.unlock()
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: Self.didChange, object: nil)
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.rees46.sdk.stories-network", qos: .utility))
    }

    var isSlow: Bool { isSlow(radios: Self.slowRadios) }

    var isSlowForPreview: Bool { isSlow(radios: Self.previewSlowRadios) }

    private func isSlow(radios: Set<String>) -> Bool {
        lock.lock()
        let constrained = constrained, cellular = cellularOnly
        lock.unlock()
        return Self.isSlow(constrained: constrained, cellular: cellular, radio: cellular ? Self.dataRadio() : nil, radios: radios)
    }

    /// Экономия трафика или медленная радиосеть (`radios`, по умолчанию 2G) сотовой сети, по
    /// которой идут данные.
    static func isSlow(constrained: Bool, cellular: Bool, radio: String?, radios: Set<String> = slowRadios) -> Bool {
        constrained || (cellular && radio.map(radios.contains) == true)
    }

    /// Радиосеть SIM-карты, через которую идут данные.
    private static func dataRadio() -> String? {
        #if os(iOS)
        let info = CTTelephonyNetworkInfo()
        let radios = info.serviceCurrentRadioAccessTechnology ?? [:]
        if let service = info.dataServiceIdentifier, let radio = radios[service] { return radio }
        return radios.values.first
        #else
        return nil
        #endif
    }
}

/// Наблюдение за стартом видео-слайда, как `watchVideoStart` веба: данные ролика не приходят
/// `dataWait` (3 с) — сдаться с `noData: true` (сеть не тянет, следующие видео — сразу постером);
/// данные идут, но ролик не готов играть за `maxWait` (10 с, тяжёлый ролик, mp4 без faststart) —
/// сдаться с `noData: false` (постер только у этого слайда). Ролик готов — `stop()`.
final class StoriesVideoStartWatch {

    static let dataWait: TimeInterval = 3
    static let maxWait: TimeInterval = 10

    /// Отложить `action` на `delay` секунд; возвращает отмену. Подменяется в тестах.
    typealias Schedule = (_ delay: TimeInterval, _ action: @escaping () -> Void) -> () -> Void

    static let mainQueue: Schedule = { delay, action in
        let work = DispatchWorkItem(block: action)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        return { work.cancel() }
    }

    private let schedule: Schedule
    private let onGiveUp: (_ noData: Bool) -> Void
    private var cancelData: (() -> Void)?
    private var cancelMax: (() -> Void)?
    private(set) var isWatching = false

    init(schedule: @escaping Schedule = StoriesVideoStartWatch.mainQueue, onGiveUp: @escaping (_ noData: Bool) -> Void) {
        self.schedule = schedule
        self.onGiveUp = onGiveUp
    }

    func start() {
        stop()
        isWatching = true
        cancelData = schedule(Self.dataWait) { [weak self] in self?.giveUp(noData: true) }
        cancelMax = schedule(Self.maxWait) { [weak self] in self?.giveUp(noData: false) }
    }

    /// Пришли данные ролика: отсчёт «без данных» — заново.
    func data() {
        guard isWatching else { return }
        cancelData?()
        cancelData = schedule(Self.dataWait) { [weak self] in self?.giveUp(noData: true) }
    }

    func stop() {
        isWatching = false
        cancelData?()
        cancelMax?()
        cancelData = nil
        cancelMax = nil
    }

    private func giveUp(noData: Bool) {
        guard isWatching else { return }
        stop()
        onGiveUp(noData)
    }
}
