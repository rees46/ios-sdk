import UIKit

/// Поле ввода дизайн-системы.
///
/// Источник: Figma Mobile SDK UI Kit, секция Input (167:3746), фрейм Input Field (205:10194).
/// Матрица: 3 размера x 5 состояний x 4 типа и поле пароля.
///
/// Состояния из макета не задаются снаружи, а выводятся из самого поля:
/// Default — пусто, Filled — есть текст, Focus — поле в фокусе, Disabled — `isEnabled`.
/// Снаружи только Danger: рамка, подпись и сообщение цвета Semantic/Danger.
///
/// Подпись над полем (`label`) и сообщение под ним (`message`) — `PersonalizationFieldLabel`
/// и `PersonalizationFieldMessage` того же размера.
///
/// Тип Input бывает многострочным (`multiline`): не ниже двух с половиной строк, растёт до шести,
/// дальше прокручивается внутри; текст у верха, Return переводит строку.
///
/// В конце поля типа Input может стоять рисунок хоста (`iconEnd`) — например, розетка «подтверждено»
/// у телефона: размер — как у иконок поля (32 у LG, 24 у MD и SM), цвет `iconEndColor`. Это не
/// кнопка: своего действия у него нет, нажатие на него ставит фокус в поле.
public final class PersonalizationInputField: UIView {

    public enum Size {
        case lg, md, sm

        var textStyle: PersonalizationTextStyle {
            switch self {
            // LG берёт кегль со ступени lg, а интерлиньяж со ступени xl: в макете 18/32,
            // тогда как ступень lg — это 18/28.
            case .lg:
                return PersonalizationTextStyle(
                    size: PersonalizationTypography.lgDefault.size,
                    lineHeight: PersonalizationTypography.xlDefault.lineHeight,
                    tracking: PersonalizationTypography.lgDefault.tracking,
                    weight: PersonalizationTypography.lgDefault.weight
                )
            case .md:
                return PersonalizationTypography.baseDefault
            // SM смешан так же: 14/24 против 14/20 у ступени sm.
            case .sm:
                return PersonalizationTextStyle(
                    size: PersonalizationTypography.smDefault.size,
                    lineHeight: PersonalizationTypography.baseDefault.lineHeight,
                    tracking: PersonalizationTypography.smDefault.tracking,
                    weight: PersonalizationTypography.smDefault.weight
                )
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .lg: return PersonalizationRadius.buttonLg  // 12
            case .md: return PersonalizationRadius.buttonMd  // 10
            case .sm: return PersonalizationRadius.buttonSm  // 8
            }
        }

        var paddingVertical: CGFloat {
            switch self {
            case .lg: return PersonalizationSpacing.lg  // 12
            case .md: return PersonalizationSpacing.md  // 8
            case .sm: return PersonalizationSpacing.sm  // 4
            }
        }

        /// Горизонтальный отступ типа Input. У Search он равен вертикальному.
        var paddingInput: CGFloat {
            switch self {
            case .lg: return PersonalizationSpacing.xl  // 16
            case .md, .sm: return PersonalizationSpacing.lg  // 12
            }
        }

        /// Отступ слева у типа Select. Справа там тоже вертикальный.
        var paddingSelectStart: CGFloat {
            switch self {
            case .lg: return PersonalizationSpacing.xl  // 16
            case .md: return PersonalizationSpacing.lg  // 12
            case .sm: return PersonalizationSpacing.md  // 8
            }
        }

        var iconSize: CGFloat {
            switch self {
            case .lg: return 32
            case .md, .sm: return 24
            }
        }

        /// Подпись и сообщение поля: 18/24, 16/20 и 14/16.
        func captionStyle(_ weight: UIFont.Weight) -> PersonalizationTextStyle {
            switch self {
            case .lg: return PersonalizationTextStyle(size: 18, lineHeight: 24, tracking: PersonalizationTypography.lgDefault.tracking, weight: weight)
            case .md: return PersonalizationTextStyle(size: 16, lineHeight: 20, tracking: PersonalizationTypography.baseDefault.tracking, weight: weight)
            case .sm: return PersonalizationTextStyle(size: 14, lineHeight: 16, tracking: PersonalizationTypography.smDefault.tracking, weight: weight)
            }
        }
    }

    /// Number — число с кнопками «меньше» и «больше» по краям, password — скрытый текст
    /// с глазом, который его показывает.
    public enum FieldType {
        case search, input, select, number, password
    }

