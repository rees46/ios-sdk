import UIKit

/// Радио с подписью.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Radio with Label (816:14513).
/// Зазор 8, подпись обычного начертания 16/20 (MD) или 14/20 (SM), Text/Primary;
/// у недоступного — Text/Hint.
public final class PersonalizationRadioWithLabel: UIControl {

    public typealias Size = PersonalizationCheckboxWithLabel.Size

    public var text: String? {
        didSet { applyText() }
    }

    public var size: Size {
        didSet { applyText() }
    }

    public var checked: Bool {
        get { radio.checked }
        set {
            radio.checked = newValue
            applyAccessibility()
        }
    }

    public override var isEnabled: Bool {
        didSet {
            radio.isEnabled = isEnabled
            applyText()
            applyAccessibility()
        }
    }

    /// Выбрал пользователь. Снять выбор нажатием нельзя, как и у `PersonalizationRadio`.
    public var onChange: ((Bool) -> Void)?

    private let radio = PersonalizationRadio()
    private let label = UILabel()

    public init(text: String? = nil, checked: Bool = false, size: Size = .md) {
        self.size = size
        super.init(frame: .zero)
        self.text = text
        radio.checked = checked
        setup()
    }

    required init?(coder: NSCoder) {
        self.size = .md
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        let stack = UIStackView(arrangedSubviews: [radio, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])

        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applyText()
        applyAccessibility()
    }

    @objc private func tapped() {
        guard !checked else { return }
        checked = true
        onChange?(true)
        sendActions(for: .valueChanged)
    }

    private func applyText() {
        accessibilityLabel = text
        label.attributedText = text.map {
            size.textStyle.attributed($0, color: isEnabled ? PersonalizationColor.textPrimary : PersonalizationColor.textHint)
        }
    }

    private func applyAccessibility() {
        accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: checked, enabled: isEnabled)
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        PersonalizationTouchArea.contains(point, in: bounds)
    }
}

/// Группа радио: один выбранный вариант из списка.
///
/// Столбец `PersonalizationRadioWithLabel` с шагом 12, как у чекбоксов в фильтрах: в макете
/// группа не нарисована. Выбор хранит сама группа, хост получает его в `onSelected`.
public final class PersonalizationRadioGroup: UIView {

    public struct Item {
        public let id: String
        public let text: String
        public let isEnabled: Bool

        public init(id: String, text: String, isEnabled: Bool = true) {
            self.id = id
            self.text = text
            self.isEnabled = isEnabled
        }
    }

    public var items: [Item] = [] {
        didSet { rebuild() }
    }

    public var size: PersonalizationRadioWithLabel.Size = .md {
        didSet { rows.forEach { $0.size = size } }
    }

    /// Выбранный вариант; `nil` — не выбран ни один.
    public var selectedId: String? {
        didSet { applySelection() }
    }

    /// Выбрал пользователь. Повторное нажатие на выбранный сюда не приходит.
    public var onSelected: ((String) -> Void)?

    private let column = UIStackView()
    private var rows: [PersonalizationRadioWithLabel] = []

    public init(items: [Item] = [], selectedId: String? = nil, size: PersonalizationRadioWithLabel.Size = .md) {
        super.init(frame: .zero)
        self.items = items
        self.selectedId = selectedId
        self.size = size
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.lg  // 12
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        rebuild()
    }

    private func rebuild() {
        rows.forEach { $0.removeFromSuperview() }
        rows = items.map { item in
            let row = PersonalizationRadioWithLabel(text: item.text, checked: item.id == selectedId, size: size)
            row.isEnabled = item.isEnabled
            row.onChange = { [weak self] _ in
                self?.selectedId = item.id
                self?.onSelected?(item.id)
            }
            column.addArrangedSubview(row)
            return row
        }
    }

    private func applySelection() {
        for (item, row) in zip(items, rows) { row.checked = item.id == selectedId }
    }
}
