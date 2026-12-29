import UIKit

// Колесо фортуны `wheel` попапа v3 (DEV-4955; контракт «Колесо фортуны» и «In-app → Колесо
// фортуны»). Сектор и приз выбирает сервер (`POST …/popups/:id/wheel_spins`), приложение только
// крутит колесо к `sector_index` и показывает результат. Порядок — как у скрипта сайта
// (`design_compiler/runtime.rb`, WHEEL):
//
//   нажатие   — кнопка заблокирована, колесо медленно крутится (оборот за 0,9 с);
//   ответ     — 6 оборотов и центр сектора `sector_index` под указателем за `wheelSpinDurationMs`
//               с замедлением, затем результат; `repeat` — сразу на сектор; `sector_index: null` —
//               колесо стоит, только результат;
//   10 с      — без ответа текст ошибки, кнопка активна; ответ, пришедший до нового нажатия,
//               принимается без анимации, ответ на прежнее нажатие после нового — отбрасывается;
//   результат — `wheelResultTemplate` (`prize` непустой) или `wheelLoseTemplate`, `{{wheel_prize}}`
//               как текст, у `promo` ещё `{{promo_code}}` во всём попапе; кнопка остаётся
//               заблокированной; затем событие `prize`;
//   ошибки    — 409 `no_prizes` «Призы закончились», прочие — общий текст, кнопка активна.
//
// «Сначала форма» (`wheelRequireForm`, DEV-4972): пока в этом показе не ушло событие `submit` /
// `subscribe`, колесо не крутится и просит заполнить форму; попытка ждёт ответа на событие формы не
// дольше 3 с (`FORM_WAIT_TIMEOUT` JS SDK), упавшее событие её не держит. На 409 `form_required` —
// общий текст ошибки, отметка «форма отправлена» остаётся, кнопку можно нажать снова.

/// Сектор колеса: только то, что сервер отдаёт в дизайне (без весов, лимитов и призов).
struct PopupV3WheelSector: Equatable {
    enum Prize: String { case promo, text, none }

    let id: String
    let label: String
    let color: CSSColor
    let prizeType: Prize
}

/// Что рисует колесо (умолчания — `Wheel::DEFAULTS` компилятора).
struct PopupV3WheelSpec {

    /// Секторов не больше (`WHEEL_SECTORS_LIMIT`) и не меньше (`MIN_SECTORS` компилятора).
    static let sectorsLimit = 12
    static let minSectors = 2
    /// Полных оборотов до выпавшего сектора.
    static let turns = 6

    let sectors: [PopupV3WheelSector]
    /// Сторона колеса, 120–560.
    let size: Double
    let borderColor: CSSColor
    let pointerColor: CSSColor
    let buttonText: String
    let button: PopupV3ButtonStyle
    /// Вращение к сектору, не меньше 1 с.
    let duration: TimeInterval
    /// Шаблоны со статическими переменными; `{{wheel_prize}}` и витринные — при результате.
    let resultTemplate: String
    let loseTemplate: String
    let requireForm: Bool
    /// Ошибка попытки, «Призы закончились» и подсказка «Сначала форма».
    let errorText: String
    let noPrizesText: String
    let formFirstText: String
    private let element: PopupV3Element

