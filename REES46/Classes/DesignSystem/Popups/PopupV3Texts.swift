import Foundation

/// Тексты попапа v3 на случай, когда поле в дизайне пустое (у веба их подставляет компилятор
/// из своих переводов). Русские — при русском первом языке устройства, иначе английские.
struct PopupV3Texts: Equatable {
    var close: String
    var detail: String
    var image: String
    var email: String
    var subscribe: String
    var emailConsent: String
    var emailError: String
    var formError: String
    var send: String
    var copy: String
    var copied: String
    var thanks: String
    var genderMale: String
    var genderFemale: String
    var sendError: String
    /// Стрелки и точки карусели.
    var previous: String
    var next: String
    /// «Слайд N»: `%d` — номер.
    var slideNumber: String
    /// Колесо фортуны: кнопка, ошибка попытки, призы закончились, подсказка «Сначала форма»,
    /// подпись колеса для VoiceOver.
    var spin: String
    var wheelError: String
    var wheelNoPrizes: String
    var wheelFormFirst: String
    var wheel: String

    static let ru = PopupV3Texts(
        close: "Закрыть",
        detail: "Подробнее",
        image: "Изображение",
        email: "Email",
        subscribe: "Подписаться",
        emailConsent: "Я согласен(на) получать рассылку",
        emailError: "Введите корректный email и отметьте согласие",
        formError: "Заполните обязательные поля",
        send: "Отправить",
        copy: "Скопировать",
        copied: "Скопировано",
        thanks: "Спасибо!",
        genderMale: "Мужской",
        genderFemale: "Женский",
        sendError: "Не удалось отправить. Попробуйте ещё раз",
        previous: "Назад",
        next: "Вперёд",
        slideNumber: "Слайд %d",
        spin: "Крутить",
        wheelError: "Не получилось крутить колесо — попробуйте ещё раз чуть позже",
        wheelNoPrizes: "Призы закончились",
        wheelFormFirst: "Сначала заполните форму",
        wheel: "Колесо фортуны"
    )

    static let en = PopupV3Texts(
        close: "Close",
        detail: "Learn more",
        image: "Image",
        email: "Email",
        subscribe: "Subscribe",
        emailConsent: "I agree to receive emails",
        emailError: "Enter a valid email and accept the terms",
        formError: "Fill in the required fields",
        send: "Send",
        copy: "Copy",
        copied: "Copied",
        thanks: "Thank you!",
        genderMale: "Male",
        genderFemale: "Female",
        sendError: "Could not send. Please try again",
        previous: "Previous",
        next: "Next",
        slideNumber: "Slide %d",
        spin: "Spin",
        wheelError: "Could not spin the wheel — please try again a bit later",
        wheelNoPrizes: "The prizes are over",
        wheelFormFirst: "Fill in the form first",
        wheel: "Wheel of fortune"
    )

    /// По первому языку устройства.
    static var current: PopupV3Texts {
        (Locale.preferredLanguages.first ?? "").lowercased().hasPrefix("ru") ? .ru : .en
    }
}
