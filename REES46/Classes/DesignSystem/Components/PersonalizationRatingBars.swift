import UIKit

/// Распределение оценок: пять строк от 5 до 1.
///
/// Источник: Figma Mobile SDK UI Kit, страница Product reviews (699:15086). Строка 28 с шагом 8:
/// цифра 18/28 Text/Hint и через 2 звезда 16 Semantic/Warning Subtle, полоса
/// `PersonalizationProgressBar` и число 18/28 полужирное Text/Primary у правого края. Цифры
/// и числа во всех строках одной ширины, по самому широкому.
public final class PersonalizationRatingBars: UIView {

    /// Сколько оценок: 5★, 4★, 3★, 2★, 1★. Недостающие — нули.
    public var counts: [Int] {
        didSet { applyCounts() }
    }

    /// Нажатие на строку: сколько звёзд. `nil` — строки не нажимаются.
    public var onRowTap: ((Int) -> Void)? {
        didSet { applyCounts() }
    }

    /// Как VoiceOver называет строку: звёзды и число отзывов.
    public var rowLabel: (Int, Int) -> String = { stars, reviews in
        "\(stars) \(stars == 1 ? "star" : "stars"), \(reviews) \(reviews == 1 ? "review" : "reviews")"
    } {
        didSet { applyCounts() }
    }

    private let rows: [Row]

    public init(counts: [Int] = []) {
        self.counts = counts
        rows = Self.makeRows()
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        counts = []
        rows = Self.makeRows()
        super.init(coder: coder)
        setup()
    }

    private static func makeRows() -> [Row] {
        (1...5).reversed().map(Row.init)
    }

    private func setup() {
        let column = UIStackView(arrangedSubviews: rows)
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
        if let first = rows.first {
            for row in rows.dropFirst() {
                row.digitLabel.widthAnchor.constraint(equalTo: first.digitLabel.widthAnchor).isActive = true
                row.countLabel.widthAnchor.constraint(equalTo: first.countLabel.widthAnchor).isActive = true
            }
        }
        for row in rows {
            row.onTap = { [weak self] in self?.onRowTap?(row.stars) }
        }
        applyCounts()
    }

    private func applyCounts() {
        let values = rows.indices.map { counts.indices.contains($0) ? max(counts[$0], 0) : 0 }
        let total = values.reduce(0, +)
        for (row, value) in zip(rows, values) {
            row.show(
                count: value,
                share: total > 0 ? CGFloat(value) / CGFloat(total) : 0,
                label: rowLabel(row.stars, value),
                tappable: onRowTap != nil
            )
        }
    }

    final class Row: UIControl {

        private static let height: CGFloat = 28
        private static let starSide: CGFloat = 16

        let stars: Int
        let digitLabel = UILabel()
        let countLabel = UILabel()
        let bar = PersonalizationProgressBar()
        var onTap: (() -> Void)?

        private var isTappable = false

        init(stars: Int) {
            self.stars = stars
            super.init(frame: .zero)
            digitLabel.attributedText = PersonalizationTypography.lgDefault.attributed("\(stars)", color: PersonalizationColor.textHint)
            let star = UIImageView(image: PersonalizationIcons.starFill)
            star.tintColor = PersonalizationColor.semanticWarningSubtle
            star.contentMode = .scaleAspectFit
            for label in [digitLabel, countLabel] {
                // Не `.required`: подписи строк одной ширины, и узкие растянуты под самую широкую.
                label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
                label.setContentCompressionResistancePriority(.required, for: .horizontal)
            }
            let mark = UIStackView(arrangedSubviews: [digitLabel, star])
            mark.axis = .horizontal
            mark.alignment = .center
            mark.spacing = PersonalizationSpacing.xs  // 2
            let row = UIStackView(arrangedSubviews: [mark, bar, countLabel])
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = PersonalizationSpacing.md  // 8
            row.isUserInteractionEnabled = false
            row.translatesAutoresizingMaskIntoConstraints = false
            addSubview(row)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(greaterThanOrEqualToConstant: Self.height),
                star.widthAnchor.constraint(equalToConstant: Self.starSide),
                star.heightAnchor.constraint(equalToConstant: Self.starSide),
                row.topAnchor.constraint(equalTo: topAnchor),
                row.bottomAnchor.constraint(equalTo: bottomAnchor),
                row.leadingAnchor.constraint(equalTo: leadingAnchor),
                row.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
            addTarget(self, action: #selector(tapped), for: .touchUpInside)
            isAccessibilityElement = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        @objc private func tapped() { onTap?() }

        func show(count: Int, share: CGFloat, label: String, tappable: Bool) {
            let alignment: NSTextAlignment = effectiveUserInterfaceLayoutDirection == .rightToLeft ? .left : .right
            countLabel.attributedText = PersonalizationTypography.lgEmphasized.attributed("\(count)", color: PersonalizationColor.textPrimary, alignment: alignment)
            bar.value = share
            isTappable = tappable
            accessibilityLabel = label
            accessibilityTraits = tappable ? .button : .staticText
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            isTappable && super.point(inside: point, with: event)
        }
    }
}
