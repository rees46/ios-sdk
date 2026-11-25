import UIKit

/// Плашка корзины у нижнего края: сумма и кнопка оформления.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Modal/Template/Shopping cart (665:13604).
/// `PersonalizationModalBar`: слева подпись 16/24 Text/Secondary и под ней сумма 20/32 полужирная
/// Text/Primary со старой 16/24 полужирной Text/Hint (не зачёркнутой), через 8 по базовой линии;
/// справа кнопка primary MD. Всё из тёмной палитры в обеих темах. Когда сумма и кнопка в ряд
/// не влезают, кнопка уходит под текст.
public final class PersonalizationCartBar: UIView {

    public var caption: String? {
        didSet { applyTexts() }
    }

    public var total: String? {
        didSet { applyTexts() }
    }

    /// Сумма без скидки. `nil` или пустая — без неё.
    public var oldTotal: String? {
        didSet { applyTexts() }
    }

    /// Подпись кнопки. `nil` или пустая — без кнопки.
    public var actionText: String? {
        didSet { applyTexts() }
    }

    /// Нажимается ли кнопка: неактивная остаётся на месте.
    public var actionEnabled: Bool {
        get { button.isEnabled }
        set { button.isEnabled = newValue }
    }

    public var onAction: (() -> Void)?

    private let bar = PersonalizationModalBar()
    private let captionLabel = UILabel()
    private let totalLabel = UILabel()
    private let oldTotalLabel = UILabel()
    private lazy var totals = PersonalizationPairRow(
        totalLabel, oldTotalLabel, gap: PersonalizationSpacing.md, lineGap: 0, alignment: .firstBaseline
    )
    private let texts = UIStackView()
    private let button = PersonalizationButton(size: .md, view: .primary)
    private lazy var row = PersonalizationPairRow(
        texts, button, gap: PersonalizationSpacing.gapModal, lineGap: PersonalizationSpacing.lg, placement: .spaceBetween
    )

    public init(caption: String? = nil, total: String? = nil, oldTotal: String? = nil, actionText: String? = nil) {
        super.init(frame: .zero)
        self.caption = caption
        self.total = total
        self.oldTotal = oldTotal
        self.actionText = actionText
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        captionLabel.numberOfLines = 0
        texts.axis = .vertical
        texts.alignment = .leading
        texts.addArrangedSubview(captionLabel)
        texts.addArrangedSubview(totals)
        button.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        bar.content = [row]
        bar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bar)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: topAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyTexts()
    }

    @objc private func actionTapped() {
        onAction?()
    }

    private func applyTexts() {
        captionLabel.attributedText = caption.map {
            PersonalizationTypography.baseDefault.attributed($0, color: PersonalizationColor.textSecondary)
        }
        captionLabel.isHidden = (caption ?? "").isEmpty
        totalLabel.attributedText = total.map {
            PersonalizationTypography.xlEmphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        oldTotalLabel.attributedText = oldTotal.map {
            PersonalizationTypography.baseEmphasized.attributed($0, color: PersonalizationColor.textHint)
        }
        oldTotalLabel.isHidden = (oldTotal ?? "").isEmpty
        button.text = actionText
        button.isHidden = (actionText ?? "").isEmpty
        totals.update()
        row.update()
    }
}
