import UIKit

/// Поле кода подтверждения из SMS: по ячейке на цифру.
///
/// Макет: страница PersonalAccount, фреймы «Registration» (678:20330), «Submit code», «Code fill» и
/// «Code error». Ячейка 36 × 56, между ячейками 4; ячейки идут группами по 3, между группами 16, а
/// длина, не кратная 3, — одной группой. Ячейки стоят по центру поля; в узком поле они сужаются
/// поровну. Пустая ячейка — «_» Text/Hint, цифра — 2XL 24/36 Text/Primary.
///
/// Токены — из Input Field: фон Background/Input, рамка 1 Line/Input, у ячейки, куда пойдёт следующая
/// цифра, пока поле в фокусе, — Line/Input Focus. Ошибка (`danger`) — рамки всех ячеек Semantic/Danger и
/// сообщение под ячейками (`errorText`, по умолчанию «Wrong code»): LG/Default 18/28 Semantic/Danger по
/// центру, в 16 под ячейками. Выключенное поле — фон Background/Input Disabled, цифры Text/Hint, ошибки
/// не видно; ввод не принимается.
///
/// Ввод — одно скрытое поле поверх ячеек: цифровая клавиатура, `oneTimeCode` (код из SMS над
/// клавиатурой), вставка из буфера. Принимаются только цифры, прочее отбрасывается. Вставка или
/// автозаполнение, где цифр не меньше длины, — это весь код: первые `length` цифр. Каретка всегда в
/// конце, маркеров выделения нет; набранное дописывается в конец, стирание — последней цифры, где
/// бы ни оказалась каретка. Ошибку снимает любой следующий ввод — цифра или стирание.
/// `onComplete` — когда набраны все цифры, один раз на код: тот же код, вставленный ещё раз, его не
/// зовёт. `code`, заданный снаружи, и `clear()` колбэков не зовут. Экраны входа и регистрации слушают
/// поле сами: его `onChange` и `onComplete` у них остаются хосту.
///
/// VoiceOver видит одно поле: подпись `accessibilityLabel` (по умолчанию «Confirmation code»), значение —
/// набранные цифры. Ячейки ему не видны, сообщение об ошибке — отдельный текст под полем.
public final class PersonalizationCodeField: UIControl {

    public static let defaultLength = 6
    public static let defaultErrorText = "Wrong code"
    public static let defaultAccessibilityLabel = "Confirmation code"

    /// Ширина и высота ячейки, шаг ячеек и промежуток между группами — из макета.
    static let cellWidth: CGFloat = 36
    static let cellHeight: CGFloat = 56
    static let cellSpacing: CGFloat = PersonalizationSpacing.sm  // 4
    static let groupSpacing: CGFloat = PersonalizationSpacing.xl  // 16

    /// Число цифр, не меньше 1. Новая длина отрезает лишние цифры.
    public var length: Int {
        didSet {
            if length < 1 { length = 1 }
            guard length != oldValue else { return }
            digits = String(digits.prefix(length))
            input.text = digits
            buildCells()
            render()
        }
    }

    /// Набранные цифры. Заданное снаружи: только цифры, не больше `length`; колбэков не зовёт.
    public var code: String {
        get { digits }
        set {
            let next = String(Self.digits(in: newValue).prefix(length))
            let changed = next != digits
            digits = next
            input.text = digits
            render()
            if changed { onDigitsChanged?() }
        }
    }

    /// Набраны ли все цифры.
    public var isComplete: Bool { digits.count == length }

    /// Ошибка: рамки ячеек Semantic/Danger и `errorText` под ними. Снимается следующим вводом.
    public var danger: Bool = false {
        didSet { render() }
    }

    /// Сообщение ошибки; `nil` и пустая строка — «Wrong code».
    public var errorText: String? = PersonalizationCodeField.defaultErrorText {
        didSet {
            if (errorText ?? "").isEmpty { errorText = Self.defaultErrorText }
            render()
        }
    }

    /// Набранное изменилось вводом: цифра, стирание, вставка.
    public var onChange: ((String) -> Void)?

    /// Набраны все цифры — вводом, вставкой или автозаполнением.
    public var onComplete: ((String) -> Void)?

    public override var isEnabled: Bool {
        didSet {
            // Фокус не снимается: клавиатура не прыгает, пока код проверяют.
            input.isUserInteractionEnabled = isEnabled
            render()
        }
    }

    /// Подпись поля для VoiceOver; `nil` — «Confirmation code».
    public override var accessibilityLabel: String? {
        get { input.accessibilityLabel }
        set { input.accessibilityLabel = (newValue ?? "").isEmpty ? Self.defaultAccessibilityLabel : newValue }
    }

    public override var isFirstResponder: Bool { input.isFirstResponder }

