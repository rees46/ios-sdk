import UIKit

/// Карточка покупателя: аватар, имя, подробности и правка.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/User profile (679:23856). Ряд с шагом 16:
/// аватар LG, имя 20/32 полужирное и подробности 14/20 Text/Hint, кнопка-иконка ghost MD
/// `pen-paper`. Без `onEdit` кнопки нет.
public final class PersonalizationProfileCard: UIView {

    /// Аватар: инициалы, картинка и фон задаются на нём.
    public let avatar = PersonalizationAvatar(size: .lg)

    public var name: String? {
        didSet { applyTexts() }
    }

    /// Подробности под именем — телефон, почта. `nil` или пустые — без них.
    public var details: String? {
        didSet { applyTexts() }
    }

    /// Нажатие на правку. `nil` — без кнопки.
    public var onEdit: (() -> Void)? {
        didSet { editButton.isHidden = onEdit == nil }
    }

    /// Подпись кнопки для VoiceOver.
    public var editLabel: String? = "Edit" {
        didSet { editButton.accessibilityLabel = editLabel }
    }

    private let nameLabel = UILabel()
    private let detailsLabel = UILabel()
    private let editButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.penPaper)

    public init(name: String? = nil, details: String? = nil) {
        super.init(frame: .zero)
        self.name = name
        self.details = details
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        nameLabel.numberOfLines = 0
        detailsLabel.numberOfLines = 0
        let texts = UIStackView(arrangedSubviews: [nameLabel, detailsLabel])
        texts.axis = .vertical
        for label in [nameLabel, detailsLabel] {
            label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        }
        editButton.isHidden = true
        editButton.accessibilityLabel = editLabel
        editButton.addTarget(self, action: #selector(editTapped), for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [avatar, texts, editButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = PersonalizationSpacing.xl  // 16
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyTexts()
    }

    @objc private func editTapped() { onEdit?() }

    private func applyTexts() {
        nameLabel.attributedText = name.map {
            PersonalizationTypography.xlEmphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        detailsLabel.attributedText = details.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textHint)
        }
        detailsLabel.isHidden = (details ?? "").isEmpty
    }
}