    init(_ element: PopupV3Element, texts: PopupV3Texts, runtime: [String: String] = [:]) {
        self.element = element
        sectors = Self.sectors(element.style["wheelSectors"])
        size = max(120, min(560, element.num("wheelSize", 280)))
        borderColor = element.color("wheelBorderColor", .white)
        pointerColor = element.color("wheelPointerColor", CSSColor(red: 0x11, green: 0x18, blue: 0x27, alpha: 255))
        buttonText = element.text("wheelButtonText", runtime: runtime) ?? texts.spin
        button = PopupV3ButtonStyle(
            background: element.color("buttonBgColor", CSSColor(red: 0x11, green: 0x18, blue: 0x27, alpha: 255)),
            textColor: element.color("buttonTextColor", .white),
            fontSize: element.num("buttonFontSize", 14),
            radius: element.num("buttonRadius", 10),
            paddingX: element.num("buttonPaddingX", 18),
            paddingY: element.num("buttonPaddingY", 10)
        )
        duration = max(1000, element.num("wheelSpinDurationMs", 4000)) / 1000
        resultTemplate = element.string("wheelResultTemplate") ?? "{{wheel_prize}}"
        loseTemplate = element.string("wheelLoseTemplate") ?? ""
        requireForm = element.bool("wheelRequireForm") == true
        errorText = texts.wheelError
        noPrizesText = texts.wheelNoPrizes
        formFirstText = texts.wheelFormFirst
    }

    /// Секторы как `Wheel#normalized_sectors` компилятора: объекты, не больше 12, по часовой стрелке
    /// от указателя сверху; меньше двух — добиваются пустыми серыми (по `sector_index` сервера они
    /// не выпадут).
    static func sectors(_ raw: Any?) -> [PopupV3WheelSector] {
        var list = (raw as? [Any] ?? []).compactMap { $0 as? [String: Any] }.prefix(sectorsLimit).enumerated().map { index, sector in
            PopupV3WheelSector(
                id: PopupV3Value.string(sector["id"])?.trimmingCharacters(in: .whitespaces).nonEmpty ?? "sector-\(index)",
                label: PopupV3Value.string(sector["label"]) ?? "",
                color: CSSColor.parse(sector["color"]) ?? CSSColor(red: 0xf9, green: 0x73, blue: 0x16, alpha: 255),
                prizeType: (sector["prizeType"] as? String).flatMap(PopupV3WheelSector.Prize.init(rawValue:)) ?? .text
            )
        }
        var index = 0
        while list.count < minSectors {
            list.append(PopupV3WheelSector(id: "empty-\(index)", label: "", color: CSSColor(red: 0xe5, green: 0xe7, blue: 0xeb, alpha: 255), prizeType: .none))
            index += 1
        }
        return list
    }

    /// Поворот диска (градусы по часовой), при котором сектор `index` стоит центром под указателем.
    static func angle(index: Int, count: Int) -> Double {
        let step = 360 / Double(max(1, count))
        return 360 - (Double(index) * step + step / 2)
    }

    /// Конечный поворот анимации: от текущего — ещё 6 оборотов и центр сектора.
    static func target(from current: Double, index: Int, count: Int) -> Double {
        (current / 360).rounded(.down) * 360 + 360 * Double(turns) + angle(index: index, count: count)
    }

    /// Серверный приз — текст, даже если в нём есть знаки разметки.
    func spans(_ template: String, prize: String, runtime: [String: String], isPromo: Bool = false) -> [PopupV3Span] {
        var others = runtime
        others.removeValue(forKey: "wheel_prize")
        var values = ["wheel_prize": prize]
        if isPromo {
            others.removeValue(forKey: "promo_code")
            values["promo_code"] = prize
        }
        let resolved = element.substitute(template, runtime: others)
        var spans = PopupV3Markup.spans(resolved).map { span in
            var span = span
            span.text = PopupV3Variables.apply(span.text, statics: [:], runtime: values)
            return span
        }
        guard isPromo, !prize.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !values.keys.contains(where: { PopupV3Variables.contains($0, in: resolved) }) else { return spans }
        let text = spans.map(\.text).joined()
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [PopupV3Span(text: prize)] }
        let code = NSRegularExpression.escapedPattern(for: prize)
        // SAVE-20 и SAVE_20 — другие коды. Точка в конце фразы не продолжает код.
        let wholeCode = #"(?<![\p{L}\p{M}\p{N}][_.+-]?)"# + code + #"(?![_.+-]?[\p{L}\p{M}\p{N}])"#
        if text.range(of: wholeCode, options: .regularExpression) == nil {
            spans.append(PopupV3Span(text: (text.hasSuffix("\n") ? "" : "\n") + prize))
        }
        return spans
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

/// Ответ `wheel_spins`: `payload` успешного ответа.
struct PopupV3WheelSpin: Equatable {
    let sectorId: String?
    /// `nil` — сектора прошлой попытки нет в колесе (перепубликация).
    let sectorIndex: Int?
    let prizeType: String?
    /// Код (`promo`), текст приза (`text`) или пусто (`none`).
    let prize: String
    let isRepeat: Bool

