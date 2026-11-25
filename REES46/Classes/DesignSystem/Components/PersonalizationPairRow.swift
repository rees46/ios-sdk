import UIKit

/// Ряд из двух частей, который не сжимает их, а переносит вторую на следующую строку, когда
/// вместе они не влезают: цена со старой ценой, кнопки карточки корзины, имя с датой.
///
/// Решение принимается по естественным ширинам частей на каждой раскладке, своя ширина ряда —
/// обе части в строку. Скрытая часть места не держит; после смены текстов и видимости нужен
/// `update()`.
final class PersonalizationPairRow: UIView {

    enum Placement {
        /// Вторая сразу за первой.
        case start
        /// Вторая у конца ряда.
        case spaceBetween
    }

    enum Alignment {
        case center, firstBaseline
    }

    private let first: UIView
    private let second: UIView
    private let gap: CGFloat
    private let lineGap: CGFloat
    private let placement: Placement
    private let alignment: Alignment
    private let wrappedToEnd: Bool
    private var active: [NSLayoutConstraint] = []
    private var layoutKey: LayoutKey?

    /// От чего зависит набор ограничений.
    private struct LayoutKey: Equatable {
        let first: Bool
        let second: Bool
        let wraps: Bool
    }

    /// - Parameters:
    ///   - gap: зазор частей в строке.
    ///   - lineGap: зазор строк после переноса.
    ///   - wrappedToEnd: перенесённая часть стоит у конца строки, а не у начала.
    init(
        _ first: UIView,
        _ second: UIView,
        gap: CGFloat,
        lineGap: CGFloat,
        placement: Placement = .start,
        alignment: Alignment = .center,
        wrappedToEnd: Bool = false
    ) {
        self.first = first
        self.second = second
        self.gap = gap
        self.lineGap = lineGap
        self.placement = placement
        self.alignment = alignment
        self.wrappedToEnd = wrappedToEnd
        super.init(frame: .zero)
        setContentCompressionResistancePriority(UILayoutPriority(500), for: .horizontal)
        for view in [first, second] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        limitLabels()
        apply(wraps: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Части поменяли текст или видимость.
    func update() {
        apply(wraps: bounds.width > 0 && needsWrap(bounds.width))
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: naturalWidth, height: UIView.noIntrinsicMetric)
    }

    override func layoutSubviews() {
        limitLabels()
        if bounds.width > 0 { apply(wraps: needsWrap(bounds.width)) }
        super.layoutSubviews()
    }

    /// Подписи переносятся по ширине ряда. Сами они берут свою прошлую ширину и после узкой
    /// раскладки остались бы узкими.
    private func limitLabels() {
        let width = bounds.width > 0 ? bounds.width : 10_000
        let parts = [first, second].flatMap { ($0 as? UIStackView)?.arrangedSubviews ?? [$0] }
        for case let label as UILabel in parts where label.preferredMaxLayoutWidth != width {
            label.preferredMaxLayoutWidth = width
        }
    }

    private func needsWrap(_ width: CGFloat) -> Bool {
        guard !first.isHidden, !second.isHidden else { return false }
        return naturalWidth > width + 0.5
    }

    private var naturalWidth: CGFloat {
        let widths = [first, second].filter { !$0.isHidden }.map(naturalWidth)
        return widths.reduce(0, +) + (widths.count > 1 ? gap : 0)
    }

    private func naturalWidth(_ view: UIView) -> CGFloat {
        // Подпись — по своему тексту в одну строку, без ограничений ряда вокруг неё.
        if let label = view as? UILabel {
            return label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)).width
        }
        return view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
    }

    private func apply(wraps: Bool) {
        let key = LayoutKey(first: !first.isHidden, second: !second.isHidden, wraps: wraps)
        guard key != layoutKey else { return }
        layoutKey = key
        NSLayoutConstraint.deactivate(active)
        switch (key.first, key.second) {
        case (true, true): active = wraps ? column() : row()
        case (true, false): active = alone(first, atEnd: false)
        case (false, true): active = alone(second, atEnd: placement == .spaceBetween)
        case (false, false): active = [heightAnchor.constraint(equalToConstant: 0)]
        }
        NSLayoutConstraint.activate(active)
    }

    private func row() -> [NSLayoutConstraint] {
        var result = [first.leadingAnchor.constraint(equalTo: leadingAnchor)]
        switch placement {
        case .start:
            result.append(second.leadingAnchor.constraint(equalTo: first.trailingAnchor, constant: gap))
            result.append(second.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor))
        case .spaceBetween:
            result.append(second.leadingAnchor.constraint(greaterThanOrEqualTo: first.trailingAnchor, constant: gap))
            result.append(second.trailingAnchor.constraint(equalTo: trailingAnchor))
        }
        switch alignment {
        case .center:
            result.append(first.centerYAnchor.constraint(equalTo: centerYAnchor))
            result.append(second.centerYAnchor.constraint(equalTo: centerYAnchor))
        case .firstBaseline:
            result.append(second.firstBaselineAnchor.constraint(equalTo: first.firstBaselineAnchor))
        }
        return result + hugging([first, second])
    }

    private func column() -> [NSLayoutConstraint] {
        let end = wrappedToEnd
            ? second.trailingAnchor.constraint(equalTo: trailingAnchor)
            : second.leadingAnchor.constraint(equalTo: leadingAnchor)
        return [
            first.topAnchor.constraint(equalTo: topAnchor),
            first.leadingAnchor.constraint(equalTo: leadingAnchor),
            first.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            second.topAnchor.constraint(equalTo: first.bottomAnchor, constant: lineGap),
            second.bottomAnchor.constraint(equalTo: bottomAnchor),
            second.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            second.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            end
        ]
    }

    private func alone(_ view: UIView, atEnd: Bool) -> [NSLayoutConstraint] {
        let edge = atEnd
            ? view.trailingAnchor.constraint(equalTo: trailingAnchor)
            : view.leadingAnchor.constraint(equalTo: leadingAnchor)
        return [
            view.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            view.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            edge
        ] + hugging([view])
    }

    /// Высота ряда — по самой высокой части. Остальные при этом сохраняют свою высоту, поэтому
    /// слабее всего, что держит высоту части, но сильнее свободного места рядом.
    private func hugging(_ views: [UIView]) -> [NSLayoutConstraint] {
        views.flatMap { view -> [NSLayoutConstraint] in
            let top = view.topAnchor.constraint(equalTo: topAnchor)
            let bottom = view.bottomAnchor.constraint(equalTo: bottomAnchor)
            top.priority = UILayoutPriority(2)
            bottom.priority = UILayoutPriority(2)
            return [
                view.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
                view.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
                top, bottom
            ]
        }
    }
}
