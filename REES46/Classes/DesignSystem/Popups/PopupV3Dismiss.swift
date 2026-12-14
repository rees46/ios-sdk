import UIKit

// Закрытие боттомшита и тоста (DEV-4871): свайп к краю с порогом и автоскрытие тоста с паузой.
// Правила — как у фрагмента сайта (`DISMISS` рантайма компилятора дизайна).

/// Порог свайп-закрытия: смещение больше min(80, четверть высоты рамки) или быстрый свайп — больше
/// 30 и быстрее 0,5 pt/мс в среднем от начала жеста.
enum PopupV3Swipe {

    static let maxDistance: CGFloat = 80
    static let heightShare: CGFloat = 0.25
    static let fastDistance: CGFloat = 30
    /// pt/мс.
    static let fastSpeed: CGFloat = 0.5

    /// `shift` — смещение к краю закрытия, `elapsed` — секунды от начала жеста.
    static func closes(shift: CGFloat, height: CGFloat, elapsed: TimeInterval) -> Bool {
        let milliseconds = max(1, CGFloat(elapsed * 1000))
        let fast = shift > fastDistance && shift / milliseconds > fastSpeed
        let limit = height > 0 ? min(maxDistance, height * heightShare) : maxDistance
        return shift > limit || fast
    }
}

/// Автоскрытие тоста: через `seconds` закрывает; пока палец на тосте или фокус в его поле — пауза,
/// потом идёт оставшееся время. 0 — не скрывает.
final class PopupV3AutoHide {

    let seconds: TimeInterval
    private let clock: PopupsV3Clock
    private let fire: () -> Void
    private var left: TimeInterval
    private var startedAt: Date?
    private var timer: PopupsV3Timer?
    private var active = false

    /// Палец на тосте.
    var held = false {
        didSet { update() }
    }
    /// Фокус в поле тоста.
    var focused = false {
        didSet { update() }
    }

    init(seconds: TimeInterval, clock: PopupsV3Clock, fire: @escaping () -> Void) {
        self.seconds = seconds
        self.clock = clock
        self.fire = fire
        self.left = seconds
    }

    /// Отсчёт идёт.
    var isRunning: Bool { timer != nil }

    /// Сколько осталось, с.
    var remaining: TimeInterval {
        guard let startedAt else { return left }
        return max(0, left - clock.now.timeIntervalSince(startedAt))
    }

    func start() {
        guard seconds > 0, !active else { return }
        active = true
        update()
    }

    func stop() {
        active = false
        pause()
    }

    private func update() {
        if active && !held && !focused { run() } else { pause() }
    }

    private func run() {
        guard timer == nil else { return }
        startedAt = clock.now
        timer = clock.schedule(after: left) { [weak self] in
            guard let self, self.timer != nil else { return }
            self.timer = nil
            self.startedAt = nil
            self.active = false
            self.left = 0
            self.fire()
        }
    }

    private func pause() {
        guard let timer else { return }
        timer.cancel()
        self.timer = nil
        left = remaining
        startedAt = nil
    }
}
