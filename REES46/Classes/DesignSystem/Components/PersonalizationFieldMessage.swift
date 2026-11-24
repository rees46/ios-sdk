import UIKit

/// Сообщение под полем: пояснение или текст ошибки.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Message (665:14927): обычное начертание 18/24,
/// 16/20 и 14/16, сверху поле 4. Обычное — Text/Secondary, ошибка — Semantic/Danger,
/// выключенное — Text/Hint.
///
/// `PersonalizationInputField` ставит его сам по своему `message`.
public final class PersonalizationFieldMessage: UIView {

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
            label.topAnchor.constraint(equalTo: topAnchor, constant: PersonalizationSpacing.sm),  // 4
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyText()
    }

    private func applyText() {
        label.attributedText = text.map { size.captionStyle(.regular).attributed($0, color: state.textColor) }
    }
}
