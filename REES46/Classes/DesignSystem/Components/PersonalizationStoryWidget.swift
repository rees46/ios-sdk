import UIKit

/// Интерактивный виджет слайда сторис — элемент `widget` ленты v3 (dashboard `widgets.md`,
/// `stories-widget` веба). Только в свободной раскладке (`layout: 2`), высота карточки — по
/// содержимому. Рисует его реестр рендеров по `type` (`StoryWidgetRenderers`): вид, которого SDK
/// не знает, не рисуется. Первый вид — голосование `vote`.
public struct PersonalizationStoryWidget {

    /// Вариант ответа: стабильный строковый id и подпись; `gotoSlideId` — слайд кампании, который
    /// плеер откроет после ответа вместо следующего.
    public struct Option: Equatable {
        public let id: String
        public let label: String
        public let gotoSlideId: String?

        public init(id: String, label: String, gotoSlideId: String? = nil) {
            self.id = id
            self.label = label
            self.gotoSlideId = gotoSlideId
        }
    }

    /// Диапазон значения у будущих видов (`range`).
    public struct Range: Equatable {
        public let min: Double
        public let max: Double
        public let step: Double?

        public init(min: Double, max: Double, step: Double? = nil) {
            self.min = min
            self.max = max
            self.step = step
        }
    }

    /// Ответ посетителя, как его хранит сервер: варианты, значение, текст и баллы.
    public struct Answer: Equatable {
        public let optionIds: [String]?
        public let value: Double?
        public let text: String?
        public let score: Double?

        public init(optionIds: [String]? = nil, value: Double? = nil, text: String? = nil, score: Double? = nil) {
            self.optionIds = optionIds
            self.value = value
            self.text = text
            self.score = score
        }

        /// Отвечен, как `hasAnswer` веба: есть варианты, непустой текст или число.
        public var isAnswered: Bool {
            !(optionIds ?? []).isEmpty || !(text ?? "").isEmpty || value != nil
        }
    }

    /// Доли вариантов среди всех ответов.
    public struct Results: Equatable {
        public struct Option: Equatable {
            public let id: String
            public let count: Int
            public let percent: Double

            public init(id: String, count: Int = 0, percent: Double) {
                self.id = id
                self.count = count
                self.percent = percent
            }
        }

        public let total: Int
        public let options: [Option]

        public init(total: Int, options: [Option]) {
            self.total = total
            self.options = options
        }

        /// Процент варианта целым от 0 до 100; нет в результатах — 0.
        public func percent(of id: String) -> Int {
            let value = options.first { $0.id == id }?.percent ?? 0
            return Int(min(max(value.isFinite ? value : 0, 0), 100).rounded())
        }
    }

    /// Ответ сервера на отправку (`payload`): записанный ответ, его баллы, сумма баллов посетителя
    /// за кампанию, доли и слайд перехода.
    public struct Reply: Equatable {
        public let answer: Answer?
        public let score: Double?
        public let widgetScore: Double?
        public let results: Results?
        public let gotoSlideId: String?

        public init(answer: Answer? = nil, score: Double? = nil, widgetScore: Double? = nil, results: Results? = nil, gotoSlideId: String? = nil) {
            self.answer = answer
            self.score = score
            self.widgetScore = widgetScore
            self.results = results
            self.gotoSlideId = gotoSlideId
        }
    }

    /// Вид виджета (`widget_type`), например `vote`.
    public let type: String
    /// Id виджета (`uniqid`): по нему лежат ответы.
    public let id: String
    /// Рамка на холсте; высота — по содержимому.
    public let frame: PersonalizationStorySlide.Frame
    public let question: String?
    /// Отвеченный виджет можно переответить — ссылка «Ответить заново».
    public let allowReanswer: Bool
    /// После ответа показать доли вариантов.
    public let showResults: Bool
    public let options: [Option]
    /// Поля будущих видов.
    public let range: Range?
    public let labels: [String: String]
    public let settings: [String: Any]
    /// Прежний ответ посетителя из ленты.
    public let answer: Answer?
    /// Доли из ленты: есть, если `showResults` и посетитель уже ответил.
    public let results: Results?
    /// Анимация появления (`animation`); `nil` — видна сразу.
    public internal(set) var animation: PersonalizationStoryAnimation?

    public init(
        type: String,
        id: String,
        frame: PersonalizationStorySlide.Frame,
        question: String? = nil,
        allowReanswer: Bool = false,
        showResults: Bool = false,
        options: [Option] = [],
        range: Range? = nil,
        labels: [String: String] = [:],
        settings: [String: Any] = [:],
        answer: Answer? = nil,
        results: Results? = nil
    ) {
        self.type = type
        self.id = id
        self.frame = frame
        self.question = question
        self.allowReanswer = allowReanswer
        self.showResults = showResults
        self.options = options
        self.range = range
        self.labels = labels
        self.settings = settings
        self.answer = answer
        self.results = results
    }