    /// Фокус — скрытому полю ввода: появляется цифровая клавиатура.
    @discardableResult
    public override func becomeFirstResponder() -> Bool {
        input.becomeFirstResponder()
    }

    @discardableResult
    public override func resignFirstResponder() -> Bool {
        input.resignFirstResponder()
    }

    /// Очищает цифры и снимает ошибку; колбэков не зовёт.
    public func clear() {
        digits = ""
        input.text = ""
        danger = false
        render()
    }

    // MARK: - Внутреннее

    /// Цифры поменялись — вводом, вставкой, автозаполнением или `code`, заданным снаружи (`clear()` — нет).
    /// Для экранов кита: им ввод и код хоста — одно, а `onChange` и `onComplete` остаются хосту.
    var onDigitsChanged: (() -> Void)?

    /// Код, поданный как ввод (код из SMS, прочитанный хостом): цифры текста — весь код вместо
    /// набранного, полный — `onComplete`. Выключенное поле его не берёт.
    func fill(_ text: String) {
        replace(NSRange(location: 0, length: digits.utf16.count), with: text)
    }

    /// Скрытое поле ввода поверх ячеек: клавиатура, вставка, автозаполнение, VoiceOver.
    let input = CodeInput()
    /// Ячейки по порядку.
    private(set) var cells: [CodeCell] = []
    /// Группы ячеек в ряд.
    let row = UIStackView()
    let messageLabel = UILabel()

    private var digits = ""
    private let inputDelegate = CodeInputDelegate()
    private let column = UIStackView()
    private let rowBox = UIView()

    public init(length: Int = PersonalizationCodeField.defaultLength) {
        self.length = max(1, length)
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.length = Self.defaultLength
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        row.axis = .horizontal
        row.alignment = .fill
        row.spacing = Self.groupSpacing
        row.isUserInteractionEnabled = false
        row.accessibilityElementsHidden = true
        row.translatesAutoresizingMaskIntoConstraints = false
        rowBox.addSubview(row)

        input.delegate = inputDelegate
        inputDelegate.owner = self
        input.keyboardType = .numberPad
        input.textContentType = .oneTimeCode
        input.autocorrectionType = .no
        input.spellCheckingType = .no
        input.smartInsertDeleteType = .no
        input.borderStyle = .none
        input.backgroundColor = .clear
        input.textColor = .clear
        input.tintColor = .clear
        input.accessibilityLabel = Self.defaultAccessibilityLabel
        input.translatesAutoresizingMaskIntoConstraints = false
        rowBox.addSubview(input)

        messageLabel.numberOfLines = 0
        messageLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.xl  // 16
        column.translatesAutoresizingMaskIntoConstraints = false
        column.addArrangedSubview(rowBox)
        column.addArrangedSubview(messageLabel)
        addSubview(column)

        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: rowBox.topAnchor),
            row.bottomAnchor.constraint(equalTo: rowBox.bottomAnchor),
            row.centerXAnchor.constraint(equalTo: rowBox.centerXAnchor),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: rowBox.leadingAnchor),
            row.trailingAnchor.constraint(lessThanOrEqualTo: rowBox.trailingAnchor),
            input.topAnchor.constraint(equalTo: row.topAnchor),
            input.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            input.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            input.trailingAnchor.constraint(equalTo: row.trailingAnchor)
        ])
        accessibilityElements = [input, messageLabel]
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        buildCells()
        render()
    }

    /// Касание мимо ячеек — тоже фокус полю.
    @objc private func tapped() {
        guard isEnabled else { return }
        input.becomeFirstResponder()
    }

    /// Группы ячеек: по 3, а длина, не кратная 3, — одна группа.
    static func groups(of length: Int) -> [Int] {
        length % 3 == 0 ? Array(repeating: 3, count: length / 3) : [length]
    }

    private func buildCells() {
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        cells = []
        for count in Self.groups(of: length) {
            let group = UIStackView()
            group.axis = .horizontal
            group.alignment = .fill
            group.spacing = Self.cellSpacing
            for _ in 0..<count {
                let cell = CodeCell()
                cells.append(cell)
                group.addArrangedSubview(cell)
            }
            row.addArrangedSubview(group)
        }
        guard let first = cells.first else { return }
        // Своя ширина 36; в узком поле ячейки сужаются, все поровну.
        let own = first.widthAnchor.constraint(equalToConstant: Self.cellWidth)
        own.priority = .defaultHigh
        var constraints = [own, first.widthAnchor.constraint(lessThanOrEqualToConstant: Self.cellWidth)]
        for cell in cells {
            constraints.append(cell.heightAnchor.constraint(equalToConstant: Self.cellHeight))
            if cell !== first { constraints.append(cell.widthAnchor.constraint(equalTo: first.widthAnchor)) }
        }
        NSLayoutConstraint.activate(constraints)
    }

    /// Ячейки, рамки и сообщение — по набранному, фокусу, ошибке и доступности.
    func render() {
        let typed = Array(digits)
        let focused = input.isFirstResponder
        let next = min(typed.count, length - 1)
        let shownDanger = danger && isEnabled
        for (index, cell) in cells.enumerated() {
            let border: UIColor
            if !isEnabled {
                border = PersonalizationColor.lineInput
            } else if shownDanger {
                border = PersonalizationColor.semanticDanger
            } else if focused, index == next {
                border = PersonalizationColor.lineInputFocus
            } else {
                border = PersonalizationColor.lineInput
            }
            cell.show(index < typed.count ? String(typed[index]) : nil, enabled: isEnabled, border: border)
        }
        messageLabel.isHidden = !shownDanger
        messageLabel.attributedText = PersonalizationTypography.lgDefault.attributed(
            errorText ?? Self.defaultErrorText, color: PersonalizationColor.semanticDanger, alignment: .center
        )
    }

    /// Ввод из поля: `range.length` цифр уходит, цифры `string` встают на их место. Где стоит `range`,
    /// не важно: каретка всегда в конце, поэтому стираются последние цифры и набранное дописывается в
    /// конец, даже если поле спросили о другом месте.
    func replace(_ range: NSRange, with string: String) {
        guard isEnabled else { return }
        let typed = Self.digits(in: string)
        // Ни одной цифры во вставке — ничего не изменилось.
        if !string.isEmpty, typed.isEmpty { return }
        let next: String
        if typed.count >= length {
            next = String(typed.prefix(length))
        } else {
            let kept = digits.dropLast(min(max(0, range.length), digits.count))
            next = String((kept + typed).prefix(length))
        }
        let previous = digits
        let wasDanger = danger
        digits = next
        input.text = next
        danger = false
        guard next != previous else {
            if wasDanger { sendActions(for: .valueChanged) }
            return
        }
        render()
        sendActions(for: .valueChanged)
        onDigitsChanged?()
        onChange?(next)
        if next.count == length { onComplete?(next) }
    }

    /// Только цифры 0–9; цифры других письменностей — как 0–9.
    static func digits(in text: String) -> String {
        String(text.compactMap { character -> Character? in
            guard let value = character.wholeNumberValue, (0...9).contains(value) else { return nil }
            return Character(String(value))
        })
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // cgColor не переключается на смену темы сам.
        render()
    }
}

