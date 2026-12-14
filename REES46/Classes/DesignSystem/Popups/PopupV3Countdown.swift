import UIKit

// Обратный отсчёт `countdown` попапа v3 (DEV-4873) — как фрагмент сайта (`elements/countdown.rb` и
// `COUNTDOWN` рантайма компилятора дизайна).
//
// Конец — только `style.countdownEndsAt` (ISO 8601 UTC, его пересчитывает API v3 на каждый ответ);
// сырое `countdownEndAt` редактора не разбирается. Время — от системных часов, как на сайте.
// Значение обновляется раз в секунду; таймер стоит, пока приложение в фоне и после закрытия
// попапа, при возврате значение считается заново. `countdownCloseOnEnd` (по умолчанию да) — в
// момент окончания попап закрывается с `close`, а закончившийся до показа попап не показывается;
// без флага остаются нули. Без конца отсчёта — `--:--:--`.

/// Что рисует отсчёт: конец, формат, подписи и шаблон.
struct PopupV3CountdownSpec {

    enum Format: String { case dhms, dhm, hms, ms }

    struct Labels: Equatable {
        var day: String?
        var hour: String?
        var minute: String?
        var second: String?
    }

    static let placeholder = "campaign_end"
    static let noEnd = "--:--:--"

    let endsAt: Date?
    let format: Format
    let closeOnEnd: Bool
    let showLabels: Bool
    let labels: Labels
    /// Шаблон текста со статическими переменными; `{{campaign_end}}` и витринные — при показе.
    let template: String
    let text: PopupV3TextSpec
    private let element: PopupV3Element
    private let runtime: [String: String]

    init(_ element: PopupV3Element, runtime: [String: String] = [:]) {
        self.element = element
        self.runtime = runtime
        endsAt = Self.date(element.style["countdownEndsAt"])
        format = element.string("countdownFormat").flatMap(Format.init(rawValue:)) ?? .dhms
        closeOnEnd = element.bool("countdownCloseOnEnd") != false
        showLabels = element.bool("countdownShowLabels") == true
        labels = Labels(
            day: element.string("countdownLabelDay"), hour: element.string("countdownLabelHour"),
            minute: element.string("countdownLabelMinute"), second: element.string("countdownLabelSecond")
        )
        template = element.string("message") ?? "{{\(Self.placeholder)}}"
        text = PopupV3TextSpec(element, runtime: runtime)
    }

    /// ISO 8601 с долями секунды или без; прочее — нет конца.
    static func date(_ value: Any?) -> Date? {
        guard let raw = (value as? String)?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        let precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = precise.date(from: raw) { return date }
        return ISO8601DateFormatter().date(from: raw)
    }

    /// Закончился к `now`.
    func isOver(at now: Date) -> Bool {
        guard let endsAt else { return false }
        return now >= endsAt
    }

    /// Оставшиеся целые секунды; без конца — `nil`.
    func remaining(at now: Date) -> Int? {
        endsAt.map { Int(max(0, ($0.timeIntervalSince(now) * 1000).rounded(.down) / 1000).rounded(.down)) }
    }

    /// Время как `formatCountdown` сайта: без подписей — части с ведущим нулём через `:`, часы в
    /// `hms` и минуты в `ms` — в остатке от старшей единицы; с подписями — без нулей, «число подпись»
    /// через пробел, пустая подпись — только число.
    static func format(_ total: Int, _ format: Format, showLabels: Bool, labels: Labels) -> String {
        let days = total / 86400, hours = (total % 86400) / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        if showLabels {
            func part(_ value: Int, _ label: String?) -> String { label.map { "\(value) \($0)" } ?? String(value) }
            let parts: [String]
            switch format {
            case .ms: parts = [part(minutes, labels.minute), part(seconds, labels.second)]
            case .hms: parts = [part(hours, labels.hour), part(minutes, labels.minute), part(seconds, labels.second)]
            case .dhm: parts = [part(days, labels.day), part(hours, labels.hour), part(minutes, labels.minute)]
            case .dhms: parts = [part(days, labels.day), part(hours, labels.hour), part(minutes, labels.minute), part(seconds, labels.second)]
            }
            return parts.joined(separator: " ")
        }
        func pad(_ value: Int) -> String { value < 10 ? "0\(value)" : String(value) }
        switch format {
        case .ms: return [minutes, seconds].map(pad).joined(separator: ":")
        case .hms: return [hours, minutes, seconds].map(pad).joined(separator: ":")
        case .dhm: return [days, hours, minutes].map(pad).joined(separator: ":")
        case .dhms: return [days, hours, minutes, seconds].map(pad).joined(separator: ":")
        }
    }

