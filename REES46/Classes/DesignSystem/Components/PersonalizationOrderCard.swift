import UIKit

/// Карточка заказа: состояние, способ доставки, товары и кнопка.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Order/Order info (669:19592). Рамка 1 внутри
/// Line/Generic, радиус Card, без заливки, поля 12/16/16/16 от рамки, шаг 12. Шапка — полоса 4 цвета
/// состояния и через 12 заголовок 20/28 полужирный и доставка 16/20. Товары — лента
/// `PersonalizationOrderProduct` с шагом 4: начинается с поля карточки и уходит под её рамку.
/// Кнопка primary MD во всю ширину.
///
/// Ленты без товаров, доставки и кнопки без подписи или обработчика нет. Картинки товаров адресом
/// хост грузит сам в `imageLoader`.
public final class PersonalizationOrderCard: UIView {

    /// Цвет полосы: neutral — Neutral Subtle, остальные — основной цвет Semantic.
    public enum Status {
        case neutral, info, success, warning, danger

        var color: UIColor {
            switch self {
            case .neutral: return PersonalizationColor.neutralSubtle
            case .info: return PersonalizationColor.semanticInfo
            case .success: return PersonalizationColor.semanticSuccess
            case .warning: return PersonalizationColor.semanticWarning
            case .danger: return PersonalizationColor.semanticDanger
            }
        }
    }

    /// Товар заказа.
    public struct Product {
        public let image: PersonalizationImageSource?
        /// Количество строкой хоста — «2 pcs».
        public let quantityText: String?
        public let price: String?

        public init(image: PersonalizationImageSource? = nil, quantityText: String? = nil, price: String? = nil) {
            self.image = image
            self.quantityText = quantityText
            self.price = price
        }
    }

    public var status: Status = .neutral {
        didSet { bar.backgroundColor = status.color }
    }

    public var title: String? {
        didSet { applyTexts() }
    }

    /// Способ доставки. `nil` или пустой — без него.
    public var delivery: String? {
        didSet { applyTexts() }
    }

    public var products: [Product] = [] {
        didSet { rebuildProducts() }
    }

    /// Подпись кнопки. `nil` или пустая — без кнопки.
    public var actionText: String? {
        didSet { applyAction() }
    }

