import UIKit

/// Группа кнопок (сегментированный переключатель).
///
/// Источник: Figma Mobile SDK UI Kit, секция Button Group (185:5253):
/// фрейм Base Button (185:5315) — сегмент, Base (652:11207) — сама группа.
/// Матрица: 2 размера x 2 вида x сегменты с иконкой или с подписью.
///
/// Число сегментов не ограничено.
public final class PersonalizationButtonGroup: UIView {

    public enum Size {
        case md, sm

        /// Скругление сегмента.
        var cornerRadius: CGFloat {
            switch self {
            case .md: return PersonalizationRadius.segmentedMd  // 8
            case .sm: return PersonalizationRadius.segmentedSm  // 6
            }
        }

        /// Скругление самой группы.
        var groupRadius: CGFloat {
            switch self {
            case .md: return PersonalizationRadius.buttonMd  // 10
            case .sm: return PersonalizationRadius.buttonSm  // 8
            }
        }

        /// Отступ сегмента: 6 в MD и 2 в SM, обоих значений нет в шкале спейсингов.
        var padding: CGFloat {
            switch self {
            case .md: return 6
            case .sm: return 2
            }
        }

        /// Горизонтальный отступ сегмента с подписью.
        var textPadding: CGFloat {
            switch self {
            case .md: return PersonalizationSpacing.xl  // 16
            case .sm: return PersonalizationSpacing.lg  // 12
            }
        }

        var iconSize: CGFloat {
            switch self {
            case .md: return 24
            case .sm: return 20
            }
        }

        /// Подпись: 16/24 у MD, 14/24 у SM — кегль SM, интерлиньяж Base, как у кнопки.
        var textStyle: PersonalizationTextStyle { self == .md ? PersonalizationButton.Size.md.textStyle : PersonalizationButton.Size.sm.textStyle }
    }

    /// Вид активного сегмента: primary — Brand/Primary со светлым содержимым,
    /// secondary — Button/Secondary Focus с Text/Primary.
    public enum View {
        case primary, secondary

        var activeBackground: UIColor {
            switch self {
            case .primary: return PersonalizationColor.brandPrimary
            case .secondary: return PersonalizationColor.buttonSecondaryFocus
            }
        }

        var activeForeground: UIColor {
            switch self {
            case .primary: return PersonalizationColor.textLightPrimary
            case .secondary: return PersonalizationColor.textPrimary
            }
        }
    }

    /// Сегмент группы: иконка или подпись.
    ///
    /// `activeIcon` — иконка выбранного сегмента. В макете Grid оставляет ту же
    /// иконку, а List подменяет её на залитую, поэтому это отдельное поле.
    public struct Item {
        public let icon: UIImage?
        public let activeIcon: UIImage?
        /// Подпись сегмента. `nil` — сегмент с иконкой.
        public let text: String?
        /// Подпись сегмента с иконкой для VoiceOver.
        public let accessibilityLabel: String?

        public init(icon: UIImage?, activeIcon: UIImage? = nil, accessibilityLabel: String? = nil) {
            self.icon = icon
            self.activeIcon = activeIcon ?? icon
            self.text = nil
            self.accessibilityLabel = accessibilityLabel
        }

        public init(text: String) {
            self.icon = nil
            self.activeIcon = nil
            self.text = text
            self.accessibilityLabel = text
        }
    }

    public var size: Size = .md {
        didSet { rebuild() }
    }

    public var view: View = .primary {
        didSet { applySelection() }
    }

    public var items: [Item] = [] {
        didSet {
            if selectedIndex >= items.count { selectedIndex = 0 }
            rebuild()
        }
    }

    public var selectedIndex: Int = 0 {
        didSet { applySelection() }
    }

    /// Сегменты делят ширину группы поровну — группа во всю ширину, как вкладки экрана заказов
    /// (Current / Finished). `false` — каждый сегмент по своему содержимому.
    public var fillsWidth = false {
        didSet { stack.distribution = fillsWidth ? .fillEqually : .fill }
    }

    /// Зовётся при выборе сегмента пользователем.
    public var onSelected: ((Int) -> Void)?

    private let stack = UIStackView()
    private var segments: [Segment] = []

    public init(items: [Item] = [], size: Size = .md, view: View = .primary) {
        super.init(frame: .zero)
        self.items = items
        self.size = size
        self.view = view
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        clipsToBounds = true
        backgroundColor = PersonalizationColor.buttonSecondary

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.xs  // 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let inset = PersonalizationSpacing.xs  // 2
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset)
        ])

        rebuild()
    }

    private func rebuild() {
        segments.forEach { $0.removeFromSuperview() }
        layer.cornerRadius = size.groupRadius
        segments = items.enumerated().map { index, item in
            let segment = Segment(item: item, size: size)
            segment.tag = index
            segment.addTarget(self, action: #selector(segmentTapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(segment)
            return segment
        }
        applySelection()
    }

    @objc private func segmentTapped(_ sender: UIControl) {
        selectedIndex = sender.tag
        onSelected?(sender.tag)
    }

    private func applySelection() {
        for (index, segment) in segments.enumerated() {
            let active = index == selectedIndex
            segment.show(
                active: active,
                background: active ? view.activeBackground : PersonalizationColor.backgroundTransparent,
                foreground: active ? view.activeForeground : PersonalizationColor.textHint
            )
        }
    }

    /// Сегмент: скруглённая площадка с иконкой или подписью по центру.
    private final class Segment: UIControl {

        private let item: Item
        private let size: Size
        private let iconView = UIImageView()
        private let label = UILabel()

        init(item: Item, size: Size) {
            self.item = item
            self.size = size
            super.init(frame: .zero)
            clipsToBounds = true
            layer.cornerRadius = size.cornerRadius
            isAccessibilityElement = true
            accessibilityLabel = item.accessibilityLabel

            let content: UIView = item.text == nil ? iconView : label
            content.translatesAutoresizingMaskIntoConstraints = false
            addSubview(content)
            let horizontal = item.text == nil ? size.padding : size.textPadding
            NSLayoutConstraint.activate([
                content.topAnchor.constraint(equalTo: topAnchor, constant: size.padding),
                content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -size.padding),
                content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontal),
                content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontal)
            ])
            if item.text == nil {
                iconView.contentMode = .scaleAspectFit
                NSLayoutConstraint.activate([
                    iconView.widthAnchor.constraint(equalToConstant: size.iconSize),
                    iconView.heightAnchor.constraint(equalToConstant: size.iconSize)
                ])
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func show(active: Bool, background: UIColor, foreground: UIColor) {
            backgroundColor = background
            iconView.image = active ? item.activeIcon : item.icon
            iconView.tintColor = foreground
            label.attributedText = item.text.map {
                size.textStyle.attributed($0, color: foreground, alignment: .center, lineBreak: .byTruncatingTail)
            }
            accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: active)
        }
    }
}
