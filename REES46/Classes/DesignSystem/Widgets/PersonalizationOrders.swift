import UIKit

/// Заказ покупателя для экранов заказов кита (`PersonalizationOrdersScreen`,
/// `PersonalizationOrderScreen`). Всё — данные хоста: история заказов (`orders/by_user`) требует
/// секрет магазина, кит его не хранит и не шлёт. Строки хост отдаёт готовыми: статус словами
/// («Received on September 30»), способ получения («Courier»), цены — кит их не форматирует и
/// статусы не переводит.
public struct PersonalizationOrder: Equatable {
    /// Для колбэков.
    public var id: String
    /// Номер для заголовка деталей («Order #345»); `nil` или пусто — `id`.
    public var number: String?
    /// Статус строкой — заголовок карточки и шапки деталей.
    public var statusText: String
    /// Способ получения; `nil` или пусто — без строки.
    public var delivery: String?
    /// Цвет полосы статуса.
    public var status: PersonalizationOrderCard.Status
    /// Завершён — вкладка «Finished», иначе «Current».
    public var finished: Bool
    public var items: [PersonalizationOrderItem]
    /// Итоги в деталях; `nil` — без блока итогов.
    public var totals: PersonalizationOrderTotals?
    /// Кнопка на карточке списка («Rate products»); есть, только когда задан и `onOrderAction` экрана.
    public var actionText: String?

    public init(
        id: String,
        number: String? = nil,
        statusText: String,
        delivery: String? = nil,
        status: PersonalizationOrderCard.Status = .neutral,
        finished: Bool = false,
        items: [PersonalizationOrderItem] = [],
        totals: PersonalizationOrderTotals? = nil,
        actionText: String? = nil
    ) {
        self.id = id
        self.number = number
        self.statusText = statusText
        self.delivery = delivery
        self.status = status
        self.finished = finished
        self.items = items
        self.totals = totals
        self.actionText = actionText
    }
}

/// Товар заказа: картинка адресом (грузит `imageLoader` экрана), цена строкой хоста и количество —
/// бейдж на картинке (`quantityText` экрана).
public struct PersonalizationOrderItem: Equatable {
    public var id: String
    public var name: String?
    public var price: String
    public var imageUrl: String?
    public var quantity: Int

    public init(id: String, name: String? = nil, price: String, imageUrl: String? = nil, quantity: Int = 1) {
        self.id = id
        self.name = name
        self.price = price
        self.imageUrl = imageUrl
        self.quantity = quantity
    }
}

/// Итоги заказа — блок деталей (`PersonalizationOrderTotalsView`): заголовок («2 items»), строки
/// («Subtotal · 2 000 ₽», «Delivery · Courier: · 250 ₽») и итог («Paid · 1 250 ₽»). Все строки — от
/// хоста.
public struct PersonalizationOrderTotals: Equatable {

    /// Тон значения строки — его цвет: `neutral` — Text/Primary, остальные — Semantic/* кита. В макете
    /// скидка и «Free» доставки — `success`, бонусы — `warning`.
    public enum Tone: Equatable {
        case neutral, success, warning, danger
    }

    /// Строка итогов: подпись слева, значение справа, пояснение — перед значением.
    public struct Row: Equatable {
        public var label: String
        public var value: String
        /// Перед значением («Courier:»); `nil` или пусто — без него.
        public var note: String?
        /// Цвет значения; по умолчанию `neutral`.
        public var tone: Tone

        public init(label: String, value: String, note: String? = nil, tone: Tone = .neutral) {
            self.label = label
            self.value = value
            self.note = note
            self.tone = tone
        }
    }

    /// `nil` или пусто — без заголовка.
    public var title: String?
    public var rows: [Row]
    /// Итог под разделителем; `nil` — без него.
    public var total: Row?

    public init(title: String? = nil, rows: [Row] = [], total: Row? = nil) {
        self.title = title
        self.rows = rows
        self.total = total
    }
}

// MARK: - Общее экранов заказов

/// Части, общие для списка и деталей заказа.
enum OrderScreenParts {

    /// Бейдж количества по умолчанию: «1 pc», «2 pcs»; ноль и меньше — без бейджа.
    static func quantityText(_ quantity: Int) -> String? {
        guard quantity > 0 else { return nil }
        return quantity == 1 ? "1 pc" : "\(quantity) pcs"
    }

