import UIKit

/// Состояние подписи и сообщения поля: обычное, ошибка, поле выключено.
public enum PersonalizationFieldState {
    case normal, danger, disabled

    var textColor: UIColor {
        switch self {
        case .normal: return PersonalizationColor.textSecondary
        case .danger: return PersonalizationColor.semanticDanger
        case .disabled: return PersonalizationColor.textHint
        }
    }
}

/// Подпись над полем.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Label (665:14922): Medium 18/24, 16/20 и 14/16,
/// снизу поле 8. Обычная — Text/Secondary, ошибка — Semantic/Danger, выключенная — Text/Hint.
///
/// `PersonalizationInputField` ставит её сам по своему `label`; отдельно она нужна над чужим
/// контролом — группой радио или набором тегов.
public final class PersonalizationFieldLabel: UIView {

    public typealias Size = PersonalizationInputField.Size

    public var text: String? {
        didSet { applyText() }
    }

    public var size: Size {
        didSet { applyText() }
    }

    public var state: PersonalizationFieldState {
        didSet { applyText() }
    }

    private let label = UILabel()

    public init(text: String? = nil, size: Size = .md, state: PersonalizationFieldState = .normal) {
        self.text = text
        self.size = size
        self.state = state
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.size = .md
        self.state = .normal
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        label.numberOfLines = 0
        label.setContentHuggingPriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -PersonalizationSpacing.md),  // 8
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyText()
    }

    private func applyText() {
        label.attributedText = text.map { size.captionStyle(.medium).attributed($0, color: state.textColor) }
    }
}
