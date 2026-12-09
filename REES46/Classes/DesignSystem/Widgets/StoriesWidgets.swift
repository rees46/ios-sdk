import Foundation

// Ответы на интерактивные виджеты слайдов сторис — только лента API v3 (`widgets.md`):
//
//   POST https://<host>/api/v3/storefront/stories/<code>/widget_answers
//        {shop_id, did, sid, segment, stream[, testmode], story_id, slide_id, widget_id, option_ids[] | value | text}
//
// Ответ — `{status: "success", payload: {answer, score, widget_score?, results?, goto_slide_id?}}`.
// `409` — блок остановлен или ответ уже есть и менять его нельзя; во втором случае в `payload`
// прежний ответ: карточка показывает его, события нет.

/// Клиент ответов виджетов API v3 — транспорт виджетов просмотрщика у виджета ленты, `show` и
/// `handleLink`. Тот же хост, `did` и `URLSession`, что у ленты (`StoriesApiV3.post`); к телу —
/// личность запроса, как у событий сторис (с `segment`). `story_id` и `slide_id` — строками, как в
/// вебе. Ошибка — в лог с кодом.
struct StoriesWidgetsApi: StoryWidgetTransport {

    let api: StoriesApiV3
    let sdk: PersonalizationSDK
    /// Код блока ленты.
    let code: String

    func answer(
        storyId: String,
        slideId: String,
        widgetId: String,
        body: [String: Any],
        completion: @escaping (Result<PersonalizationStoryWidget.Reply, Error>) -> Void
    ) {
        let sdk = self.sdk
        let fields = { (did: String) -> [String: Any] in
            // Built on the session queue: the session of the moment, renewed first when it ended.
            StoriesApiV3.Identity.current(sdk: sdk, did: did).fields(segment: true)
                .merging(["story_id": storyId, "slide_id": slideId, "widget_id": widgetId]) { _, own in own }
                .merging(body) { _, own in own }
        }
        api.post(sdk: sdk, url: api.widgetAnswersURL(code: code), body: fields) { data, response, error in
            let result = Self.reply(data: data, response: response, error: error)
            if case .failure(let failure) = result, !(failure is StoryWidgetAnswerError) {
                SdkLogger.area(.storiesV3, .warning, "widget answer failed: \(SdkLogger.errorKind(failure))", shopId: sdk.shopId)
            }
            MainThread.run { completion(result) }
        }
    }

    /// Ответ сервера: `payload` успеха; `409` с прежним ответом в `payload` —
    /// `StoryWidgetAnswerError.alreadyAnswered`; прочее — ошибка.
    static func reply(data: Data?, response: URLResponse?, error: Error?) -> Result<PersonalizationStoryWidget.Reply, Error> {
        if error == nil, (response as? HTTPURLResponse)?.statusCode == 409,
           let json = data.flatMap({ try? JSONSerialization.jsonObject(with: $0) }) as? [String: Any],
           let payload = StoriesJSON.object(json["payload"]), StoriesJSON.object(payload["answer"]) != nil {
            return .failure(StoryWidgetAnswerError.alreadyAnswered(PersonalizationStoryWidget.Reply(payload: payload)))
        }
        return StoriesApiV3.payload(data: data, response: response, error: error)
            .map { PersonalizationStoryWidget.Reply(payload: $0) }
            .mapError { $0 }
    }
}
