import UIKit

/// Анимация появления элемента слайда (`text_block`, `button`, `poll`; `appearance.md`,
/// `stories-appearance` веба): из начального состояния в обычное, кривая ease-out, непрозрачность
/// 0 → 1. До старта элемент невидим.
public struct PersonalizationStoryAnimation: Equatable {

    public enum Kind: String, CaseIterable {
        case fade
        case slideUp = "slide_up"
        case slideDown = "slide_down"
        case slideLeft = "slide_left"
        case slideRight = "slide_right"
        case zoom
    }

    public let kind: Kind
    /// Задержка от начала показа слайда, секунды (0–10).
    public let delay: TimeInterval
    /// Длительность, секунды (0.1–3).
    public let duration: TimeInterval

    /// Границы контракта, мс.
    static let delayRange: ClosedRange<Double> = 0...10_000
    static let durationRange: ClosedRange<Double> = 100...3000
    static let defaultDuration: Double = 500
    /// Сдвиг `slide_*` и начальный масштаб `zoom`.
    static let shift: CGFloat = 32
    static let zoomScale: CGFloat = 0.8

    public init(kind: Kind, delay: TimeInterval = 0, duration: TimeInterval = 0.5) {
        self.kind = kind
        self.delay = delay
        self.duration = duration
    }

    /// Анимация элемента ленты v3, как `animationOf` веба: неизвестный `animation` или нет его —
    /// `nil` (элемент виден сразу); задержка и длительность — мс, зажатые в границы контракта.
    init?(json: [String: Any]) {
        guard let raw = StoriesJSON.string(json["animation"]), let kind = Kind(rawValue: raw) else { return nil }
        func clamp(_ value: Any?, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            guard let number = StoriesJSON.number(value), number.isFinite else { return fallback }
            return min(max(number.rounded(), range.lowerBound), range.upperBound)
        }
        self.init(
            kind: kind,
            delay: clamp(json["animation_delay"], Self.delayRange, 0) / 1000,
            duration: clamp(json["animation_duration"], Self.durationRange, Self.defaultDuration) / 1000
        )
    }

    /// Начальное положение: сдвиг на 32 или масштаб 0.8.
    var initialTransform: CGAffineTransform {
        switch kind {
        case .fade: return .identity
        case .slideUp: return CGAffineTransform(translationX: 0, y: Self.shift)
        case .slideDown: return CGAffineTransform(translationX: 0, y: -Self.shift)
        case .slideLeft: return CGAffineTransform(translationX: Self.shift, y: 0)
        case .slideRight: return CGAffineTransform(translationX: -Self.shift, y: 0)
        case .zoom: return CGAffineTransform(scaleX: Self.zoomScale, y: Self.zoomScale)
        }
    }
}

/// Цвета и значения оформления слайда ленты v3 (`appearance.md`, «Границы значений»).
enum PersonalizationStoryAppearance {

    static let opacityRange: ClosedRange<Double> = 0...100
    static let buttonRadiusRange: ClosedRange<Double> = 0...28
    static let buttonBorderRange: ClosedRange<Double> = 0...4
    /// Скругление кнопки темы, когда `border_radius` нет.
    static let themeButtonRadius: CGFloat = 8

    /// Hex `#RGB` / `#RRGGBB`, как `COLOR_FORMAT` веба; прочее — `nil`.
    static func hex(_ value: Any?) -> UIColor? {
        guard let text = StoriesJSON.string(value), text.hasPrefix("#"), [4, 7].contains(text.count) else { return nil }
        return PersonalizationStoryColors.parse(text)
    }

    /// Затемнение слайда (`overlay`): цвет (не hex — чёрный) с непрозрачностью `opacity / 100`;
    /// без слоя или с прозрачностью 0 — `nil`.
    static func overlay(_ value: Any?) -> UIColor? {
        guard let overlay = StoriesJSON.object(value), let raw = StoriesJSON.number(overlay["opacity"]), raw.isFinite else { return nil }
        let opacity = min(max(raw.rounded(), opacityRange.lowerBound), opacityRange.upperBound)
        guard opacity > 0 else { return nil }
        return (hex(overlay["color"]) ?? .black).withAlphaComponent(CGFloat(opacity / 100))
    }

    /// Число в границах `range`; нет или не число — `nil`.
    static func clamped(_ value: Any?, _ range: ClosedRange<Double>) -> CGFloat? {
        guard let number = StoriesJSON.number(value), number.isFinite else { return nil }
        return CGFloat(min(max(number.rounded(), range.lowerBound), range.upperBound))
    }
}