    /// Слайд, который открыть после ответа, как `gotoSlideOf` веба: из ответа сервера, без него
    /// (прежний ответ) — первый выбранный вариант с переходом. Нет — `nil`.
    public func gotoSlide(after reply: Reply) -> String? {
        if let target = reply.gotoSlideId { return target }
        let chosen = Set(reply.answer?.optionIds ?? [])
        return options.first { chosen.contains($0.id) && $0.gotoSlideId != nil }?.gotoSlideId
    }

    /// Пауза перед переходом по `goto_slide_id`: зритель видит выбор (0,4 с), а с долями — их (1,5 с).
    static let gotoDelay: TimeInterval = 0.4
    static let gotoResultsDelay: TimeInterval = 1.5

    /// Пауза перед переходом после ответа `reply`.
    func gotoDelay(after reply: Reply) -> TimeInterval {
        showResults && reply.results != nil ? Self.gotoResultsDelay : Self.gotoDelay
    }
}

// MARK: - Разбор

extension PersonalizationStoryWidget {

    /// Элемент `widget` ленты. Без строковых `widget_type` и `uniqid` виджета нет; варианты — со
    /// строковым id (подпись без строки — пустая); `goto_slide_id` — положительное целое.
    init?(json: [String: Any], frame: PersonalizationStorySlide.Frame) {
        guard let type = json["widget_type"] as? String, !type.isEmpty,
              let id = json["uniqid"] as? String, !id.isEmpty else { return nil }
        let range = StoriesJSON.object(json["range"]).flatMap { object -> Range? in
            guard let min = StoriesJSON.number(object["min"]), let max = StoriesJSON.number(object["max"]) else { return nil }
            return Range(min: min, max: max, step: StoriesJSON.number(object["step"]))
        }
        var labels: [String: String] = [:]
        for (key, value) in StoriesJSON.object(json["labels"]) ?? [:] {
            if let text = value as? String, !text.isEmpty { labels[key] = text }
        }
        self.init(
            type: type,
            id: id,
            frame: frame,
            question: PersonalizationStoryPoll.text(json["question"]),
            allowReanswer: json["allow_reanswer"] as? Bool ?? false,
            showResults: json["show_results"] as? Bool ?? false,
            options: StoriesJSON.objects(json["options"]).compactMap { option in
                guard let id = option["id"] as? String, !id.isEmpty else { return nil }
                return Option(id: id, label: PersonalizationStoryPoll.text(option["label"]) ?? "", gotoSlideId: Self.slideId(option["goto_slide_id"]))
            },
            range: range,
            labels: labels,
            settings: StoriesJSON.object(json["settings"]) ?? [:],
            answer: Answer(json: json["answer"]),
            results: Results(json: json["results"])
        )
        animation = PersonalizationStoryAnimation(json: json)
    }

    /// Id слайда перехода: положительное целое числом или строкой; прочее — `nil`.
    static func slideId(_ value: Any?) -> String? {
        guard let id = PersonalizationStoryPoll.int(value), id > 0 else { return nil }
        return String(id)
    }
}

extension PersonalizationStoryWidget.Answer {

    /// `answer` ленты или ответа сервера; не объект — `nil`.
    init?(json: Any?) {
        guard let object = StoriesJSON.object(json) else { return nil }
        func number(_ key: String) -> Double? {
            guard let value = object[key] as? NSNumber, !PersonalizationStorySlide.Frame.isBool(value), value.doubleValue.isFinite else { return nil }
            return value.doubleValue
        }
        self.init(
            optionIds: (object["option_ids"] as? [Any])?.compactMap { StoriesJSON.string($0) },
            value: number("value"),
            text: object["text"] as? String,
            score: number("score")
        )
    }

    /// Поля ответа для слушателей событий SDK (`widget_answer`): нет значения — `NSNull` в `json`.
    var eventFields: [String: Any] {
        ["option_ids": optionIds as Any, "value": value as Any, "text": text as Any]
    }
}

extension PersonalizationStoryWidget.Results {

    /// `results` ленты или ответа сервера; не объект или `options` не массив — `nil`.
    init?(json: Any?) {
        guard let object = StoriesJSON.object(json), let options = object["options"] as? [Any] else { return nil }
        self.init(
            total: PersonalizationStoryPoll.int(object["total"]) ?? 0,
            options: options.compactMap { StoriesJSON.object($0) }.compactMap { option in
                guard let id = StoriesJSON.string(option["id"]) else { return nil }
                return Option(
                    id: id,
                    count: PersonalizationStoryPoll.int(option["count"]) ?? 0,
                    percent: StoriesJSON.number(option["percent"]) ?? 0
                )
            }
        )
    }
}

