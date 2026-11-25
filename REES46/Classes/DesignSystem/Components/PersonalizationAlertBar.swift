import UIKit

/// Предупреждение у нижнего края экрана: иконка, текст и крестик.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Modal/Template/Subscription alert (730:17478).
/// Плашка `PersonalizationModalBar` с шагом 8: иконка `exclamation-circle` 48 Semantic/Warning
/// Heavy, текст 16/24 Text/Secondary, крестик 32 Text/Secondary. Иконка и крестик — с прозрачностью
/// слоя 65%, текст — без неё.
///
/// В макете она тёмная в обеих темах, поэтому тема вью всегда тёмная.
public final class PersonalizationAlertBar: UIView {

    private static let iconSide: CGFloat = 48
    private static let closeSide: CGFloat = 32
    private static let iconOpacity: CGFloat = 0.65

    public var text: String? {
        didSet { applyText() }
    }

    public var onClose: (() -> Void)?

    /// Подпись крестика для VoiceOver.
    public var closeLabel: String? = "Close" {
        didSet { closeButton.accessibilityLabel = closeLabel }
    }

    private let bar = PersonalizationModalBar()
    private let iconView = UIImageView(image: PersonalizationIcons.exclamationCircle)
    private let label = UILabel()
    private let closeButton = PersonalizationIconControl(icon: PersonalizationIcons.cross, side: closeSide)

    public init(text: String? = nil, onClose: (() -> Void)? = nil) {
        super.init(frame: .zero)
        self.text = text
        self.onClose = onClose
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        overrideUserInterfaceStyle = .dark

        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = PersonalizationColor.semanticWarningHeavy
        iconView.alpha = Self.iconOpacity
        label.numberOfLines = 0
        label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        closeButton.tintColor = PersonalizationColor.textSecondary
        closeButton.alpha = Self.iconOpacity
        closeButton.accessibilityLabel = closeLabel
        closeButton.onTap = { [weak self] in self?.onClose?() }

        bar.stack.alignment = .top
        bar.stack.spacing = PersonalizationSpacing.md  // 8
        bar.content = [iconView, label, closeButton]
        bar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bar)
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: Self.iconSide),
            iconView.heightAnchor.constraint(equalToConstant: Self.iconSide),
            bar.topAnchor.constraint(equalTo: topAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyText()
    }

    private func applyText() {
        label.attributedText = text.map {
            PersonalizationTypography.baseDefault.attributed($0, color: PersonalizationColor.textSecondary)
        }
    }
}