    public var text: String? {
        get { isMultiline ? textView.text : textField.text }
        set {
            if isMultiline { textView.text = newValue } else { textField.text = newValue }
            applyStateStyle()
        }
    }

    /// Несколько строк. Работает у типа Input, у остальных ничего не меняет.
    public var multiline: Bool = false {
        didSet {
            guard oldValue != multiline else { return }
            applyMultiline()
            applyAll()
        }
    }

    public var placeholder: String? {
        didSet { applyStateStyle() }
    }

    /// Подпись над полем. `nil` или пустая — без неё.
    public var label: String? {
        didSet { applyCaptions() }
    }

    /// Сообщение под полем. `nil` или пустое — без него.
    public var message: String? {
        didSet { applyCaptions() }
    }

    /// Ошибка: рамка, подпись и сообщение цвета Semantic/Danger. У выключенного поля не видна.
    public var danger: Bool = false {
        didSet {
            applyStateStyle()
            applyCaptions()
        }
    }

    public var size: Size = .lg {
        didSet { applyAll() }
    }

    public var type: FieldType = .search {
        didSet {
            leave(oldValue)
            applyMultiline()
            applyAll()
        }
    }

    public override var isUserInteractionEnabled: Bool {
        didSet { applyStateStyle() }
    }

    /// Поле недоступно.
    public var isEnabled: Bool = true {
        didSet {
            textField.isEnabled = isEnabled
            if hasTextView { textView.isEditable = isEnabled }
            applyStateStyle()
            applyCaptions()
        }
    }

    /// Число типа Number; `nil` — поле пустое. Заданное снаружи приводится к границам
    /// и `onNumberChange` не зовёт.
    public var number: Double? {
        get { Self.number(from: textField.text) }
        set { text = newValue.map { Self.string(from: clamped($0)) } }
    }

    /// Наименьшее число типа Number. `nil` — без границы.
    public var minimum: Double? {
        didSet { applyNumberLimits() }
    }

    /// Наибольшее число типа Number. `nil` — без границы.
    public var maximum: Double? {
        didSet { applyNumberLimits() }
    }

    /// Шаг кнопок типа Number.
    public var step: Double = 1 {
        didSet { applyNumberLimits() }
    }

    /// Показан ли пароль.
    public private(set) var isPasswordVisible = false

    /// Рисунок в конце поля типа Input (например, `PersonalizationIcons.checkRosetteFill` — «подтверждено»);
    /// `nil` — без него. У остальных типов конец занят их кнопкой, и рисунок не показывается.
    public var iconEnd: UIImage? {
        didSet {
            applyContent()
            applyStateStyle()
        }
    }

    /// Цвет `iconEnd`; `nil` — Text/Hint, как у иконок поля.
    public var iconEndColor: UIColor? {
        didSet { applyStateStyle() }
    }

    /// Подпись `iconEnd` для VoiceOver (например, «Verified»); `nil` или пустая — VoiceOver его не читает.
    public var iconEndLabel: String? {
        didSet { applyAccessibility() }
    }

    /// Нажатие на крестик у типа Search. Не задан — поле просто очищается.
    public var onClear: (() -> Void)?

    /// Нажатие на поле у типа Select: список открывает потребитель.
    public var onSelectTap: (() -> Void)?

    /// Текст изменился.
    public var onTextChange: ((String) -> Void)?

    /// Число типа Number изменилось — кнопками или вводом. Введённое за границами приводится
    /// к ним, когда поле теряет фокус. Пустое поле — `nil`.
    public var onNumberChange: ((Double?) -> Void)?

    /// Подписи кнопок для VoiceOver.
    public var clearLabel: String? = "Clear" { didSet { applyAccessibility() } }
    public var decreaseLabel: String? = "Decrease" { didSet { applyAccessibility() } }
    public var increaseLabel: String? = "Increase" { didSet { applyAccessibility() } }
    public var showPasswordLabel: String? = "Show password" { didSet { applyAccessibility() } }
    public var hidePasswordLabel: String? = "Hide password" { didSet { applyAccessibility() } }

    /// Само поле ввода: отдано наружу, чтобы можно было задать клавиатуру и делегата.
    public let textField = UITextField()

    /// Поле многострочного ввода — вместо `textField`, пока включён `multiline`.
    public private(set) lazy var textView = makeTextView()