extension PersonalizationStoryWidget.Reply {

    /// `payload` ответа сервера.
    init(payload: [String: Any]) {
        func number(_ key: String) -> Double? {
            guard let value = payload[key] as? NSNumber, !PersonalizationStorySlide.Frame.isBool(value), value.doubleValue.isFinite else { return nil }
            return value.doubleValue
        }
        self.init(
            answer: PersonalizationStoryWidget.Answer(json: payload["answer"]),
            score: number("score"),
            widgetScore: number("widget_score"),
            results: PersonalizationStoryWidget.Results(json: payload["results"]),
            gotoSlideId: PersonalizationStoryWidget.slideId(payload["goto_slide_id"])
        )
    }
}

// MARK: - Транспорт и ответы

/// Отправка ответа виджета: `POST …/stories/{code}/widget_answers` (`StoriesWidgetsApi`); тесты
/// подменяют его своим. `body` — поля ответа вида (`option_ids`, `value`, `text`) без личности
/// запроса. `completion` — один раз, на любой очереди. Ответ уже есть, а менять его нельзя (`409`
/// с прежним ответом) — ошибка `StoryWidgetAnswerError.alreadyAnswered`.
protocol StoryWidgetTransport {
    func answer(
        storyId: String,
        slideId: String,
        widgetId: String,
        body: [String: Any],
        completion: @escaping (Result<PersonalizationStoryWidget.Reply, Error>) -> Void
    )
}

enum StoryWidgetAnswerError: Error, Equatable {
    /// Сервер держит прежний ответ (`409` с ним в `payload`): карточка показывает его, события нет.
    case alreadyAnswered(PersonalizationStoryWidget.Reply)
}

/// Ответы на виджеты до перезагрузки ленты: отправленные за ход ленты важнее ответа ленты — она
/// загружена до них. Живёт вместе с `StoriesFeedProgress`. Только главная очередь.
final class StoryWidgetAnswers {

    struct Entry: Equatable {
        let answer: PersonalizationStoryWidget.Answer?
        let results: PersonalizationStoryWidget.Results?
    }

    private var entries: [String: Entry] = [:]
    /// Сумма баллов посетителя по кампаниям из ответов сервера.
    private(set) var scores: [String: Double] = [:]

    private static func key(storyId: String, widgetId: String) -> String {
        storyId + "\u{1F}" + widgetId
    }

    func entry(storyId: String, widgetId: String) -> Entry? {
        entries[Self.key(storyId: storyId, widgetId: widgetId)]
    }

    func save(_ entry: Entry, storyId: String, widgetId: String) {
        entries[Self.key(storyId: storyId, widgetId: widgetId)] = entry
    }

    func setScore(_ score: Double, storyId: String) {
        scores[storyId] = score
    }
}

/// Логика карточки виджета без UI — как `createWidget` веба: форма и отвеченное состояние, отправка,
/// ошибка с повтором, «Ответить заново» и удержание слайда (`hold = pressed || sending`). Ответ при
/// показе — отправленный за ход ленты (`StoryWidgetAnswers`), иначе из ленты. Принятый сервером
/// ответ (и прежний из `409`) — в `onAnswer`, даже если карточка уже ушла с экрана: `isNew` —
/// записан сейчас (событие `widget_answer`), `false` — прежний ответ сервера.
final class StoryWidgetController {

    enum Mode: Equatable {
        case form, answered
    }

    enum Change {
        case rebuild, update
    }

    let widget: PersonalizationStoryWidget
    let storyId: String
    let slideId: String
    let texts: StoryPollTexts
    private let transport: StoryWidgetTransport
    private let store: StoryWidgetAnswers

    private(set) var answer: PersonalizationStoryWidget.Answer?
    private(set) var results: PersonalizationStoryWidget.Results?
    private(set) var mode: Mode
    private(set) var isSending = false
    private(set) var showsError = false
    /// Выделенные варианты формы: нажатый до ответа сервера или прежний ответ при переответе.
    private(set) var selected: Set<String> = []

    var isPressed = false {
        didSet { syncHold() }
    }
    private(set) var isAttached = true
    private var reportedHold = false
    private var pending: Change?

    var onHold: ((Bool) -> Void)?
    var onChange: ((Change) -> Void)?
    var onAnswer: ((_ reply: PersonalizationStoryWidget.Reply, _ isNew: Bool) -> Void)?

