import UIKit

/// Товар, который ждёт отзыва покупателя (`PersonalizationNewReviewScreen`).
public struct PersonalizationReviewItem: Equatable {
    /// Составляет хост, например заказ и товар: один товар в двух заказах — два отзыва.
    public var id: String
    public var name: String
    public var brand: String?
    /// Картинка адресом: её грузит `imageLoader` экрана, без него — встроенный загрузчик.
    public var imageUrl: String?

    public init(id: String, name: String, brand: String? = nil, imageUrl: String? = nil) {
        self.id = id
        self.name = name
        self.brand = brand
        self.imageUrl = imageUrl
    }
}

/// Отзыв, который покупатель уже оставил (`PersonalizationReviewsScreen`). Всё — данные хоста: отзывы
/// покупателя (`reviews/client`) требуют секрет магазина, кит его не хранит и не шлёт. Дату, время,
/// рекомендацию и статус хост отдаёт готовыми строками.
public struct PersonalizationReviewRecord: Equatable {
    /// Для колбэков и слияния страниц: отзыв с тем же `id` в списке один.
    public var id: String
    public var name: String
    public var brand: String?
    /// Картинка товара адресом.
    public var imageUrl: String?
    /// Оценка от 0 до 5.
    public var rating: Int
    /// `nil` или пусто — без даты.
    public var date: String?
    /// `nil` или пусто — без времени.
    public var time: String?
    /// «I recommend this product»; `nil` или пусто — без строки.
    public var recommendation: String?
    public var sections: [PersonalizationReviewSection]
    /// Фото. При повторном показе отзывы сравниваются и по ним: готовую картинку (`.image`) хосту лучше
    /// отдавать ту же, а не новую с тем же рисунком.
    public var photos: [PersonalizationImageSource]
    /// Статус модерации словами («On moderation»); `nil` или пусто — без него.
    public var statusText: String?
    public var status: PersonalizationStatus.Status

    public init(
        id: String,
        name: String,
        brand: String? = nil,
        imageUrl: String? = nil,
        rating: Int,
        date: String? = nil,
        time: String? = nil,
        recommendation: String? = nil,
        sections: [PersonalizationReviewSection] = [],
        photos: [PersonalizationImageSource] = [],
        statusText: String? = nil,
        status: PersonalizationStatus.Status = .info
    ) {
        self.id = id
        self.name = name
        self.brand = brand
        self.imageUrl = imageUrl
        self.rating = rating
        self.date = date
        self.time = time
        self.recommendation = recommendation
        self.sections = sections
        self.photos = photos
        self.statusText = statusText
        self.status = status
    }
}

/// Страница оставленных отзывов: новые первыми.
public struct PersonalizationReviewsPage: Equatable {
    public var reviews: [PersonalizationReviewRecord]
    /// Есть ли следующая страница; пустая страница — конец списка и с `true`.
    public var hasMore: Bool
    /// Сколько отзывов всего — для «Showed 10 from 55»; `nil` — без счётчика.
    public var total: Int?
    /// Сколько товаров ждут отзыва — бейдж строки «Waiting for your reviews». Берётся из страницы 1.
    public var waitingCount: Int

    public init(reviews: [PersonalizationReviewRecord], hasMore: Bool = false, total: Int? = nil, waitingCount: Int = 0) {
        self.reviews = reviews
        self.hasMore = hasMore
        self.total = total
        self.waitingCount = waitingCount
    }
}

/// Отзыв, как его заполнил покупатель (`PersonalizationNewReviewScreen`). Тексты без пробелов по краям;
/// пустая строка — раздел не заполнен.
public struct PersonalizationReviewForm: Equatable {
    /// Оценка от 1 до 5.
    public var rating: Int
    /// Рекомендует ли; `nil` — не выбрано.
    public var recommended: Bool?
    public var advantages: String
    public var disadvantages: String
    public var comment: String
    /// Фото; без `onAddPhotos` у экрана — всегда пусто.
    public var photos: [PersonalizationImageSource]

    public init(
        rating: Int,
        recommended: Bool? = nil,
        advantages: String = "",
        disadvantages: String = "",
        comment: String = "",
        photos: [PersonalizationImageSource] = []
    ) {
        self.rating = rating
        self.recommended = recommended
        self.advantages = advantages
        self.disadvantages = disadvantages
        self.comment = comment
        self.photos = photos
    }
}

/// Ответ хоста на отправку отзыва.
public enum PersonalizationReviewSubmitResult: Equatable, Sendable {
    case ok
    /// Не вышло; сообщение для покупателя или `nil` — текст экрана по умолчанию.
    case error(String?)
}

// MARK: - Общее экранов отзывов

enum ReviewScreenParts {

    /// Без повторов `id`: остаётся первый; `known` — что уже есть на экране.
    static func unique<Value>(_ values: [Value], by id: (Value) -> String, except known: Set<String> = []) -> [Value] {
        var seen = known
        return values.filter { seen.insert(id($0)).inserted }
    }

    /// Картинка товара в новый вид: в прежний мог бы прийти запоздалый ответ прежнего адреса.
    static func loadImage(_ url: String?, into view: PersonalizationReviewedProduct, with loader: ((UIImageView, String) -> Void)?) {
        guard let url, !url.isEmpty else { return }
        OrderScreenParts.loadImage(view.image.imageView, url: url, with: loader)
    }

    /// Просмотр фото поверх экрана. Экран под ним остаётся в окне: закрытый просмотр — не новый показ.
    static func present(_ viewer: PersonalizationReviewPhotoViewer, from view: UIView) {
        guard let host = view.personalizationNearestViewController ?? view.window?.rootViewController else { return }
        viewer.modalPresentationStyle = .overFullScreen
        host.personalizationTopmost.present(viewer, animated: true)
    }

    /// Просмотр уходит вместе со своим экраном или товаром — сразу, без анимации. Уже закрывается —
    /// ничего: второй `dismiss` закрыл бы сам показавший его контроллер, если и он показан модально.
    static func dismiss(_ viewer: PersonalizationReviewPhotoViewer?) {
        guard let viewer, !viewer.isBeingDismissed else { return }
        viewer.presentingViewController?.dismiss(animated: false)
    }
}
