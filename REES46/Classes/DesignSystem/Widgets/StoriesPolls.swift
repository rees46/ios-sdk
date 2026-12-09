import UIKit

// Опросы на слайдах сторис V2 — только лента API v3 (`apiV3Domain`). Разбор элемента `poll`
// терпимый: числа бывают строками, необязательные поля — `null`, битый элемент пропускается,
// слайд показывается без опроса. Тексты — как есть, без обрезки пробелов: строка из пробелов
// тоже текст, как в вебе. Ответы уходят на тот же хост, что и лента:
//
//   POST https://<host>/api/v3/polls/mini_polls/<code>/answers   {shop_id, did, sid, stream[, testmode], option_ids | text, source}
//   POST https://<host>/api/v3/polls/<nps|csat|ces>/reviews      {shop_id, did, sid, stream[, testmode], channel,
//                                                                   category | campaign, rate[, comment], source}
//
// Источник ответа (`source`) — `source_type: "stories"`, `source_id` (сторис) и `source_item_id`
// (слайд), строками, как в вебе.

extension PersonalizationStoryPoll {

    /// Элемент `poll` слайда. Неизвестный `poll_type` или вид мини-опроса, нет объекта `poll` —
    /// `nil` и строка в debug-лог; `poll_type` и `kind` сравниваются как есть, без обрезки и с
    /// учётом регистра. Код не обязателен, как в вебе: без него — пустой, карточка рисуется, а
    /// ответ сервер отклонит, и карточка покажет ошибку.
    init?(json: [String: Any]) {
        let type = json["poll_type"] as? String ?? ""
        guard let body = StoriesJSON.object(json["poll"]) else {
            Self.skip("poll \(type) without a poll object")
            return nil
        }
        let code = Self.text(body["code"]) ?? ""
        let kind: Kind
        if let scale = Scale(rawValue: type) {
            kind = .scale(scale)
        } else if type == "mini_poll" {
            switch body["kind"] as? String {
            case "single_choice": kind = .singleChoice
            case "multiple_choice": kind = .multipleChoice
            case "text": kind = .text
            case let other:
                Self.skip("mini poll \(code) of an unknown kind \(other ?? "nil")")
                return nil
            }
        } else {
            Self.skip("poll \(code) of an unknown type \(type)")
            return nil
        }
        let labels = StoriesJSON.object(json["labels"])
        self.init(
            kind: kind,
            code: code,
            question: Self.text(body["question"]),
            placeholder: Self.text(body["placeholder"]),
            maxLength: StoriesJSON.number(body["max_length"]).flatMap { $0.isFinite && abs($0) < 1e15 ? Int($0) : nil },
            submitLabel: Self.text(body["submit_label"]),
            thanksText: Self.text(body["thanks_text"]),
            showResults: Self.flag(body["show_results"]),
            // Вариант без подписи остаётся — пустой, как в вебе; без целого id — пропускается.
            options: StoriesJSON.objects(body["options"]).compactMap { option in
                Self.int(option["id"]).map { Option(id: $0, label: Self.text(option["label"]) ?? "") }
            },
            channel: Self.text(body["channel"]),
            rateMin: Self.int(body["rate_min"]),
            rateMax: Self.int(body["rate_max"]),
            bands: StoriesJSON.objects(body["bands"]).compactMap { band in
                guard let from = StoriesJSON.number(band["from"]), let to = StoriesJSON.number(band["to"]) else { return nil }
                return Band(from: from, to: to, question: Self.text(band["question"]), success: Self.text(band["success"]))
            },
            yOffset: StoriesJSON.number(json["y_offset"]).map { CGFloat($0) },
            allowReanswer: Self.flag(json["allow_reanswer"]),
            answer: Answer(json: json["answer"]),
            results: Results(json: json["results"]),
            labels: Labels(
                reanswer: Self.label(labels?["reanswer"]),
                error: Self.label(labels?["error"]),
                submit: Self.label(labels?["submit"])
            )
        )
        // Опрос из ленты: её ответ важнее ответов, отправленных до её загрузки.
        loadedAt = StoryPollStore.clock()
        animation = PersonalizationStoryAnimation(json: json)
    }

