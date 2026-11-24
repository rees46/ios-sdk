import UIKit

/// Заголовок раздела экрана.
///
/// Источник: Figma Mobile SDK UI Kit, компонент _Title/Section (679:21932). Заголовок 20/32
/// полужирный Text/Primary, через 4 — необязательная кнопка «показать все»: ghost SM
/// с `angle-large-right`. Подпись кнопки задаёт хост.
public final class PersonalizationSectionTitle: UIView {

    public var text: String? {
        didSet { applyText() }
    }

    /// Подпись кнопки «показать все». `nil` или пустая — без кнопки.
    public var showAllText: String? {
        didSet { applyText() }
    }

    public var onShowAll: (() -> Void)?

    private let label = UILabel()
    private let button = PersonalizationButton(size: .sm, view: .ghost, iconEnd: PersonalizationIcons.angleLargeRight)

    public init(text: String? = nil, showAllText: String? = nil, onShowAll: (() -> Void)? = nil) {
        super.init(frame: .zero)
        self.text = text
        self.showAllText = showAllText
        self.onShowAll = onShowAll
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        label.numberOfLines = 0
        label.accessibilityTraits = .header
        // Свободную ширину забирает заголовок, кнопка остаётся своего размера.
        label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.addTarget(self, action: #selector(showAllTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [label, button])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.sm  // 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyText()
    }

    @objc private func showAllTapped() {
        onShowAll?()
    }

    private func applyText() {
        label.attributedText = text.map {
            PersonalizationTypography.xlEmphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        button.text = showAllText
        button.isHidden = (showAllText ?? "").isEmpty
    }
}
