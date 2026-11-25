import UIKit

/// Товар заказа: картинка с количеством и цена.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Order/Product preview (669:19563). Ширина 100,
/// картинка 100x100 радиус 8, бейдж secondary SM в 4 от левого и нижнего краёв, через 4 цена 16/24
/// полужирная. Картинку хост грузит сам в `image.imageView`.
///
/// Нажимается, только если задан `onTap`: без него касания проходят к карточке заказа.
public final class PersonalizationOrderProduct: UIControl {

    public static let width: CGFloat = 100

    /// Изображение: хост грузит картинку в `image.imageView`.
    public let image = PersonalizationProductImage()

    /// Количество строкой хоста — «2 pcs». `nil` или пустая — без бейджа.
    public var quantityText: String? {
        didSet { applyTexts() }
    }

    public var price: String? {
        didSet { applyTexts() }
    }

    public var onTap: (() -> Void)? {
        didSet { applyAccessibility() }
    }

    private let badge = PersonalizationBadge(size: .sm, view: .secondary)
    private let priceLabel = UILabel()

    public init(price: String? = nil, quantityText: String? = nil) {
        super.init(frame: .zero)
        self.price = price
        self.quantityText = quantityText
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        image.layer.cornerRadius = PersonalizationRadius.buttonSm  // 8
        priceLabel.numberOfLines = 0
        let column = UIStackView(arrangedSubviews: [image, priceLabel])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.sm  // 4
        column.isUserInteractionEnabled = false
        badge.isUserInteractionEnabled = false
        for view in [column, badge] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let inset = PersonalizationSpacing.sm  // 4
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.width),
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            badge.leadingAnchor.constraint(equalTo: image.leadingAnchor, constant: inset),
            badge.trailingAnchor.constraint(lessThanOrEqualTo: image.trailingAnchor, constant: -inset),
            badge.bottomAnchor.constraint(equalTo: image.bottomAnchor, constant: -inset)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applyTexts()
        applyAccessibility()
    }

    @objc private func tapped() {
        onTap?()
    }

    private func applyTexts() {
        badge.text = quantityText
        badge.isHidden = (quantityText ?? "").isEmpty
        priceLabel.attributedText = price.map {
            PersonalizationTypography.baseEmphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        applyAccessibility()
    }

    private func applyAccessibility() {
        accessibilityLabel = [quantityText, price].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        accessibilityTraits = onTap == nil ? .staticText : .button
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        onTap != nil && super.point(inside: point, with: event)
    }
}