    init(sectorId: String? = nil, sectorIndex: Int?, prizeType: String? = "text", prize: String, isRepeat: Bool = false) {
        self.sectorId = sectorId
        self.sectorIndex = sectorIndex
        self.prizeType = prizeType
        self.prize = prize
        self.isRepeat = isRepeat
    }

    init(payload: [String: Any]) {
        sectorId = PopupV3Value.string(payload["sector_id"])
        sectorIndex = Self.index(payload["sector_index"])
        prizeType = payload["prize_type"] as? String
        prize = PopupV3Value.string(payload["prize"]) ?? ""
        isRepeat = payload["repeat"] as? Bool == true
    }

    /// Целое число или его запись; `null`, пусто, дробь — `nil`.
    private static func index(_ value: Any?) -> Int? {
        guard let number = PopupV3Value.number(value), number.rounded() == number, abs(number) < 1_000_000 else { return nil }
        if let text = value as? String, text.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        return Int(number)
    }

    var isPromo: Bool { prizeType == "promo" }
}

/// Почему попытка не удалась.
enum PopupV3WheelFailure: String {
    /// 409: призы закончились.
    case noPrizes = "no_prizes"
    /// 409: «Сначала форма», а событие формы до сервера не дошло (DEV-4972).
    case formRequired = "form_required"
    /// 429, 404, 400, сеть, неожиданный ответ.
    case error
}

enum PopupV3WheelAnswer: Equatable {
    case spin(PopupV3WheelSpin)
    case failure(PopupV3WheelFailure)
}

/// Состояние одного колеса показанного попапа. Фазы: `idle` → `waiting` (кнопка заблокирована,
/// колесо медленно крутится) → `spinning` (к сектору за `duration`) → `done` (результат, кнопка
/// заблокирована). Ошибка — снова `idle`; 10 с без ответа — `late`: текст ошибки, кнопка активна,
/// ответ до нового нажатия принимается без анимации.
final class PopupV3WheelController {

    /// Без ответа сервера столько — текст ошибки, кнопку можно нажать снова.
    static let timeout: TimeInterval = 10

    enum Phase: Equatable { case idle, waiting, spinning, late, done }

    struct Message: Equatable {
        enum Kind: Equatable { case result, error, locked }
        let kind: Kind
        /// Текст ошибки или подсказки; у результата — шаблон (`{{wheel_prize}}` подставляет вью).
        let text: String
    }

    /// Куда встаёт колесо: `index` `nil` — не двигается; `animate` — вращение за `duration`.
    struct Landing: Equatable {
        let index: Int?
        let animate: Bool
    }

    enum Press: Equatable { case spinning, locked, busy }

    struct State: Equatable {
        var phase: Phase = .idle
        /// Номер нажатия: ответ на прежнее отбрасывается.
        var request = 0
        var message: Message?
        var landing: Landing?
        /// Выигрыш (`""` — проигрыш) после результата.
        var prize: String?
        var isPromo = false
    }

    let spec: PopupV3WheelSpec
    private(set) var state = State() {
        didSet { if state != oldValue { listeners.forEach { $0(state) } } }
    }
    private let clock: PopupsV3Clock
    private let spin: (@escaping (PopupV3WheelAnswer) -> Void) -> Void
    private let formSubmitted: () -> Bool
    private let onPrize: (_ prize: String, _ answer: PopupV3WheelSpin) -> Void
    private var listeners: [(State) -> Void] = []
    private var waitTimer: PopupsV3Timer?
    private var finishTimer: PopupsV3Timer?
    private(set) var isDisposed = false

