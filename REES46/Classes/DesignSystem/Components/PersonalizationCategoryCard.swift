import UIKit

/// Карточка категории: квадратная картинка и название.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Catalog category (734:21084). Занимает
/// отведённую ширину: картинка 1:1 радиус Button MD, через 4 название 16/24 полужирное с переносом.
/// Картинку хост грузит сам в `image.imageView`.
public final class PersonalizationCategoryCard: UIControl {

    /// Изображение: хост грузит картинку в `image.imageView`.
    public let image = PersonalizationProductImage()

    public var title: String? {
        didSet { applyTitle() }
    }

    public var onTap: (() -> Void)? {
        didSet { applyTitle() }
    }

    private let label = UILabel()

    public init(title: String? = nil, onTap: (() -> Void)? = nil) {
        super.init(frame: .zero)
        self.title = title
        self.onTap = onTap
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        image.layer.cornerRadius = PersonalizationRadius.buttonMd  // 10
        label.numberOfLines = 0
        let column = UIStackView(arrangedSubviews: [image, label])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.sm  // 4
        column.isUserInteractionEnabled = false
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applyTitle()
    }

    @objc private func tapped() {
        onTap?()
    }

    private func applyTitle() {
        label.attributedText = title.map {
            PersonalizationTypography.baseEmphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        accessibilityLabel = title
        accessibilityTraits = onTap == nil ? .staticText : .button
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        onTap != nil && super.point(inside: point, with: event)
    }
}