    init(
        widget: PersonalizationStoryWidget,
        storyId: String,
        slideId: String,
        texts: StoryPollTexts,
        transport: StoryWidgetTransport,
        store: StoryWidgetAnswers
    ) {
        self.widget = widget
        self.storyId = storyId
        self.slideId = slideId
        self.texts = texts
        self.transport = transport
        self.store = store
        let entry = store.entry(storyId: storyId, widgetId: widget.id) ?? StoryWidgetAnswers.Entry(answer: widget.answer, results: widget.results)
        answer = entry.answer
        results = entry.results
        mode = entry.answer?.isAnswered == true ? .answered : .form
        resetForm()
    }

    var hold: Bool {
        isPressed || isSending
    }

    /// Выбранные варианты: в форме — выделенные, в отвеченном — ответ.
    var chosen: Set<String> {
        mode == .form ? selected : Set(answer?.optionIds ?? [])
    }

    /// Ответ вариантами: выделяются сразу и уходят; ошибка возвращает прежнее выделение.
    func answer(optionIds: [String]) {
        guard mode == .form, !isSending, !optionIds.isEmpty else { return }
        let previous = selected
        selected = Set(optionIds)
        send(["option_ids": optionIds], sent: PersonalizationStoryWidget.Answer(optionIds: optionIds)) { [weak self] in
            self?.selected = previous
        }
    }

    /// «Ответить заново»: снова форма, прежний ответ подсвечен.
    func reanswer() {
        guard mode == .answered, widget.allowReanswer, !isSending else { return }
        mode = .form
        showsError = false
        resetForm()
        emit(.rebuild)
    }

    private func resetForm() {
        let known = Set(widget.options.map(\.id))
        selected = Set(answer?.optionIds ?? []).intersection(known)
    }

    /// Одна отправка за раз; ответ пишется в `StoryWidgetAnswers`, даже если карточки уже нет.
    private func send(_ body: [String: Any], sent: PersonalizationStoryWidget.Answer, revert: @escaping () -> Void) {
        isSending = true
        showsError = false
        syncHold()
        emit(.update)
        var finished = false
        // Карточка держится до ответа: ушла со слайда — ответ всё равно сохранится и дойдёт до плеера.
        transport.answer(storyId: storyId, slideId: slideId, widgetId: widget.id, body: body) { result in
            MainThread.run {
                guard !finished else { return }
                finished = true
                switch result {
                case .success(let reply):
                    self.accept(reply, sent: sent, isNew: true)
                case .failure(StoryWidgetAnswerError.alreadyAnswered(let reply)) where reply.answer != nil:
                    // Ответ уже есть, менять нельзя: карточка показывает ответ сервера, события нет.
                    self.accept(reply, sent: nil, isNew: false)
                case .failure:
                    self.isSending = false
                    self.showsError = true
                    revert()
                    self.syncHold()
                    self.emit(.update)
                }
            }
        }
    }

    private func accept(_ reply: PersonalizationStoryWidget.Reply, sent: PersonalizationStoryWidget.Answer?, isNew: Bool) {
        let entry = StoryWidgetAnswers.Entry(answer: reply.answer ?? sent, results: reply.results)
        store.save(entry, storyId: storyId, widgetId: widget.id)
        if let score = reply.widgetScore { store.setScore(score, storyId: storyId) }
        isSending = false
        answer = entry.answer
        results = entry.results
        mode = .answered
        resetForm()
        syncHold()
        emit(.rebuild)
        // Сервер не вернул ответ — дальше уходит отправленный.
        let accepted = reply.answer != nil ? reply : PersonalizationStoryWidget.Reply(
            answer: entry.answer, score: reply.score, widgetScore: reply.widgetScore, results: reply.results, gotoSlideId: reply.gotoSlideId
        )
        onAnswer?(accepted, isNew)
    }

    // MARK: - Экран

    /// Карточка снова на экране: ответ, пришедший без неё, и текущее удержание.
    func attach() {
        isAttached = true
        if !isSending, let saved = store.entry(storyId: storyId, widgetId: widget.id),
           saved != StoryWidgetAnswers.Entry(answer: answer, results: results) {
            answer = saved.answer
            results = saved.results
            mode = saved.answer?.isAnswered == true ? .answered : .form
            resetForm()
            pending = .rebuild
        }
        reportedHold = hold
        onHold?(hold)
        let change = pending
        pending = nil
        change.map { onChange?($0) }
    }

    /// Карточка ушла с экрана: удержание снимает просмотрщик при смене слайда.
    func detach() {
        isAttached = false
        reportedHold = false
        isPressed = false
    }

    private func syncHold() {
        let hold = self.hold
        guard isAttached, hold != reportedHold else { return }
        reportedHold = hold
        onHold?(hold)
    }

    private func emit(_ change: Change) {
        guard isAttached else {
            if pending != .rebuild { pending = change }
            return
        }
        onChange?(change)
    }
}