    init(
        spec: PopupV3WheelSpec,
        clock: PopupsV3Clock,
        spin: @escaping (@escaping (PopupV3WheelAnswer) -> Void) -> Void,
        formSubmitted: @escaping () -> Bool = { true },
        onPrize: @escaping (_ prize: String, _ answer: PopupV3WheelSpin) -> Void = { _, _ in }
    ) {
        self.spec = spec
        self.clock = clock
        self.spin = spin
        self.formSubmitted = formSubmitted
        self.onPrize = onPrize
    }

    /// Слушатель состояния (вью); зовётся на каждое изменение.
    func observe(_ listener: @escaping (State) -> Void) {
        listeners.append(listener)
    }

    /// Нажатие «Крутить». `animate: false` («Уменьшить движение») — колесо встаёт на сектор сразу.
    @discardableResult
    func press(animate: Bool = true) -> Press {
        guard !isDisposed, state.phase == .idle || state.phase == .late else { return .busy }
        if spec.requireForm, !formSubmitted() {
            state.message = Message(kind: .locked, text: spec.formFirstText)
            return .locked
        }
        let request = state.request + 1
        state = State(phase: .waiting, request: request, message: nil, landing: nil, prize: nil)
        waitTimer?.cancel()
        waitTimer = clock.schedule(after: Self.timeout) { [weak self] in
            guard let self else { return }
            self.waitTimer = nil
            guard !self.isDisposed, request == self.state.request, self.state.phase == .waiting else { return }
            PopupsV3Log.log("wheel spin: no answer in 10 s")
            var next = self.state
            next.phase = .late
            next.message = Message(kind: .error, text: self.spec.errorText)
            self.state = next
        }
        spin { [weak self] answer in
            self?.answered(request, answer, animate: animate)
        }
        return .spinning
    }

    private func answered(_ request: Int, _ answer: PopupV3WheelAnswer, animate: Bool) {
        guard !isDisposed, request == state.request else { return }
        switch answer {
        case .failure(let reason):
            // После таймаута ошибка уже показана: поздняя ошибка ничего не меняет.
            guard state.phase == .waiting else { return }
            waitTimer?.cancel()
            waitTimer = nil
            PopupsV3Log.log("wheel spin failed: \(reason.rawValue)")
            // form_required (DEV-4972): событие формы ещё не дошло до сервера — общий текст, кнопка
            // активна, отметка «форма отправлена» остаётся.
            var next = state
            next.phase = .idle
            next.message = Message(kind: .error, text: reason == .noPrizes ? spec.noPrizesText : spec.errorText)
            state = next
        case .spin(let data):
            guard state.phase == .waiting || state.phase == .late else { return }
            waitTimer?.cancel()
            waitTimer = nil
            let prize = data.isPromo ? Self.sanitize(data.prize) : data.prize
            let known = data.sectorIndex.flatMap { (0..<spec.sectors.count).contains($0) ? $0 : nil }
            let spins = known != nil && animate && !data.isRepeat && state.phase == .waiting
            var next = state
            next.phase = spins ? .spinning : state.phase
            next.message = nil
            next.landing = Landing(index: known, animate: spins)
            state = next
            if spins {
                finishTimer = clock.schedule(after: spec.duration + 0.05) { [weak self] in
                    self?.finish(prize, data)
                }
            } else {
                finish(prize, data)
            }
        }
    }

    private func finish(_ prize: String, _ data: PopupV3WheelSpin) {
        finishTimer = nil
        guard !isDisposed else { return }
        let template = prize.isEmpty ? spec.loseTemplate : spec.resultTemplate
        // Сначала переменные попапа (шаблон результата видит `{{promo_code}}`) и событие `prize`.
        onPrize(prize, data)
        var next = state
        next.phase = .done
        next.message = Message(kind: .result, text: template)
        next.prize = prize
        next.isPromo = data.isPromo && !prize.isEmpty
        state = next
    }

