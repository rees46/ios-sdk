import UIKit

/// Группа сообщений в списке: аватар, название, подробности, время и число непрочитанных.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Messages/Message group (688:7997). Фон
/// Background/Card, радиус Card, поля 12, шаг 12, рамка 1 снаружи Line/Generic Subtle, тень
/// Elevation 1. Аватар SM, название 16/20 полужирное, подробности 14/20 Text/Secondary с переносом;
/// справа во всю высоту время 12/16 Text/Hint и под ним бейдж info SM. При нуле бейджа нет,
/// больше 99 — «99+».
///
/// Для VoiceOver группа — один элемент с числом непрочитанных.
public final class PersonalizationMessageGroup: UIControl {

    /// Аватар: инициалы, картинка и фон задаются на нём.
    public let avatar = PersonalizationAvatar(size: .sm)

    public var title: String? {
        didSet { applyTexts() }
    }

    public var details: String? {
        didSet { applyTexts() }
    }

    /// Время последнего сообщения строкой хоста.
    public var time: String? {
        didSet { applyTexts() }
    }

    /// Число непрочитанных.
    public var unreadCount: Int = 0 {
        didSet { applyTexts() }
    }

    public var onTap: (() -> Void)? {
        didSet { applyTexts() }
    }

    /// Как VoiceOver называет число непрочитанных.
    public var unreadLabel: (Int) -> String = { "\($0) unread" } {
        didSet { applyTexts() }
    }

    /// Больше этого числа на бейдже не бывает.
    private static let maximumShown = 99
    private static let titleStyle = PersonalizationTextStyle(size: 16, lineHeight: 20, tracking: 0, weight: .semibold)

    private let surface = UIView()
    private let border = CALayer()
    /// Второй слой тени Elevation 1: `CALayer` рисует одну тень, первую несёт слой карточки.
    private let secondShadow = CALayer()
    private let titleLabel = UILabel()
    private let detailsLabel = UILabel()
    private let timeLabel = UILabel()
    private let badge = PersonalizationBadge(size: .sm, view: .info)

    public init(title: String? = nil, details: String? = nil, time: String? = nil, unreadCount: Int = 0) {
        super.init(frame: .zero)
        self.title = title
        self.details = details
        self.time = time
        self.unreadCount = unreadCount
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        surface.backgroundColor = PersonalizationColor.backgroundCard
        surface.layer.cornerRadius = PersonalizationRadius.card  // 16
        surface.isUserInteractionEnabled = false
        surface.translatesAutoresizingMaskIntoConstraints = false
        addSubview(surface)
        layer.insertSublayer(secondShadow, below: surface.layer)
        border.borderWidth = 1
        layer.insertSublayer(border, above: surface.layer)

        titleLabel.numberOfLines = 0
        detailsLabel.numberOfLines = 0
        let texts = UIStackView(arrangedSubviews: [titleLabel, detailsLabel])
        texts.axis = .vertical
        for label in [titleLabel, detailsLabel] {
            label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
            // Уступают время и бейдж только самим себе: тексты переносятся.
            label.setContentCompressionResistancePriority(UILayoutPriority(749), for: .horizontal)
        }

        // Правая колонка во всю высоту: время сверху, бейдж снизу.
        let side = UIView()
        for view in [timeLabel, badge] {
            view.translatesAutoresizingMaskIntoConstraints = false
            side.addSubview(view)
        }
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [avatar, texts, side])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = PersonalizationSpacing.lg  // 12
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        let inset = PersonalizationSpacing.lg  // 12
        let hug = side.widthAnchor.constraint(equalToConstant: 0)
        // Сильнее прижатия текстов: лишнюю ширину берут они.
        hug.priority = .defaultHigh
        NSLayoutConstraint.activate([
            surface.topAnchor.constraint(equalTo: topAnchor),
            surface.bottomAnchor.constraint(equalTo: bottomAnchor),
            surface.leadingAnchor.constraint(equalTo: leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            side.heightAnchor.constraint(equalTo: row.heightAnchor),
            timeLabel.topAnchor.constraint(equalTo: side.topAnchor),
            timeLabel.trailingAnchor.constraint(equalTo: side.trailingAnchor),
            timeLabel.leadingAnchor.constraint(greaterThanOrEqualTo: side.leadingAnchor),
            badge.topAnchor.constraint(greaterThanOrEqualTo: timeLabel.bottomAnchor, constant: PersonalizationSpacing.sm),
            badge.bottomAnchor.constraint(equalTo: side.bottomAnchor),
            badge.trailingAnchor.constraint(equalTo: side.trailingAnchor),
            badge.leadingAnchor.constraint(greaterThanOrEqualTo: side.leadingAnchor),
            hug
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applyTexts()
        applyLayers()
    }

    @objc private func tapped() {
        onTap?()
    }

    private func applyTexts() {
        titleLabel.attributedText = title.map { Self.titleStyle.attributed($0, color: PersonalizationColor.textPrimary) }
        titleLabel.isHidden = (title ?? "").isEmpty
        detailsLabel.attributedText = details.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textSecondary)
        }
        detailsLabel.isHidden = (details ?? "").isEmpty
        timeLabel.attributedText = time.map {
            PersonalizationTypography.xsDefault.attributed($0, color: PersonalizationColor.textHint, alignment: .right)
        }
        badge.text = unreadCount > Self.maximumShown ? "\(Self.maximumShown)+" : "\(unreadCount)"
        badge.isHidden = unreadCount <= 0

        let unread = unreadCount > 0 ? unreadLabel(unreadCount) : nil
        accessibilityLabel = [title, details, time, unread].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        accessibilityTraits = onTap == nil ? .staticText : .button
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        onTap != nil && super.point(inside: point, with: event)
    }

    // MARK: - Рамка и тень

    public override func layoutSubviews() {
        super.layoutSubviews()
        let radius = PersonalizationRadius.card
        let path = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.shadowPath = path
        secondShadow.frame = bounds
        secondShadow.shadowPath = path
        // Рамка снаружи: на её толщину шире карточки.
        border.frame = bounds.insetBy(dx: -border.borderWidth, dy: -border.borderWidth)
        border.cornerRadius = radius + border.borderWidth
        CATransaction.commit()
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // cgColor рамки и тени не переключается на смену темы сам.
        applyLayers()
    }

    private func applyLayers() {
        border.borderColor = PersonalizationColor.lineGenericSubtle.resolvedColor(with: traitCollection).cgColor
        for (shadow, target) in zip(PersonalizationElevation.e1, [layer, secondShadow]) { shadow.apply(to: target) }
    }
}