    /// Текст хоста; `nil` и пустая строка — умолчание.
    static func text(_ value: String?, or fallback: String) -> String {
        guard let value, !value.isEmpty else { return fallback }
        return value
    }

    /// Код экрана для попапов v3: пробелы и пустая строка — не сообщать.
    static func reported(_ screenName: String?) -> String? {
        let name = (screenName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// Картинка товара: адрес — загрузчику хоста или встроенному.
    static func image(of item: PersonalizationOrderItem) -> PersonalizationImageSource? {
        guard let url = item.imageUrl, !url.isEmpty else { return nil }
        return .url(url)
    }

    static func loadImage(_ imageView: UIImageView, url: String, with loader: ((UIImageView, String) -> Void)?) {
        if let loader {
            loader(imageView, url)
        } else {
            SearchImages.shared.load(imageView, url: url)
        }
    }

    /// Ошибка хоста в лог — только вид, без текста: в нём могут быть данные покупателя.
    static func logKind(of error: Error) -> String {
        (error as? SdkError)?.logKind ?? String(describing: type(of: error))
    }
}

/// Шапка деталей заказа: полоса 4 цвета статуса во всю высоту и через 12 статус 20/28 полужирный
/// Text/Primary и способ получения 16/20 Text/Hint — как шапка карточки заказа, но без рамки.
final class OrderStatusHeading: UIView {

    private static let titleStyle = PersonalizationTextStyle(size: 20, lineHeight: 28, tracking: 0, weight: .semibold)
    private static let deliveryStyle = PersonalizationTextStyle(size: 16, lineHeight: 20, tracking: 0, weight: .regular)
    static let barWidth: CGFloat = 4

    let bar = UIView()
    let titleLabel = UILabel()
    let deliveryLabel = UILabel()

    init() {
        super.init(frame: .zero)
        bar.layer.cornerRadius = Self.barWidth / 2
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        deliveryLabel.numberOfLines = 0
        let texts = UIStackView(arrangedSubviews: [titleLabel, deliveryLabel])
        texts.axis = .vertical
        for view in [bar, texts] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: topAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.widthAnchor.constraint(equalToConstant: Self.barWidth),
            texts.topAnchor.constraint(equalTo: topAnchor),
            texts.bottomAnchor.constraint(equalTo: bottomAnchor),
            texts.leadingAnchor.constraint(equalTo: bar.trailingAnchor, constant: PersonalizationSpacing.lg),  // 12
            texts.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ order: PersonalizationOrder?) {
        bar.backgroundColor = (order?.status ?? .neutral).color
        titleLabel.attributedText = order.map { Self.titleStyle.attributed($0.statusText, color: PersonalizationColor.textPrimary) }
        let delivery = order?.delivery ?? ""
        deliveryLabel.attributedText = Self.deliveryStyle.attributed(delivery, color: PersonalizationColor.textHint)
        deliveryLabel.isHidden = delivery.isEmpty
    }
}

/// Лента товаров деталей: `PersonalizationOrderProduct` с шагом 4 от края до края экрана, поля 16 — у
/// её содержимого: товары уходят под правый край.
final class OrderProductsRibbon: UIView {

    let scroll = UIScrollView()
    private let row = UIStackView()

    /// Нажатие на товар: его номер. `nil` — товары не нажимаются.
    var onTap: ((Int) -> Void)? {
        didSet { if (oldValue == nil) != (onTap == nil) { applyTaps() } }
    }

    var products: [PersonalizationOrderProduct] {
        row.arrangedSubviews.compactMap { $0 as? PersonalizationOrderProduct }
    }

    init() {
        super.init(frame: .zero)
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = PersonalizationSpacing.sm  // 4
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.addSubview(row)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        let side = PersonalizationSpacing.paddingX  // 16
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: side),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -side),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ items: [PersonalizationOrderItem], quantityText: (Int) -> String?, imageLoader: ((UIImageView, String) -> Void)?) {
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in items {
            let view = PersonalizationOrderProduct(price: item.price, quantityText: quantityText(item.quantity))
            if let url = item.imageUrl, !url.isEmpty {
                view.image.imageView.image = nil
                OrderScreenParts.loadImage(view.image.imageView, url: url, with: imageLoader)
            }
            row.addArrangedSubview(view)
        }
        applyTaps()
    }

    private func applyTaps() {
        for (index, view) in products.enumerated() {
            view.onTap = onTap == nil ? nil : { [weak self] in self?.onTap?(index) }
        }
    }
}