    /// Попап закрыт: таймеры снимаются, поздний ответ ничего не делает.
    func dispose() {
        isDisposed = true
        waitTimer?.cancel()
        finishTimer?.cancel()
        waitTimer = nil
        finishTimer = nil
        listeners.removeAll()
    }

    /// Промокод — витринная переменная: без `<`, `>`, `"`, `'`, `&` (`sanitizeVar` JS SDK).
    static func sanitize(_ value: String) -> String {
        value.filter { !"<>\"'&".contains($0) }
    }
}

/// Колёса одного показа попапа: попытка на сервере после события формы этого показа, отметка
/// «форма отправлена» и колёса элементов (одно на элемент). Создаёт движок, закрытие попапа снимает.
/// Все методы — на главном потоке.
final class PopupV3WheelSession {

    /// Попытка ждёт ответа на событие формы не дольше (`FORM_WAIT_TIMEOUT` JS SDK).
    static let formWait: TimeInterval = 3

    let clock: PopupsV3Clock
    private let request: (_ elementId: String, _ completion: @escaping (PopupV3WheelAnswer) -> Void) -> Void
    /// В этом показе ушло событие `submit` / `subscribe` (форма, подписка, опрос). На 409
    /// `form_required` не сбрасывается.
    private(set) var formSubmitted = false
    /// Последнее событие формы ждёт ответа.
    private var formInFlight: Int?
    private var formSequence = 0
    private var waiters: [() -> Void] = []
    private var controllers: [String: PopupV3WheelController] = [:]
    private(set) var isDisposed = false

    init(clock: PopupsV3Clock, request: @escaping (_ elementId: String, _ completion: @escaping (PopupV3WheelAnswer) -> Void) -> Void) {
        self.clock = clock
        self.request = request
    }

    /// Событие попапа уходит на сервер. У `submit` / `subscribe` — отметка формы и замыкание «ответ
    /// пришёл» (успех или нет) для запроса; у прочих — `nil`.
    func formEvent(_ name: String) -> (() -> Void)? {
        guard name == "submit" || name == "subscribe" else { return nil }
        formSubmitted = true
        formSequence += 1
        let sequence = formSequence
        formInFlight = sequence
        return { [weak self] in
            guard let self, self.formInFlight == sequence else { return }
            self.formInFlight = nil
            let ready = self.waiters
            self.waiters = []
            ready.forEach { $0() }
        }
    }

    /// Попытка колеса `elementId`: после ответа на последнее событие формы, но не дольше 3 с.
    func spin(_ elementId: String, completion: @escaping (PopupV3WheelAnswer) -> Void) {
        guard !isDisposed else { return }
        let send = { [weak self] in
            guard let self, !self.isDisposed else { return }
            self.request(elementId) { answer in completion(answer) }
        }
        guard formInFlight != nil else { return send() }
        var sent = false
        var timer: PopupsV3Timer?
        let proceed = {
            guard !sent else { return }
            sent = true
            timer?.cancel()
            send()
        }
        waiters.append(proceed)
        timer = clock.schedule(after: Self.formWait) {
            PopupsV3Log.log("wheel spin: no answer to the form event in 3 s")
            proceed()
        }
    }

    /// Колесо элемента: одно на показ.
    func controller(for elementId: String, make: () -> PopupV3WheelController) -> PopupV3WheelController {
        if let controller = controllers[elementId] { return controller }
        let controller = make()
        controllers[elementId] = controller
        return controller
    }

    /// Попап закрыт: колёса снимаются, ответы после этого ничего не показывают и не шлют `prize`.
    func dispose() {
        isDisposed = true
        controllers.values.forEach { $0.dispose() }
        controllers.removeAll()
        waiters.removeAll()
    }
}

// MARK: - Вью

/// Колесо элемента `wheel`: диск с секторами и указателем сверху, кнопка «Крутить» и результат под
/// ней — по разметке и CSS компилятора (`elements/wheel.rb`). Колесо не шире ячейки.
final class PopupV3WheelView: PopupV3BoxView {