    /// Целое из числа или строки (`"120"`); дробное, нечисло и заведомо не id — `nil`.
    static func int(_ value: Any?) -> Int? {
        StoriesJSON.number(value).flatMap { $0.isFinite && $0 == $0.rounded() && abs($0) < 1e15 ? Int($0) : nil }
    }

    /// Текст как есть: строка длиной больше нуля (из пробелов — тоже) или запись числа; пустая
    /// строка, `null` и прочее — `nil`.
    static func text(_ value: Any?) -> String? {
        switch value {
        case let text as String: return text.isEmpty ? nil : text
        case let number as NSNumber where !(number === kCFBooleanTrue || number === kCFBooleanFalse): return number.stringValue
        default: return nil
        }
    }

    /// `allow_reanswer`, `show_results`: истина — только `true`, число `1` и строка `"true"`; прочее
    /// (`"1"`, `"TRUE"`, `2`, `null`) — ложь.
    static func flag(_ value: Any?) -> Bool {
        switch value {
        case let number as NSNumber: return number.doubleValue == 1
        case let text as String: return text == "true"
        default: return false
        }
    }

    /// Строка `labels`: только непустая строка, как в вебе; прочее — текст хоста.
    static func label(_ value: Any?) -> String? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        return text
    }

    private static func skip(_ reason: String) {
        SdkLogger.area(.storiesV3, .debug, "\(reason) is skipped")
    }
}

extension PersonalizationStoryPoll.Answer {

    /// `answer` ленты или ответа сервера; не объект — `nil`.
    init?(json: Any?) {
        guard let object = StoriesJSON.object(json) else { return nil }
        self.init(
            optionIds: (object["option_ids"] as? [Any])?.compactMap { PersonalizationStoryPoll.int($0) },
            // Текст — как есть: отвечен и ответ из одних пробелов, как в вебе. Оценка — любое
            // число, и дробное: отвечено, хоть ячейки под ним и нет.
            text: object["text"] as? String,
            rate: StoriesJSON.number(object["rate"]).flatMap { $0.isFinite ? $0 : nil },
            comment: object["comment"] as? String
        )
    }
}

extension PersonalizationStoryPoll.Results {

    /// `results` ленты или ответа сервера; не объект или `options` не массив — `nil`, и
    /// процентов нет: у варианта без строки в массиве — 0%, без массива — ничего.
    init?(json: Any?) {
        guard let object = StoriesJSON.object(json), let options = object["options"] as? [Any] else { return nil }
        self.init(
            total: PersonalizationStoryPoll.int(object["total"]) ?? 0,
            options: options.compactMap { StoriesJSON.object($0) }.compactMap { option in
                guard let id = PersonalizationStoryPoll.int(option["id"]) else { return nil }
                return Option(id: id, percent: StoriesJSON.number(option["percent"]) ?? 0)
            }
        )
    }
}

extension StoriesApiV3 {

    /// `https://<host>/api/v3/polls/<path>`.
    func pollsURL(_ path: String) -> URL? {
        URL(string: "https://\(domain)/api/v3/polls/\(path)")
    }

    /// Код опроса — один сегмент пути, как `encodeURIComponent`.
    static func pathSegment(_ value: String) -> String {
        let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~")
        return value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
    }
}

/// Клиент опросов API v3 — транспорт опросов просмотрщика по умолчанию у виджета, `show` и
/// `handleLink`. Тот же хост, `did` и `URLSession`, что у ленты (`StoriesApiV3.post`); к телу
/// добавляется личность запроса без `segment`, как в вебе: `shop_id`, `did`, `sid` сеанса SDK
/// (без сеанса — пустая строка), `stream` и `testmode` в тестовом режиме.
/// Ответ — на главной очереди; ошибка — в debug-лог с кодом и `message` сервера.
struct StoriesPollsApi: PersonalizationStoryPollTransport {