    /// Загружает картинку товара по адресу.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { rebuildProducts() }
    }

    public var onAction: (() -> Void)? {
        didSet { applyAction() }
    }

    /// Нажатие на карточку — не на товар и не на кнопку.
    public var onTap: (() -> Void)? {
        didSet { tap.isEnabled = onTap != nil }
    }

    /// Нажатие на товар: его номер. `nil` — товар нажимается вместе с карточкой.
    public var onProductTap: ((Int) -> Void)? {
        didSet { if (oldValue == nil) != (onProductTap == nil) { applyProductTaps() } }
    }

    // Интерлиньяж заголовка и доставки меньше ступени, как в макете.
    private static let titleStyle = PersonalizationTextStyle(size: 20, lineHeight: 28, tracking: 0, weight: .semibold)
    private static let deliveryStyle = PersonalizationTextStyle(size: 16, lineHeight: 20, tracking: 0, weight: .regular)
    private static let barWidth: CGFloat = 4
    /// Рамка занимает место внутри карточки: поля отсчитываются от неё.
    private static let border: CGFloat = 1

    private let bar = UIView()
    private let titleLabel = UILabel()
    private let deliveryLabel = UILabel()
    private let scroll = UIScrollView()
    private let productsRow = UIStackView()
    private let button = PersonalizationButton(size: .md, view: .primary)
    private let buttonRow = UIView()
    private let tap = UITapGestureRecognizer()

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        clipsToBounds = true
        layer.cornerRadius = PersonalizationRadius.card  // 16
        layer.borderWidth = Self.border
        applyBorder()

        bar.backgroundColor = status.color
        bar.layer.cornerRadius = Self.barWidth / 2
        titleLabel.numberOfLines = 0
        deliveryLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        let texts = UIStackView(arrangedSubviews: [titleLabel, deliveryLabel])
        texts.axis = .vertical
        let heading = UIView()
        for view in [bar, texts] {
            view.translatesAutoresizingMaskIntoConstraints = false
            heading.addSubview(view)
        }

        productsRow.axis = .horizontal
        productsRow.alignment = .top
        productsRow.spacing = PersonalizationSpacing.sm  // 4
        productsRow.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.addSubview(productsRow)

        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        buttonRow.addSubview(button)

        let column = UIStackView(arrangedSubviews: [heading, scroll, buttonRow])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.lg  // 12
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)

        let side = PersonalizationSpacing.paddingX + Self.border  // 16
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor, constant: PersonalizationSpacing.lg + Self.border),  // 12
            column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -PersonalizationSpacing.paddingY - Self.border),  // 16
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.topAnchor.constraint(equalTo: heading.topAnchor),
            bar.bottomAnchor.constraint(equalTo: heading.bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: heading.leadingAnchor, constant: side),
            bar.widthAnchor.constraint(equalToConstant: Self.barWidth),
            texts.topAnchor.constraint(equalTo: heading.topAnchor),
            texts.bottomAnchor.constraint(equalTo: heading.bottomAnchor),
            texts.leadingAnchor.constraint(equalTo: bar.trailingAnchor, constant: PersonalizationSpacing.lg),  // 12
            texts.trailingAnchor.constraint(equalTo: heading.trailingAnchor, constant: -side),
            // Лента от края до края карточки: поля — у её содержимого, товары уходят под рамку.
            productsRow.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            productsRow.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            productsRow.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: side),
            productsRow.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -side),
            productsRow.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            button.topAnchor.constraint(equalTo: buttonRow.topAnchor),
            button.bottomAnchor.constraint(equalTo: buttonRow.bottomAnchor),
            button.leadingAnchor.constraint(equalTo: buttonRow.leadingAnchor, constant: side),
            button.trailingAnchor.constraint(equalTo: buttonRow.trailingAnchor, constant: -side)
        ])

        tap.addTarget(self, action: #selector(cardTapped))
        tap.delegate = self
        tap.isEnabled = false
        addGestureRecognizer(tap)
        applyTexts()
        rebuildProducts()
        applyAction()
    }

    @objc private func cardTapped() { onTap?() }
    @objc private func actionTapped() { onAction?() }

    private func applyTexts() {
        titleLabel.attributedText = title.map { Self.titleStyle.attributed($0, color: PersonalizationColor.textPrimary) }
        deliveryLabel.attributedText = delivery.map { Self.deliveryStyle.attributed($0, color: PersonalizationColor.textPrimary) }
        deliveryLabel.isHidden = (delivery ?? "").isEmpty
    }

    private func rebuildProducts() {
        productsRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for product in products {
            let view = PersonalizationOrderProduct(price: product.price, quantityText: product.quantityText)
            product.image?.show(in: view.image.imageView, loader: imageLoader)
            productsRow.addArrangedSubview(view)
        }
        scroll.isHidden = products.isEmpty
        applyProductTaps()
    }

    private func applyProductTaps() {
        for (index, view) in productsRow.arrangedSubviews.enumerated() {
            (view as? PersonalizationOrderProduct)?.onTap = onProductTap == nil ? nil : { [weak self] in self?.onProductTap?(index) }
        }
    }

    private func applyAction() {
        button.text = actionText
        buttonRow.isHidden = onAction == nil || (actionText ?? "").isEmpty
    }

    private func applyBorder() {
        layer.borderColor = PersonalizationColor.lineGeneric.resolvedColor(with: traitCollection).cgColor
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // cgColor не переключается на смену темы сам.
        applyBorder()
    }
}

extension PersonalizationOrderCard: UIGestureRecognizerDelegate {
    /// Касание кнопки и товара — их: нажатие на карточку тогда не начинается.
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var current = touch.view
        while let view = current, view !== self {
            if view is UIControl { return false }
            current = view.superview
        }
        return true
    }
}
