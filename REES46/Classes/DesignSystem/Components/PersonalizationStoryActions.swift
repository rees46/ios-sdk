import UIKit

/// Кнопки плеера сторис API v3 (`reactions.md`): «Нравится», «Не нравится» и «Сохранить» —
/// столбиком у правого края над низом слайда, как в вебе (`stories-actions`): круг 40 с
/// подложкой чёрный 25%, иконка 22 контуром цвета `action_color`, нажатая — заливкой цвета
/// `action_active_color` (без цветов темы — белый и #FD7C50 веба). Включение каждой — в теме
/// блока (`PersonalizationStoriesSettings.actions`).
///
/// Касание кнопки — её: страница не листает слайд и не ставит паузу удержанием, свайп закрытия
/// с неё не начинается. Пустые места столбика касаний не берут.
final class PersonalizationStoryActionBar: UIView {

    static let side: CGFloat = 40
    static let spacing: CGFloat = 10
    /// От правого края безопасной зоны и от её низа — как `right: 12px; bottom: 120px` веба.
    static let trailingInset: CGFloat = 12
    static let bottomInset: CGFloat = 120

    static let defaultColor = UIColor.white
    static let defaultActiveColor = UIColor(red: 0xFD / 255, green: 0x7C / 255, blue: 0x50 / 255, alpha: 1)

    /// Нажата кнопка.
    var onTap: ((PersonalizationStoryAction) -> Void)?

    private(set) var buttons: [PersonalizationStoryActionButton] = []

    init(actions: [PersonalizationStoryAction], color: UIColor?, activeColor: UIColor?, texts: PersonalizationStoriesTexts) {
        super.init(frame: .zero)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = Self.spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        buttons = actions.map { action in
            let button = PersonalizationStoryActionButton(
                action: action,
                color: color ?? Self.defaultColor,
                activeColor: activeColor ?? Self.defaultActiveColor
            )
            button.accessibilityLabel = Self.label(of: action, texts)
            button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(button)
            return button
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Состояние кнопок — по кампании: `reaction` и `favorite`.
    func update(_ story: PersonalizationStory) {
        buttons.forEach { $0.isActive = $0.action.isActive(for: story) }
    }

    func button(_ action: PersonalizationStoryAction) -> PersonalizationStoryActionButton? {
        buttons.first { $0.action == action }
    }

    @objc private func tapped(_ sender: PersonalizationStoryActionButton) {
        onTap?(sender.action)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self || hit is UIStackView ? nil : hit
    }

    static func label(of action: PersonalizationStoryAction, _ texts: PersonalizationStoriesTexts) -> String? {
        switch action {
        case .like: return texts.likeLabel
        case .dislike: return texts.dislikeLabel
        case .save: return texts.saveLabel
        }
    }

    /// Иконка кнопки: контур — не нажата, заливка — нажата. Символы системы.
    static func icon(_ action: PersonalizationStoryAction, active: Bool, pointSize: CGFloat = 18) -> UIImage? {
        let name: String
        switch action {
        case .like: name = "heart"
        case .dislike: name = "hand.thumbsdown"
        case .save: name = "bookmark"
        }
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        return UIImage(systemName: active ? name + ".fill" : name, withConfiguration: configuration)?
            .withRenderingMode(.alwaysTemplate)
    }
}

/// Одна кнопка плеера: переключатель, нажатое состояние — `isActive`.
final class PersonalizationStoryActionButton: UIControl {

    let action: PersonalizationStoryAction
    private let color: UIColor
    private let activeColor: UIColor
    private let icon = UIImageView()

    var isActive = false {
        didSet { apply() }
    }

    override var isHighlighted: Bool {
        didSet { icon.alpha = isHighlighted ? 0.5 : 1 }
    }

    init(action: PersonalizationStoryAction, color: UIColor, activeColor: UIColor) {
        self.action = action
        self.color = color
        self.activeColor = activeColor
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 0, alpha: 0.25)
        layer.cornerRadius = PersonalizationStoryActionBar.side / 2
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: PersonalizationStoryActionBar.side),
            heightAnchor.constraint(equalToConstant: PersonalizationStoryActionBar.side),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        isAccessibilityElement = true
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Цвет иконки сейчас.
    var iconColor: UIColor { isActive ? activeColor : color }

    private func apply() {
        icon.image = PersonalizationStoryActionBar.icon(action, active: isActive)
        icon.tintColor = iconColor
        var traits: UIAccessibilityTraits = .button
        if #available(iOS 17.0, *) { traits.insert(.toggleButton) }
        if isActive { traits.insert(.selected) }
        accessibilityTraits = traits
    }
}
