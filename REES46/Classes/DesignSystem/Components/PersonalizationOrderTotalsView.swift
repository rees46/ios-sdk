import UIKit

/// Итоги заказа: разделитель, заголовок («2 items»), строки («Subtotal … 2 000 ₽», «Delivery …
/// Courier: 250 ₽»), разделитель и итог («Paid … 1 250 ₽») — блок деталей заказа
/// (`PersonalizationOrderScreen`).
///
/// Источник: страница PersonalAccount макета, фреймы «PersonalAccount / Orders / Order details»
/// (686:7267, 686:7568). Вертикально с шагом 8; разделители 1 Line/Generic во всю ширину; всё —
/// 18/28: заголовок — LG/Emphasized Text/Primary, подписи — LG/Default Text/Primary, пояснение (`note`)
/// перед значением — LG/Default Text/Hint, значения и строка итога — LG/Emphasized. Цвет значения —
/// тон строки (`PersonalizationOrderTotals.Tone`): Text/Primary или Semantic/* кита. Подпись слева
/// забирает свободную ширину, пояснение и значение — справа, шаг 8. Тесно — подпись и значение делят
/// строку и переносятся, значение — строками, прижатыми вправо; из строки ничего не выходит.
///
/// Чего нет — того нет на экране: без заголовка и строк нет второго разделителя, без итога — его
/// строки; пустые итоги — блок нулевой высоты. Тип данных называется `PersonalizationOrderTotals`,
/// поэтому вид — `…View`.
public final class PersonalizationOrderTotalsView: UIView {

    public var totals: PersonalizationOrderTotals? {
        didSet { render() }
    }

    static let dividerHeight: CGFloat = 1

    let topDivider = UIView()
    let bottomDivider = UIView()
    let titleLabel = UILabel()
    private let rowsStack = UIStackView()
    let totalRow = OrderTotalsRow(emphasized: true)

    /// Строки на экране, по порядку.
    var rowViews: [OrderTotalsRow] {
        rowsStack.arrangedSubviews.compactMap { $0 as? OrderTotalsRow }
    }

    public init(totals: PersonalizationOrderTotals? = nil) {
        super.init(frame: .zero)
        self.totals = totals
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        for divider in [topDivider, bottomDivider] {
            divider.backgroundColor = PersonalizationColor.lineGeneric
            divider.heightAnchor.constraint(equalToConstant: Self.dividerHeight).isActive = true
        }
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        rowsStack.axis = .vertical
        rowsStack.alignment = .fill
        rowsStack.spacing = PersonalizationSpacing.md  // 8

        let stack = UIStackView(arrangedSubviews: [topDivider, titleLabel, rowsStack, bottomDivider, totalRow])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        render()
    }

    private func render() {
        let title = totals?.title ?? ""
        let rows = totals?.rows ?? []
        let total = totals?.total
        let body = !title.isEmpty || !rows.isEmpty

        titleLabel.attributedText = PersonalizationTypography.lgEmphasized.attributed(title, color: PersonalizationColor.textPrimary)
        titleLabel.isHidden = title.isEmpty

        rowsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for row in rows {
            let view = OrderTotalsRow(emphasized: false)
            view.show(row)
            rowsStack.addArrangedSubview(view)
        }
        rowsStack.isHidden = rows.isEmpty

        if let total { totalRow.show(total) }
        totalRow.isHidden = total == nil
        topDivider.isHidden = !body && total == nil
        bottomDivider.isHidden = !body || total == nil
    }
}

/// Строка итогов: подпись слева, пояснение и значение справа, шаг 8, по первой базовой линии. Для
/// VoiceOver — один элемент.
///
/// Тесно — первой уступает подпись, потом переносится значение; пояснение держит свою ширину. Ниже
/// своей доли подпись и значение не сжимаются: доля — ширина текста в одну строку, но не больше
/// половины строки. Так короткая подпись остаётся целой рядом с длинным значением, а две длинные
/// части делят строку примерно пополам.
final class OrderTotalsRow: UIView {

    let label = UILabel()
    let note = UILabel()
    let value = UILabel()
    private let emphasized: Bool
    private let labelShare = UILayoutGuide()
    private let valueShare = UILayoutGuide()
    /// Потолки долей — ширины текстов в одну строку; ставит `show(_:)`.
    private var labelOwnWidth: NSLayoutConstraint?
    private var valueOwnWidth: NSLayoutConstraint?

