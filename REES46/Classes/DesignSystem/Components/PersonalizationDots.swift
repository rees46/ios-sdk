import UIKit

/// Точки-индикатор карусели.
///
/// Источник: Figma Mobile SDK UI Kit, секция Navigation (90:660),
/// символы Dots (90:669) и Dot (90:685).
/// В макете нарисовано пять точек, число вынесено в API.
/// Вид: круглые 16 с шагом 12 (по умолчанию) или полоски 24x4 с шагом 4 — как в галерее товара и
/// просмотре фото. Неактивные: круглые Line/Generic, полоски Semantic/Neutral Subtle, поверх тёмного
/// (`onDark`, просмотр фото) те и другие Text/Light Hint.
public final class PersonalizationDots: UIView {

    public enum View {
        /// Круглые 16, шаг 12, ряд высотой 32.
        case round
        /// Полоски 24x4, шаг 4, ряд высотой 20.
        case bar

        var size: CGSize {
            self == .bar ? CGSize(width: 24, height: 4) : CGSize(width: 16, height: 16)
        }

        var gap: CGFloat {
            self == .bar ? PersonalizationSpacing.sm : PersonalizationSpacing.lg  // 4, 12
        }

        var inactiveColor: UIColor {
            self == .bar ? PersonalizationColor.neutralSubtle : PersonalizationColor.lineGeneric
        }
    }

    public var count: Int = 0 {
        didSet {
            if selectedIndex >= count { selectedIndex = 0 }
            rebuild()
        }
    }

    public var selectedIndex: Int = 0 {
        didSet { applySelection() }
    }

    public var view: View = .round {
        didSet { if oldValue != view { rebuild() } }
    }

    /// Точки стоят поверх тёмного.
    public var onDark: Bool = false {
        didSet { applySelection() }
    }

    private let stack = UIStackView()
    private var dots: [UIView] = []

    public init(count: Int = 0, selectedIndex: Int = 0, view: View = .round) {
        super.init(frame: .zero)
        self.count = count
        self.selectedIndex = selectedIndex
        self.view = view
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stack.axis = .horizontal
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let vertical = PersonalizationSpacing.md  // 8
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: vertical),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vertical),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])

        rebuild()
    }

    private func rebuild() {
        dots.forEach { $0.removeFromSuperview() }
        dots = []
        stack.spacing = view.gap
        for _ in 0..<max(0, count) {
            let dot = UIView()
            dot.layer.cornerRadius = view.size.height / 2
            dot.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: view.size.width),
                dot.heightAnchor.constraint(equalToConstant: view.size.height)
            ])
            stack.addArrangedSubview(dot)
            dots.append(dot)
        }
        applySelection()
    }

    private func applySelection() {
        let inactive = onDark ? PersonalizationColor.textLightHint : view.inactiveColor
        for (index, dot) in dots.enumerated() {
            dot.backgroundColor = index == selectedIndex ? PersonalizationColor.brandPrimary : inactive
        }
    }
}