    /// Оборот медленного вращения, пока ждём ответ.
    static let idleTurn: TimeInterval = 0.9
    /// Промежуток между колесом, кнопкой и результатом.
    static let gap: CGFloat = 10
    /// «Уменьшить движение»: колесо не крутится, а сразу встаёт на сектор.
    static var reduceMotion: () -> Bool = { UIAccessibility.isReduceMotionEnabled }
    /// Объявление скринридеру: результат и ошибки — live region.
    static var announce: (String) -> Void = { UIAccessibility.post(notification: .announcement, argument: $0) }

    let controller: PopupV3WheelController
    let disc: PopupV3WheelDisc
    let button: PopupV3ButtonControl
    let result = PopupV3Label()
    private let element: PopupV3Element
    /// Как у прочих элементов — сильно: контекст вью не держит.
    private let context: PopupV3RenderContext
    private var resultBottom: NSLayoutConstraint!
    private var buttonBottom: NSLayoutConstraint!
    private var last = PopupV3WheelController.State()

    /// Колесо элемента; без сессии колёс показа (`context.wheels`) — не рисуется.
    static func make(_ element: PopupV3Element, context: PopupV3RenderContext) -> UIView? {
        guard let session = context.wheels else {
            PopupsV3Log.log("wheel \(element.id) skipped: no spin for this popup")
            return nil
        }
        let spec = PopupV3WheelSpec(element, texts: context.texts, runtime: context.runtime)
        let id = element.id
        let controller = session.controller(for: id) {
            PopupV3WheelController(
                spec: spec,
                clock: session.clock,
                spin: { [weak session] completion in session?.spin(id, completion: completion) },
                formSubmitted: { [weak session] in session?.formSubmitted ?? false },
                onPrize: { [weak context] prize, answer in
                    // Приз — во всём попапе и событие `prize`, затем результат.
                    var values = ["wheel_prize": prize]
                    if answer.isPromo, !prize.isEmpty { values["promo_code"] = prize }
                    context?.setRuntime(values)
                    context?.actions?.event("prize", channel: nil)
                }
            )
        }
        return PopupV3WheelView(element: element, controller: controller, context: context)
    }

    init(element: PopupV3Element, controller: PopupV3WheelController, context: PopupV3RenderContext) {
        self.element = element
        self.controller = controller
        self.context = context
        let spec = controller.spec
        disc = PopupV3WheelDisc(spec: spec)
        button = PopupV3ButtonControl(text: spec.buttonText, style: spec.button, family: element.box.fontFamily, weight: 600)
        super.init(box: element.box)
        disc.isAccessibilityElement = true
        disc.accessibilityLabel = context.texts.wheel
        disc.accessibilityTraits = .image
        result.isHidden = true
        for view in [disc, button, result] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        resultBottom = result.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        buttonBottom = button.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        NSLayoutConstraint.activate([
            disc.topAnchor.constraint(equalTo: content.topAnchor),
            disc.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            disc.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor),
            disc.widthAnchor.constraint(equalToConstant: CGFloat(spec.size)).withPriority(.defaultHigh),
            disc.heightAnchor.constraint(equalTo: disc.widthAnchor),
            button.topAnchor.constraint(equalTo: disc.bottomAnchor, constant: Self.gap),
            button.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            button.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor),
            result.topAnchor.constraint(equalTo: button.bottomAnchor, constant: Self.gap),
            result.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            result.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            buttonBottom
        ])
        button.popupV3OnTap { [weak self] in self?.tap() }
        controller.observe { [weak self] state in self?.render(state) }
        render(controller.state, initial: true)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// «Крутить»: попытка; с «Уменьшить движение» — без вращения.
    func tap() {
        controller.press(animate: !Self.reduceMotion())
    }