    let api: StoriesApiV3
    let sdk: PersonalizationSDK
    /// Опросы сторис шлют `stream` и `testmode`, как веб; отзывы опросов попапов v3 — без них, по
    /// своему контракту.
    var sendsStream = true

    func answerMiniPoll(
        code: String,
        body: [String: Any],
        completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void
    ) {
        let url = api.pollsURL("mini_polls/\(StoriesApiV3.pathSegment(code))/answers")
        post(url: url, body: body, what: "mini poll \(code)", completion: completion) { payload in
            PersonalizationStoryPoll.Reply(
                answer: PersonalizationStoryPoll.Answer(json: payload["answer"]),
                results: PersonalizationStoryPoll.Results(json: payload["results"])
            )
        }
    }

    func review(
        kind: PersonalizationStoryPoll.Scale,
        body: [String: Any],
        completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void
    ) {
        post(url: api.pollsURL("\(kind.rawValue)/reviews"), body: body, what: "\(kind.rawValue) review", completion: completion) { _ in
            PersonalizationStoryPoll.Reply()
        }
    }

    private func post(
        url: URL?,
        body: [String: Any],
        what: String,
        completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void,
        reply: @escaping ([String: Any]) -> PersonalizationStoryPoll.Reply
    ) {
        let sdk = self.sdk, sendsStream = self.sendsStream
        let fields = { (did: String) -> [String: Any] in
            // Built on the session queue: the session of the moment, renewed first when it ended.
            var identity = StoriesApiV3.Identity.current(sdk: sdk, did: did).fields(segment: false)
            if !sendsStream {
                identity["stream"] = nil
                identity["testmode"] = nil
            }
            return identity.merging(body) { _, own in own }
        }
        api.post(sdk: sdk, url: url, body: fields) { data, response, error in
            let result = StoriesApiV3.response(data: data, response: response, error: error)
                .map { reply(StoriesJSON.object($0["payload"]) ?? [:]) }
            if case .failure(let failure) = result {
                SdkLogger.area(.storiesV3, .warning, "\(what) failed: \(SdkLogger.errorKind(failure))", shopId: sdk.shopId)
            }
            MainThread.run { completion(result.mapError { $0 }) }
        }
    }
}

/// Транспорт опросов, который сообщает об ответе, принятом сервером, — как `withAnswerEvents` веба:
/// слушатели событий SDK получают `widget_answer` (`widget_type`, `widget_code`, `option_ids` /
/// `text` или `rate` / `comment`). Неотправленный ответ не сообщается: посетитель отправит его снова.
/// Сторис и слайд — из источника ответа в теле (`source_id`, `source_item_id`).
struct StoriesPollAnswerEvents: PersonalizationStoryPollTransport {

    let base: PersonalizationStoryPollTransport
    let onAnswer: (_ storyId: String, _ slideId: String, _ answer: [String: Any]) -> Void

    func answerMiniPoll(
        code: String,
        body: [String: Any],
        completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void
    ) {
        base.answerMiniPoll(code: code, body: body) { result in
            if case .success = result {
                report(body, ["widget_type": "mini_poll", "widget_code": code, "option_ids": body["option_ids"] as Any, "text": body["text"] as Any])
            }
            completion(result)
        }
    }

    func review(
        kind: PersonalizationStoryPoll.Scale,
        body: [String: Any],
        completion: @escaping (Result<PersonalizationStoryPoll.Reply, Error>) -> Void
    ) {
        base.review(kind: kind, body: body) { result in
            if case .success = result {
                let code = StoriesJSON.string(body[kind == .nps ? "category" : "campaign"]) ?? ""
                report(body, ["widget_type": kind.rawValue, "widget_code": code, "rate": body["rate"] as Any, "comment": body["comment"] as Any])
            }
            completion(result)
        }
    }

    private func report(_ body: [String: Any], _ answer: [String: Any]) {
        onAnswer(StoriesJSON.string(body["source_id"]) ?? "", StoriesJSON.string(body["source_item_id"]) ?? "", answer)
    }
}
