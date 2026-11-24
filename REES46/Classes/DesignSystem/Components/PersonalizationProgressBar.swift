import UIKit

/// Полоса прогресса.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Progress/Bar (700:15455). Высота 8, радиус 8
/// (Button SM), дорожка Line/Generic Subtle, заливка Semantic/Info. В макете нарисованы десять
/// сегментов без зазоров — здесь заливка непрерывная.
public final class PersonalizationProgressBar: UIView {

    public static let height: CGFloat = 8

    private static let animationDuration: TimeInterval = 0.25

    /// Доля от 0 до 1; лишнее отсекается.
    public var value: CGFloat {
        didSet { applyValue() }
    }

    private let fill = UIView()

    public init(value: CGFloat = 0) {
        self.value = value
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.value = 0
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        clipsToBounds = true
        backgroundColor = PersonalizationColor.lineGenericSubtle
        fill.backgroundColor = PersonalizationColor.semanticInfo
        addSubview(fill)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .vertical)
        isAccessibilityElement = true
        accessibilityTraits = .updatesFrequently
        applyValue()
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.height)
    }

    /// Ставит долю, при `animated` заливка доезжает до неё.
    public func setValue(_ value: CGFloat, animated: Bool) {
        guard animated, window != nil else {
            self.value = value
            return
        }
        layoutIfNeeded()
        UIView.animate(withDuration: Self.animationDuration) {
            self.value = value
            self.layoutIfNeeded()
        }
    }

    private var fraction: CGFloat { value.isFinite ? min(max(value, 0), 1) : 0 }

    private func applyValue() {
        setNeedsLayout()
        accessibilityValue = "\(Int((fraction * 100).rounded()))%"
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        // Радиус 8 при высоте 8 — пилюля: больше половины высоты скругление не бывает.
        layer.cornerRadius = min(PersonalizationRadius.buttonSm, bounds.height / 2)
        let width = bounds.width * fraction
        let fromRight = effectiveUserInterfaceLayoutDirection == .rightToLeft
        fill.frame = CGRect(x: fromRight ? bounds.width - width : 0, y: 0, width: width, height: bounds.height)
    }
}