    private func render(_ state: PopupV3WheelController.State, initial: Bool = false) {
        let previous = initial ? PopupV3WheelController.State() : last
        last = state
        button.isEnabled = state.phase == .idle || state.phase == .late
        if state.phase == .waiting, previous.phase != .waiting || initial {
            if !Self.reduceMotion() { disc.startIdle() }
        } else if state.phase != .waiting, previous.phase == .waiting {
            disc.stopIdle()
        }
        if let landing = state.landing, landing != previous.landing || initial {
            disc.stopIdle()
            if let index = landing.index {
                if landing.animate && !initial {
                    disc.spin(to: index, duration: controller.spec.duration)
                } else {
                    disc.stand(at: index)
                }
            }
        }
        if state.message != previous.message || state.prize != previous.prize || initial {
            show(state.message, prize: state.prize ?? "", announce: !initial)
        }
    }

    private func show(_ message: PopupV3WheelController.Message?, prize: String, announce: Bool) {
        let spans: [PopupV3Span]
        switch message?.kind {
        case nil:
            spans = []
        case .result?:
            spans = controller.spec.spans(message?.text ?? "", prize: prize, runtime: context.runtime, isPromo: controller.state.isPromo)
        case .error?, .locked?:
            spans = [PopupV3Span(text: message?.text ?? "")]
        }
        let text = spans.map(\.text).joined()
        let box = element.box
        result.attributedText = PopupV3Fonts.attributed(
            spans, size: box.fontSize, weight: 600, family: box.fontFamily, color: box.textColor,
            lineHeight: box.lineHeight, letterSpacing: box.letterSpacing, align: .center
        )
        result.accessibilityLabel = text
        let visible = message != nil && !text.isEmpty
        if result.isHidden == visible {
            result.isHidden = !visible
            buttonBottom.isActive = !visible
            resultBottom.isActive = visible
        }
        if visible, announce { Self.announce(text) }
        context.actions?.relayout()
    }
}

/// Диск колеса с указателем: секторы по часовой стрелке от указателя сверху, подписи, ступица;
/// вращается только диск. Пропорции — как у SVG компилятора (`viewBox` 200).
final class PopupV3WheelDisc: UIView {

    let plate = UIView()
    private let spec: PopupV3WheelSpec
    private let pointer = CAShapeLayer()
    private var labels: [UILabel] = []
    private var drawnSide: CGFloat = -1
    /// Поворот диска, градусы по часовой (модель, без медленного вращения).
    private(set) var rotation: Double = 0
    private(set) var isIdle = false