    private let column = UIStackView()
    private let fieldLabel = PersonalizationFieldLabel()
    private let fieldMessage = PersonalizationFieldMessage()
    /// Сама рамка: фон, скругление и содержимое. Подпись и сообщение стоят вне её.
    private let box = UIView()
    private let stack = UIStackView()
    private let startControl = PersonalizationIconControl(icon: nil, side: 32)
    private let endControl = PersonalizationIconControl(icon: nil, side: 32)
    private let selectTap = UITapGestureRecognizer()
    /// Подпись VoiceOver у `textField` — от `label`, а не от хоста.
    private var namesTextField = false
    private let textViewHint = UILabel()
    private var hasTextView = false
    /// Текст сейчас в `textView`.
    private var isMultiline = false
    private lazy var textViewHeight = textView.heightAnchor.constraint(equalToConstant: 0)
    private lazy var hintTop = textViewHint.topAnchor.constraint(equalTo: textView.topAnchor)
    private var measuredTextWidth: CGFloat = -1
    private lazy var textHeight = textField.heightAnchor.constraint(equalToConstant: size.textStyle.lineHeight)
    private var stackInsets: [NSLayoutConstraint] = []

    public init(
        size: Size = .lg,
        type: FieldType = .search,
        placeholder: String? = nil,
        label: String? = nil,
        message: String? = nil,
        danger: Bool = false,
        multiline: Bool = false
    ) {
        super.init(frame: .zero)
        self.size = size
        self.type = type
        self.placeholder = placeholder
        self.label = label
        self.message = message
        self.danger = danger
        self.multiline = multiline
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        column.axis = .vertical
        column.alignment = .fill
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        [fieldLabel, box, fieldMessage].forEach(column.addArrangedSubview)

        box.clipsToBounds = true
        box.layer.borderWidth = 1

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)