    init(emphasized: Bool) {
        self.emphasized = emphasized
        super.init(frame: .zero)
        label.numberOfLines = 0
        value.numberOfLines = 0
        // Свободную ширину забирает подпись; значение и пояснение — по себе. Значение держится за свой
        // текст чуть слабее доли (998): на строке шире прежней доля растит перенесённое значение.
        label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        value.setContentHuggingPriority(UILayoutPriority(997), for: .horizontal)
        note.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(UILayoutPriority(748), for: .horizontal)
        value.setContentCompressionResistancePriority(UILayoutPriority(750), for: .horizontal)
        note.setContentCompressionResistancePriority(UILayoutPriority(751), for: .horizontal)
        let stack = UIStackView(arrangedSubviews: [label, note, value])
        stack.axis = .horizontal
        stack.alignment = .firstBaseline
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        var constraints = [
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ]
        // Подпись держит долю сильнее значения: на пару пунктов, которых не хватит обеим, уступит значение.
        labelOwnWidth = share(labelShare, of: label, priority: UILayoutPriority(999), into: &constraints)
        valueOwnWidth = share(valueShare, of: value, priority: UILayoutPriority(998), into: &constraints)
        NSLayoutConstraint.activate(constraints)
        isAccessibilityElement = true
    }

    /// Доля части строки: не шире её текста в одну строку и половины строки, а в этих пределах — как
    /// можно шире; часть не уже своей доли. Возвращает потолок по тексту.
    private func share(
        _ guide: UILayoutGuide,
        of part: UILabel,
        priority: UILayoutPriority,
        into constraints: inout [NSLayoutConstraint]
    ) -> NSLayoutConstraint {
        addLayoutGuide(guide)
        let halfAStep = -PersonalizationSpacing.md / 2  // половина строки — без половины шага 8
        let own = guide.widthAnchor.constraint(lessThanOrEqualToConstant: 0)
        let half = guide.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.5, constant: halfAStep)
        let keep = part.widthAnchor.constraint(greaterThanOrEqualTo: guide.widthAnchor)
        [own, half, keep].forEach { $0.priority = priority }
        // Сильнее сопротивления сжатию всех частей: доля не уступает им.
        let grow = guide.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.5, constant: halfAStep)
        grow.priority = UILayoutPriority(760)
        constraints += [
            own, half, keep, grow,
            guide.leadingAnchor.constraint(equalTo: leadingAnchor),
            guide.topAnchor.constraint(equalTo: topAnchor),
            guide.heightAnchor.constraint(equalToConstant: 0)
        ]
        return own
    }

    required init?(coder: NSCoder) { nil }

    func show(_ row: PersonalizationOrderTotals.Row) {
        let labelStyle = emphasized ? PersonalizationTypography.lgEmphasized : PersonalizationTypography.lgDefault
        label.attributedText = labelStyle.attributed(row.label, color: PersonalizationColor.textPrimary)
        let noteText = row.note ?? ""
        note.attributedText = PersonalizationTypography.lgDefault.attributed(noteText, color: PersonalizationColor.textHint)
        note.isHidden = noteText.isEmpty
        value.attributedText = PersonalizationTypography.lgEmphasized.attributed(row.value, color: row.tone.color, alignment: .right)
        labelOwnWidth?.constant = Self.oneLineWidth(label.attributedText)
        valueOwnWidth?.constant = Self.oneLineWidth(value.attributedText)
        accessibilityLabel = [row.label, noteText, row.value].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Ширина текста в одну строку. Без абзаца: выравнивание вправо при неограниченной ширине даёт
    /// не ширину текста.
    private static func oneLineWidth(_ text: NSAttributedString?) -> CGFloat {
        guard let text, text.length > 0 else { return 0 }
        let line = NSMutableAttributedString(attributedString: text)
        line.removeAttribute(.paragraphStyle, range: NSRange(location: 0, length: line.length))
        return ceil(line.size().width)
    }
}

extension PersonalizationOrderTotals.Tone {
    /// Цвет значения строки.
    var color: UIColor {
        switch self {
        case .neutral: return PersonalizationColor.textPrimary
        case .success: return PersonalizationColor.semanticSuccess
        case .warning: return PersonalizationColor.semanticWarning
        case .danger: return PersonalizationColor.semanticDanger
        }
    }
}