/// Карточка, чью непрозрачность до старта появления ведёт анимация, а не своё состояние (отправка
/// ответа): карточки опроса и виджета.
protocol StoryAppearancePending: AnyObject {
    var isAppearancePending: Bool { get set }
}

/// Появление элементов одного показа слайда. Отсчёт задержек идёт, пока слайд играет (`resume`:
/// медиа готово, нет паузы), и стоит на паузе вместе с начатыми анимациями (`pause`). При
/// «Уменьшении движения» элементы видны сразу.
final class PersonalizationStoryAppearanceAnimator {

    /// Включено «Уменьшение движения»; подменяется в тестах.
    static var reducesMotion: () -> Bool = { UIAccessibility.isReduceMotionEnabled }

    private final class Entry {
        let view: UIView
        let animation: PersonalizationStoryAnimation
        var animator: UIViewPropertyAnimator?
        var cancelDelay: (() -> Void)?

        init(view: UIView, animation: PersonalizationStoryAnimation) {
            self.view = view
            self.animation = animation
        }
    }

    private let schedule: StoriesVideoStartWatch.Schedule
    private let now: () -> TimeInterval
    private var entries: [Entry] = []
    /// Сколько слайд уже играл до текущего хода.
    private var played: TimeInterval = 0
    private var runningSince: TimeInterval?

    init(
        schedule: @escaping StoriesVideoStartWatch.Schedule = StoriesVideoStartWatch.mainQueue,
        now: @escaping () -> TimeInterval = CACurrentMediaTime
    ) {
        self.schedule = schedule
        self.now = now
    }

    var isEmpty: Bool { entries.isEmpty }

    /// Анимация элемента, когда она началась.
    func animator(of view: UIView) -> UIViewPropertyAnimator? {
        entries.first { $0.view === view }?.animator
    }
    var isRunning: Bool { runningSince != nil }

    /// Элемент появится по `animation`; без неё или при Reduce Motion он виден сразу.
    func add(_ view: UIView, _ animation: PersonalizationStoryAnimation?) {
        guard let animation, !Self.reducesMotion() else { return }
        let entry = Entry(view: view, animation: animation)
        entries.append(entry)
        hide(entry)
        if let since = runningSince { wait(entry, played: played + now() - since) }
    }

    /// Слайд играет: задержки идут, начатые анимации продолжаются.
    func resume() {
        guard runningSince == nil, !entries.isEmpty else { return }
        runningSince = now()
        for entry in entries {
            if let animator = entry.animator {
                if animator.state == .active, !animator.isRunning { animator.startAnimation() }
                continue
            }
            wait(entry, played: played)
        }
    }

    /// Отложить старт элемента до конца его задержки: слайд уже играл `played`.
    private func wait(_ entry: Entry, played: TimeInterval) {
        entry.cancelDelay = schedule(max(0, entry.animation.delay - played)) { [weak self, weak entry] in
            guard let entry else { return }
            self?.start(entry)
        }
    }

    /// Слайд на паузе: отсчёт и анимации стоят.
    func pause() {
        guard let since = runningSince else { return }
        played += now() - since
        runningSince = nil
        for entry in entries {
            entry.cancelDelay?()
            entry.cancelDelay = nil
            if let animator = entry.animator, animator.isRunning { animator.pauseAnimation() }
        }
    }

    /// Показ слайда заново: всё с начала, элементы снова невидимы.
    func reset() {
        let running = isRunning
        stop()
        entries.forEach(hide)
        if running { resume() }
    }

    /// Слайд ушёл: отсчёт и анимации сняты.
    func stop() {
        runningSince = nil
        played = 0
        for entry in entries {
            entry.cancelDelay?()
            entry.cancelDelay = nil
            if let animator = entry.animator, animator.state == .active {
                animator.stopAnimation(true)
            }
            entry.animator = nil
        }
    }

    private func hide(_ entry: Entry) {
        (entry.view as? StoryAppearancePending)?.isAppearancePending = true
        entry.view.alpha = 0
        entry.view.transform = entry.animation.initialTransform
    }

    private func start(_ entry: Entry) {
        entry.cancelDelay = nil
        guard entry.animator == nil, isRunning else { return }
        let view = entry.view
        (view as? StoryAppearancePending)?.isAppearancePending = false
        let animator = UIViewPropertyAnimator(duration: entry.animation.duration, curve: .easeOut) {
            view.alpha = 1
            view.transform = .identity
        }
        entry.animator = animator
        animator.startAnimation()
    }
}