/// Ячейка поля кода: цифра или «_» по центру, фон и рамка Input Field.
final class CodeCell: UIView {

    static let placeholder = "_"

    let label = UILabel()

    init() {
        super.init(frame: .zero)
        layer.cornerRadius = PersonalizationInputField.Size.lg.cornerRadius  // 12
        layer.borderWidth = 1
        clipsToBounds = true
        label.textAlignment = .center
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: PersonalizationSpacing.sm),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -PersonalizationSpacing.sm)
        ])
    }

    required init?(coder: NSCoder) { nil }

    /// Цифра или пустая ячейка.
    var digit: String? { label.attributedText?.string == Self.placeholder ? nil : label.attributedText?.string }

    func show(_ digit: String?, enabled: Bool, border: UIColor) {
        let color = digit != nil && enabled ? PersonalizationColor.textPrimary : PersonalizationColor.textHint
        label.attributedText = PersonalizationTypography.xl2Default.attributed(digit ?? Self.placeholder, color: color, alignment: .center)
        backgroundColor = enabled ? PersonalizationColor.backgroundInput : PersonalizationColor.backgroundInputDisabled
        borderColor = border
        layer.borderColor = border.resolvedColor(with: traitCollection).cgColor
    }

    /// Цвет рамки токеном — для тестов и смены темы.
    private(set) var borderColor: UIColor = PersonalizationColor.lineInput
}

/// Скрытое поле ввода кода: каретки и выделения не видно, из меню — только «Вставить».
final class CodeInput: UITextField {

    override func caretRect(for position: UITextPosition) -> CGRect { .zero }

    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == #selector(paste(_:)) && super.canPerformAction(action, withSender: sender)
    }
}

/// Делегат скрытого поля: ввод уходит в поле кода, каретка держится в конце.
private final class CodeInputDelegate: NSObject, UITextFieldDelegate {

    weak var owner: PersonalizationCodeField?

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        owner?.replace(range, with: string)
        return false
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        owner?.render()
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        owner?.render()
    }

    func textFieldDidChangeSelection(_ textField: UITextField) {
        let end = textField.endOfDocument
        guard let selected = textField.selectedTextRange,
              textField.compare(selected.start, to: end) != .orderedSame || !selected.isEmpty else { return }
        textField.selectedTextRange = textField.textRange(from: end, to: end)
    }
}
