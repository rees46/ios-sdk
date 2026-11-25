import UIKit

/// Товар, о котором отзыв: картинка, бренд и название.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Reviewed product (708:11004). Ряд с шагом 12:
/// картинка 120x120 радиус Button LG и колонка с шагом 2 — бренд 12/16 Text/Hint и название 14/20
/// Text/Primary с переносом. Картинку хост грузит сам в `image.imageView`.
///
/// Нажимается, только если задан `onTap`.
public final class PersonalizationReviewedProduct: UIControl {

    private static let imageSide: CGFloat = 120

    /// Изображение: хост грузит картинку в `image.imageView`.
    public let image = PersonalizationProductImage()

    /// Бренд. `nil` или пустой — без него.
    public var brand: String? {
        didSet { applyTexts() }
    }

    public var name: String? {
        didSet { applyTexts() }
    }

    public var onTap: (() -> Void)? {
        didSet { applyTexts() }
    }

    /// Названо ли в карточке хоть что-то.
    var isEmpty: Bool { (brand ?? "").isEmpty && (name ?? "").isEmpty }

    /// Бренд или название поменялись.
    var onContentChange: (() -> Void)?

    private let brandLabel = UILabel()
    private let nameLabel = UILabel()

    public init(brand: String? = nil, name: String? = nil) {
        super.init(frame: .zero)
        self.brand = brand
        self.name = name
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        image.layer.cornerRadius = PersonalizationRadius.buttonLg  // 12
        brandLabel.numberOfLines = 0
        nameLabel.numberOfLines = 0
        let texts = UIStackView(arrangedSubviews: [brandLabel, nameLabel])
        texts.axis = .vertical
        texts.spacing = PersonalizationSpacing.xs  // 2
        let row = UIStackView(arrangedSubviews: [image, texts])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = PersonalizationSpacing.lg  // 12
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: Self.imageSide),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applyTexts()
    }

    @objc private func tapped() {
        onTap?()
    }

    private func applyTexts() {
        brandLabel.attributedText = brand.map {
            PersonalizationTypography.xsDefault.attributed($0, color: PersonalizationColor.textHint)
        }
        brandLabel.isHidden = (brand ?? "").isEmpty
        nameLabel.attributedText = name.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textPrimary)
        }
        nameLabel.isHidden = (name ?? "").isEmpty
        accessibilityLabel = [brand, name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        accessibilityTraits = onTap == nil ? .staticText : .button
        onContentChange?()
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        onTap != nil && super.point(inside: point, with: event)
    }
}