        textField.borderStyle = .none
        // Чуть слабее обязательного: высота, которую полю задал хост, важнее.
        textHeight.priority = UILayoutPriority(999)
        textHeight.isActive = true
        textField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textField.addTarget(self, action: #selector(editingChanged), for: .editingChanged)
        textField.addTarget(self, action: #selector(focusChanged), for: .editingDidBegin)
        textField.addTarget(self, action: #selector(focusChanged), for: .editingDidEnd)
        startControl.onTap = { [weak self] in self?.startTapped() }
        endControl.onTap = { [weak self] in self?.endTapped() }

        stack.addArrangedSubview(startControl)
        stack.addArrangedSubview(textField)
        stack.addArrangedSubview(endControl)

        selectTap.addTarget(self, action: #selector(selectTapped))
        box.addGestureRecognizer(selectTap)

        applyMultiline()
        applyAll()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func editingChanged() {
        applyStateStyle()
        onTextChange?(textField.text ?? "")
        if type == .number { onNumberChange?(number) }
    }

    @objc private func focusChanged() {
        // Введённое руками приводится к границам, когда ввод закончен: пока набирают «12»,
        // первая цифра может быть меньше наименьшего.
        if type == .number, !textField.isFirstResponder, let typed = number, clamped(typed) != typed {
            change(to: typed)
        }
        applyStateStyle()
    }

    private func startTapped() {
        if type == .number { move(by: -step) }
    }

    private func endTapped() {
        switch type {
        case .search:
            textField.text = ""
            // Программная смена текста `.editingChanged` не шлёт — шлём сами, чтобы очистка
            // дошла до `onTextChange` тем же путём, что и ввод.
            textField.sendActions(for: .editingChanged)
            onClear?()
        case .number:
            move(by: step)
        case .password:
            isPasswordVisible.toggle()
            applyContent()
            applyStateStyle()
        case .input:
            // Рисунок хоста — не кнопка, но нажатие на него ставит фокус в поле.
            textField.becomeFirstResponder()
        case .select:
            break
        }
    }

    @objc private func selectTapped() {
        guard type == .select, isEnabled else { return }
        onSelectTap?()
    }

    // MARK: - Несколько строк

    private static let minimumLines: CGFloat = 2.5
    private static let maximumLines: CGFloat = 6

    private func makeTextView() -> UITextView {
        hasTextView = true
        let view = UITextView()
        view.backgroundColor = .clear
        view.textContainer.lineFragmentPadding = 0
        view.isScrollEnabled = false
        view.isEditable = isEnabled
        view.isHidden = true
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        // Делегат остаётся хосту: смена текста и фокуса приходит уведомлениями.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(textViewChanged), name: UITextView.textDidChangeNotification, object: view)
        center.addObserver(self, selector: #selector(focusChanged), name: UITextView.textDidBeginEditingNotification, object: view)
        center.addObserver(self, selector: #selector(focusChanged), name: UITextView.textDidEndEditingNotification, object: view)
        return view
    }

    /// Переключает поле между одной строкой и несколькими, текст переезжает.
    private func applyMultiline() {
        let wanted = multiline && type == .input
        guard wanted != isMultiline else { return }
        let text = self.text
        isMultiline = wanted
        if wanted, textView.superview == nil {
            stack.insertArrangedSubview(textView, at: 2)
            textViewHint.numberOfLines = 0
            textViewHint.isAccessibilityElement = false
            textViewHint.isUserInteractionEnabled = false
            textViewHint.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(textViewHint)
            textViewHeight.isActive = true
            NSLayoutConstraint.activate([
                hintTop,
                textViewHint.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                textViewHint.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
                textViewHint.bottomAnchor.constraint(lessThanOrEqualTo: textView.bottomAnchor)
            ])
        }
        textField.isHidden = wanted
        if hasTextView { textView.isHidden = !wanted }
        textViewHint.isHidden = !wanted
        self.text = text
        measuredTextWidth = -1
        setNeedsLayout()
    }

    @objc private func textViewChanged() {
        applyStateStyle()
        onTextChange?(textView.text ?? "")
    }

    /// Высота по тексту: от двух с половиной строк до шести, дальше прокрутка внутри.
    private func applyTextViewHeight() {
        guard isMultiline else { return }
        let line = size.textStyle.lineHeight
        let smallest = line * Self.minimumLines
        let largest = line * Self.maximumLines
        let width = textView.bounds.width
        let content = width > 0
            ? textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
            : smallest
        let height = min(max(content.rounded(.up), smallest), largest)
        textView.isScrollEnabled = content > largest + 0.5
        guard textViewHeight.constant != height else { return }
        textViewHeight.constant = height
        // Поле могло стоять в стеке хоста: оно растёт вместе с текстом.
        invalidateIntrinsicContentSize()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard isMultiline else { return }
        box.layoutIfNeeded()
        if textView.bounds.width != measuredTextWidth {
            measuredTextWidth = textView.bounds.width
            applyTextViewHeight()
        }
    }

    /// Вид текста многострочного поля: набранного, набираемого и подсказки.
    private func applyTextViewStyle(color: UIColor) {
        guard isMultiline else { return }
        var attributes = multilineAttributes()
        // Остаток интерлиньяжа — поровну сверху и снизу текста, в строках он стоит между ними.
        let half = lineSpacing / 2
        textView.textContainerInset = UIEdgeInsets(top: half, left: 0, bottom: half, right: 0)
        hintTop.constant = half
        textViewHint.attributedText = placeholder.map { text in
            attributes[.foregroundColor] = PersonalizationColor.textHint
            return NSAttributedString(string: text, attributes: attributes)
        }
        attributes[.foregroundColor] = color
        textView.typingAttributes = attributes
        // Недописанный иероглиф держит свои атрибуты: их менять нельзя.
        if textView.markedTextRange == nil {
            textView.textStorage.setAttributes(attributes, range: NSRange(location: 0, length: textView.textStorage.length))
        }
        textViewHint.isHidden = !(textView.text ?? "").isEmpty
        applyTextViewHeight()
    }

    /// Насколько интерлиньяж ступени больше строки шрифта.
    private var lineSpacing: CGFloat { max(0, size.textStyle.lineHeight - size.textStyle.font.lineHeight) }

    /// Интерлиньяж многострочного поля — промежутком между строками: с высотой строки и сдвигом
    /// базовой линии, как у `UILabel`, каретка была бы ниже текста, а строки теснее макета.
    private func multilineAttributes() -> [NSAttributedString.Key: Any] {
        var attributes = size.textStyle.attributes
        attributes.removeValue(forKey: .baselineOffset)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        attributes[.paragraphStyle] = paragraph
        return attributes
    }

    private var isEditingText: Bool { isMultiline ? textView.isFirstResponder : textField.isFirstResponder }

    // MARK: - Число

    private func move(by delta: Double) {
        // Пустое поле считается нулём: первый шаг даёт его же или ближайшую границу.
        change(to: (number ?? 0) + delta)
    }

    /// Ставит число, приведённое к границам, тем же путём, что и ввод.
    private func change(to value: Double) {
        textField.text = Self.string(from: clamped(value))
        textField.sendActions(for: .editingChanged)
    }

    private func clamped(_ value: Double) -> Double {
        // Верхняя граница последней: при перепутанных границах число не выйдет за наибольшее.
        min(max(value, minimum ?? value), maximum ?? .greatestFiniteMagnitude)
    }

    private func applyNumberLimits() {
        guard type == .number else { return }
        applyContent()
        applyStateStyle()
    }

    private var canDecrease: Bool { minimum.map { (number ?? 0) > $0 } ?? true }
    private var canIncrease: Bool { maximum.map { (number ?? 0) < $0 } ?? true }

    private static func number(from text: String?) -> Double? {
        guard let text, let value = Double(text.replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
        return value
    }

    /// Целое — без дробной части, дробное — до шести знаков с разделителем языка устройства.
    private static func string(from value: Double) -> String {
        let formatter = NumberFormatter()
        // Цифры всегда латинские: их же разбирает `number(from:)`; разделитель — языка устройства.
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.decimalSeparator = Locale.current.decimalSeparator ?? "."
        formatter.usesGroupingSeparator = false
        formatter.maximumFractionDigits = 6
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    // MARK: - Вид

    private func applyAll() {
        applyContent()
        applyStateStyle()
        applyCaptions()
    }

    /// Снимает то, что тип ставил полю ввода сам: чужие настройки хоста не трогаются.
    private func leave(_ previous: FieldType) {
        guard previous != type else { return }
        if previous == .password {
            isPasswordVisible = false
            textField.isSecureTextEntry = false
        }
        if previous == .number { textField.keyboardType = .default }
    }

    private func applyContent() {
        box.layer.cornerRadius = size.cornerRadius
        textHeight.constant = size.textStyle.lineHeight

        startControl.side = size.iconSize
        endControl.side = size.iconSize
        switch type {
        case .search:
            startControl.icon = PersonalizationIcons.magnifier
            endControl.icon = PersonalizationIcons.cross
        case .select:
            startControl.icon = nil
            endControl.icon = PersonalizationIcons.angleDown
        case .number:
            startControl.icon = PersonalizationIcons.minusLarge
            endControl.icon = PersonalizationIcons.plusLarge
            textField.keyboardType = keyboardForNumber
        case .password:
            startControl.icon = nil
            endControl.icon = PersonalizationIcons.eyeSlash
            textField.isSecureTextEntry = !isPasswordVisible
        case .input:
            startControl.icon = nil
            endControl.icon = iconEnd
        }
        startControl.isHidden = startControl.icon == nil
        // Лупа — рисунок, а не кнопка: нажатие на неё достаётся полю.
        startControl.isUserInteractionEnabled = type == .number

        // Select — не поле ввода: текст не редактируется, нажатие ловит контейнер. У остальных
        // типов распознаватель выключен: иначе он отменял бы касания кнопок внутри рамки. Рисунок
        // хоста в конце Input — не кнопка: нажатие на него ставит фокус в поле.
        textField.isUserInteractionEnabled = type != .select
        endControl.isUserInteractionEnabled = type != .select
        selectTap.isEnabled = type == .select

        let vertical = size.paddingVertical
        let leading: CGFloat
        let trailing: CGFloat
        switch type {
        case .search, .number:
            leading = vertical
            trailing = vertical
        case .input:
            leading = size.paddingInput
            trailing = size.paddingInput
        case .select:
            leading = size.paddingSelectStart
            trailing = vertical
        case .password:
            // В макете поля пароля нет: слева как у Input, справа как у полей с иконкой.
            leading = size.paddingInput
            trailing = vertical
        }

        NSLayoutConstraint.deactivate(stackInsets)
        stackInsets = [
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: vertical),
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -vertical),
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: leading),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -trailing)
        ]
        NSLayoutConstraint.activate(stackInsets)
    }

    private var keyboardForNumber: UIKeyboardType {
        if (minimum ?? 0) < 0 { return .numbersAndPunctuation }
        return step.rounded() == step ? .numberPad : .decimalPad
    }

    private func applyStateStyle() {
        let filled = !(text ?? "").isEmpty
        // Крестик — это очистка, поэтому он появляется только когда есть что чистить.
        switch type {
        case .search: endControl.isHidden = !(filled && isEnabled)
        case .select, .number, .password: endControl.isHidden = false
        case .input: endControl.isHidden = iconEnd == nil
        }
        startControl.isEnabled = isEnabled && canDecrease
        endControl.isEnabled = isEnabled && (type != .number || canIncrease)

        // Лупа всегда Text/Secondary; крестик, стрелка и глаз — Text/Hint, глаз показанного
        // пароля — Text/Brand; плюс и минус — Text/Secondary, пока на них можно нажать.
        let hint = PersonalizationColor.textHint
        let secondary = PersonalizationColor.textSecondary
        startControl.tintColor = type == .number && !startControl.isEnabled ? hint : secondary
        switch type {
        case .number: endControl.tintColor = endControl.isEnabled ? secondary : hint
        case .password: endControl.tintColor = isPasswordVisible && isEnabled ? PersonalizationColor.textBrand : hint
        case .input: endControl.tintColor = iconEndColor ?? hint
        case .search, .select: endControl.tintColor = hint
        }

        let foreground = filled && isEnabled ? PersonalizationColor.textPrimary : hint
        var attributes = fieldAttributes()
        attributes[.foregroundColor] = foreground
        textField.defaultTextAttributes = attributes
        applyTextViewStyle(color: isEnabled ? PersonalizationColor.textPrimary : hint)
        if let placeholder {
            var placeholderAttributes = fieldAttributes()
            placeholderAttributes[.foregroundColor] = hint
            textField.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: placeholderAttributes)
        } else {
            textField.attributedPlaceholder = nil
        }

        box.backgroundColor = isEnabled
            ? PersonalizationColor.backgroundInput
            : PersonalizationColor.backgroundInputDisabled
        box.layer.borderColor = borderColor.resolvedColor(with: traitCollection).cgColor
        applyAccessibility()
    }

    /// Рамка в текущем состоянии: ошибка видна и в фокусе, у выключенного поля рамка обычная.
    private var borderColor: UIColor {
        guard isEnabled else { return PersonalizationColor.lineInput }
        if danger { return PersonalizationColor.semanticDanger }
        return isEditingText ? PersonalizationColor.lineInputFocus : PersonalizationColor.lineInput
    }

    private func applyCaptions() {
        let state: PersonalizationFieldState = isEnabled ? (danger ? .danger : .normal) : .disabled
        fieldLabel.size = size
        fieldLabel.state = state
        fieldLabel.text = label
        fieldLabel.isHidden = (label ?? "").isEmpty
        fieldMessage.size = size
        fieldMessage.state = state
        fieldMessage.text = message
        fieldMessage.isHidden = (message ?? "").isEmpty
        applyAccessibility()
    }

    private func applyAccessibility() {
        let caption = (label ?? "").isEmpty ? nil : label
        // Без своей подписи поле не трогает ту, что дал хост.
        if caption != nil || namesTextField {
            textField.accessibilityLabel = caption
            namesTextField = caption != nil
        }
        if isMultiline { textView.accessibilityLabel = caption ?? placeholder }
        startControl.isAccessibilityElement = type == .number
        startControl.accessibilityLabel = decreaseLabel
        switch type {
        case .search: endControl.accessibilityLabel = clearLabel
        case .number: endControl.accessibilityLabel = increaseLabel
        case .password: endControl.accessibilityLabel = isPasswordVisible ? hidePasswordLabel : showPasswordLabel
        case .input: endControl.accessibilityLabel = iconEndLabel
        case .select: endControl.accessibilityLabel = nil
        }
        // Рисунок в конце Input — картинка с подписью хоста; без подписи VoiceOver его не видит.
        if type == .input {
            endControl.isAccessibilityElement = !(iconEndLabel ?? "").isEmpty
            endControl.accessibilityTraits = .image
        } else {
            endControl.isAccessibilityElement = true
        }
        // Select целиком — кнопка: подпись и выбранное значение.
        box.isAccessibilityElement = type == .select
        box.accessibilityLabel = caption ?? placeholder
        box.accessibilityValue = textField.text
        box.accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
    }

    /// Атрибуты стиля рассчитаны на многострочный `UILabel`. В однострочном поле интерлиньяж
    /// опускал бы текст к низу строки, а `baselineOffset` сдвигал бы каретку и выделение, поэтому
    /// здесь нет ни того ни другого: текст по центру ставит само поле, а высоту 56/40/32 из макета
    /// держит `textHeight` — интерлиньяж ступени.
    private func fieldAttributes() -> [NSAttributedString.Key: Any] {
        var attributes = size.textStyle.attributes
        attributes.removeValue(forKey: .baselineOffset)
        // Число стоит по центру; выравнивание живёт в абзаце.
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = type == .number ? .center : .natural
        attributes[.paragraphStyle] = paragraph
        return attributes
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // cgColor не переключается на смену темы сам.
        applyStateStyle()
    }
}