    /// Оставшееся время к `now`.
    func time(at now: Date) -> String {
        remaining(at: now).map { Self.format($0, format, showLabels: showLabels, labels: labels) } ?? Self.noEnd
    }

    /// Текст к `now`: `{{campaign_end}}` → время, остальные переменные — как у текста; без
    /// плейсхолдера время дописывается через пробел (если конец есть). Шаблон — всегда текст.
    func message(at now: Date) -> String {
        let time = self.time(at: now)
        let marker = "\u{0}"
        let marked = template.replacingOccurrences(of: #"\{\{\s*campaign_end\s*\}\}"#, with: marker, options: .regularExpression)
        var result = element.substitute(marked, runtime: runtime).replacingOccurrences(of: marker, with: time)
        if marked == template && endsAt != nil { result += " " + time }
        return result
    }

    /// Секунды до следующей смены значения (до границы целой секунды остатка).
    func nextTick(at now: Date) -> TimeInterval {
        guard let endsAt else { return 1 }
        let left = endsAt.timeIntervalSince(now)
        guard left > 0 else { return 1 }
        let fraction = left - left.rounded(.down)
        return fraction > 0.001 ? fraction : 1
    }
}

/// Вью отсчёта: текст по стилям элемента `text`, тик раз в секунду.
final class PopupV3CountdownView: PopupV3BoxView {

    let spec: PopupV3CountdownSpec
    let label = PopupV3Label()
    private weak var context: PopupV3RenderContext?
    private let clock: PopupsV3Clock
    private var timer: PopupsV3Timer?
    private var wasInWindow = false
    private var inBackground = false
    /// Отсчёт кончился и больше не идёт.
    private(set) var finished = false

    static func make(_ element: PopupV3Element, context: PopupV3RenderContext) -> UIView? {
        let view = PopupV3CountdownView(element: element, context: context)
        PopupV3Elements.attachLink(element.link(runtime: context.runtime), to: view, context: context)
        return view
    }

    init(element: PopupV3Element, context: PopupV3RenderContext) {
        spec = PopupV3CountdownSpec(element, runtime: context.runtime)
        self.context = context
        clock = context.clock
        super.init(box: element.box)
        label.accessibilityTraits.insert(.updatesFrequently)
        fill(with: label)
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(foreground), name: UIApplication.willEnterForegroundNotification, object: nil)
        tick()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    /// Идёт ли таймер.
    var isTicking: Bool { timer != nil }

    /// Перерисовать к нынешнему времени и поставить следующий тик; конец — закрыть или оставить нули.
    func tick() {
        timer?.cancel()
        timer = nil
        let now = clock.now
        if spec.isOver(at: now) && spec.closeOnEnd {
            paint(now)
            finish()
            context?.actions?.close()
            return
        }
        paint(now)
        if spec.isOver(at: now) {
            finish()
            return
        }
        guard spec.endsAt != nil, !inBackground, !(wasInWindow && window == nil) else { return }
        timer = clock.schedule(after: spec.nextTick(at: now)) { [weak self] in
            guard let self, self.timer != nil else { return }
            self.timer = nil
            self.tick()
        }
    }

    private func finish() {
        finished = true
        timer?.cancel()
        timer = nil
    }

    private func paint(_ now: Date) {
        let message = spec.message(at: now)
        label.attributedText = PopupV3Fonts.attributed(
            PopupV3Markup.spans(message), size: spec.text.fontSize, weight: spec.text.fontWeight, family: box.fontFamily,
            color: box.textColor, lineHeight: box.lineHeight, letterSpacing: box.letterSpacing,
            align: PopupV3Fonts.alignment(spec.text.align)
        )
        label.accessibilityLabel = PopupV3Markup.plain(message)
    }

    @objc func background() {
        inBackground = true
        timer?.cancel()
        timer = nil
    }

    @objc func foreground() {
        inBackground = false
        guard !finished else { return }
        tick()
    }

    /// Попап закрыт — отсчёт встаёт; снова на экране — считается заново.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            let back = wasInWindow
            wasInWindow = true
            if back, !finished { tick() }
        } else if wasInWindow {
            timer?.cancel()
            timer = nil
        }
    }
}

extension PopupV3Design {
    /// Отсчёт с `countdownCloseOnEnd` закончился к `now`: попап не показывается.
    func countdownEnded(at now: Date) -> Bool {
        elements.contains { element in
            guard element.type == "countdown" else { return false }
            let spec = PopupV3CountdownSpec(element)
            return spec.closeOnEnd && spec.isOver(at: now)
        }
    }
}
