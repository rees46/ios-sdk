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
/// забирает свободную ширину и переносится, пояснение и значение — справа, шаг 8.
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
final class OrderTotalsRow: UIView {

    let label = UILabel()
    let note = UILabel()
    let value = UILabel()
    private let emphasized: Bool

    init(emphasized: Bool) {
        self.emphasized = emphasized
        super.init(frame: .zero)
        label.numberOfLines = 0
        // Свободную ширину забирает подпись; тесно — она же переносится, значение не сжимается.
        label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        label.setContentCompressionResistancePriority(UILayoutPriority(748), for: .horizontal)
        note.setContentCompressionResistancePriority(UILayoutPriority(749), for: .horizontal)
        value.setContentCompressionResistancePriority(.required, for: .horizontal)
        for part in [note, value] {
            part.setContentHuggingPriority(.required, for: .horizontal)
        }
        let stack = UIStackView(arrangedSubviews: [label, note, value])
        stack.axis = .horizontal
        stack.alignment = .firstBaseline
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { nil }

    func show(_ row: PersonalizationOrderTotals.Row) {
        let labelStyle = emphasized ? PersonalizationTypography.lgEmphasized : PersonalizationTypography.lgDefault
        label.attributedText = labelStyle.attributed(row.label, color: PersonalizationColor.textPrimary)
        let noteText = row.note ?? ""
        note.attributedText = PersonalizationTypography.lgDefault.attributed(noteText, color: PersonalizationColor.textHint)
        note.isHidden = noteText.isEmpty
        value.attributedText = PersonalizationTypography.lgEmphasized.attributed(row.value, color: row.tone.color)
        accessibilityLabel = [row.label, noteText, row.value].filter { !$0.isEmpty }.joined(separator: ", ")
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