    init(spec: PopupV3WheelSpec) {
        self.spec = spec
        super.init(frame: .zero)
        plate.isUserInteractionEnabled = false
        addSubview(plate)
        labels = spec.sectors.map { sector in
            let label = UILabel()
            label.text = sector.label
            label.textAlignment = .center
            label.lineBreakMode = .byTruncatingTail
            label.textColor = CSSColor(red: 0x11, green: 0x18, blue: 0x27, alpha: 255).uiColor
            plate.addSubview(label)
            return label
        }
        pointer.fillColor = spec.pointerColor.uiColor.cgColor
        layer.addSublayer(pointer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.width, bounds.height)
        guard side > 0, side != drawnSide else { return }
        drawnSide = side
        let transform = plate.layer.transform
        plate.layer.transform = CATransform3DIdentity
        plate.frame = CGRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2, width: side, height: side)
        plate.layer.transform = transform
        draw(side: side)
        // Указатель: треугольник 20 × 18 остриём вниз, на 4 выше края.
        let path = UIBezierPath()
        path.move(to: CGPoint(x: bounds.midX - 10, y: -4))
        path.addLine(to: CGPoint(x: bounds.midX + 10, y: -4))
        path.addLine(to: CGPoint(x: bounds.midX, y: 14))
        path.close()
        pointer.path = path.cgPath
    }

    private func draw(side: CGFloat) {
        plate.layer.sublayers?.filter { $0 is CAShapeLayer }.forEach { $0.removeFromSuperlayer() }
        let scale = side / 200
        let radius = side / 2
        let center = CGPoint(x: radius, y: radius)
        let count = spec.sectors.count
        let step = 2 * CGFloat.pi / CGFloat(count)
        for (index, sector) in spec.sectors.enumerated() {
            let start = CGFloat(index) * step - .pi / 2
            let path = UIBezierPath()
            path.move(to: center)
            path.addArc(withCenter: center, radius: radius, startAngle: start, endAngle: start + step, clockwise: true)
            path.close()
            let shape = CAShapeLayer()
            shape.path = path.cgPath
            shape.fillColor = sector.color.uiColor.cgColor
            shape.strokeColor = spec.borderColor.uiColor.cgColor
            shape.lineWidth = 1.5 * scale
            plate.layer.insertSublayer(shape, at: UInt32(index))
        }
        let hub = CAShapeLayer()
        hub.path = UIBezierPath(arcCenter: center, radius: 12 * scale, startAngle: 0, endAngle: 2 * .pi, clockwise: true).cgPath
        hub.fillColor = spec.borderColor.uiColor.cgColor
        plate.layer.addSublayer(hub)
        // Подпись — по центру сектора на 0,62 радиуса, повёрнута поперёк радиуса, одна строка.
        for (index, label) in labels.enumerated() {
            let angle = (CGFloat(index) * 360 / CGFloat(count) + 180 / CGFloat(count) - 90) * .pi / 180
            label.font = UIFont.systemFont(ofSize: 9 * scale, weight: .bold)
            label.transform = .identity
            label.bounds = CGRect(x: 0, y: 0, width: side * 0.36, height: 12 * scale)
            label.center = CGPoint(x: radius + radius * 0.62 * cos(angle), y: radius + radius * 0.62 * sin(angle))
            label.transform = CGAffineTransform(rotationAngle: angle + .pi / 2)
            plate.bringSubviewToFront(label)
        }
    }

    private static func radians(_ degrees: Double) -> CGFloat { CGFloat(degrees * .pi / 180) }

    private func apply(_ degrees: Double) {
        rotation = degrees
        plate.layer.transform = CATransform3DMakeRotation(Self.radians(degrees), 0, 0, 1)
    }

    /// Медленное вращение, пока ждём ответ: оборот за 0,9 с.
    func startIdle() {
        guard !isIdle else { return }
        isIdle = true
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = Self.radians(rotation)
        turn.toValue = Self.radians(rotation + 360)
        turn.duration = PopupV3WheelView.idleTurn
        turn.repeatCount = .infinity
        turn.timingFunction = CAMediaTimingFunction(name: .linear)
        plate.layer.add(turn, forKey: "idle")
    }

    /// Медленное вращение остановилось там, где было.
    func stopIdle() {
        guard isIdle else { return }
        isIdle = false
        let shown = (plate.layer.presentation()?.value(forKeyPath: "transform.rotation.z") as? NSNumber)?.doubleValue
        plate.layer.removeAnimation(forKey: "idle")
        if let shown {
            let degrees = shown * 180 / .pi
            apply(degrees < 0 ? degrees + 360 : degrees)
        }
    }

    /// Сразу на сектор (`repeat`, поздний ответ, «Уменьшить движение»).
    func stand(at index: Int) {
        plate.layer.removeAllAnimations()
        apply(PopupV3WheelSpec.angle(index: index, count: spec.sectors.count))
    }

    /// 6 оборотов и центр сектора под указателем за `duration` с замедлением в конце.
    func spin(to index: Int, duration: TimeInterval) {
        let from = rotation
        let target = PopupV3WheelSpec.target(from: from, index: index, count: spec.sectors.count)
        plate.layer.removeAllAnimations()
        apply(target)
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = Self.radians(from)
        spin.toValue = Self.radians(target)
        spin.duration = duration
        spin.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        plate.layer.add(spin, forKey: "spin")
    }
}
