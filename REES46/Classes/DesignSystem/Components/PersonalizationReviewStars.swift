import UIKit

/// Пять звёзд отзыва.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Rating/Review (708:10763). LG 32, MD 24, SM 20,
/// шаг 2. Заполненные — Semantic/Warning Subtle, пустые — Semantic/Neutral Subtle.
/// Половинок в макете нет: оценка округляется до целой звезды.
///
/// С `onChange` звёзды выбирают оценку: касанием и ведением пальца, от 1 до 5. Площадка касания
/// по высоте не меньше 44. Без него касания проходят сквозь них.
public final class PersonalizationReviewStars: UIControl {

    public enum Size {
        case lg, md, sm

        var side: CGFloat {
            switch self {
            case .lg: return 32
            case .md: return 24
            case .sm: return 20
            }
        }
    }

    /// Сколько звёзд в ряду.
    public static let count = 5

    private static let gap = PersonalizationSpacing.xs  // 2

    /// Оценка от 0 до 5; лишнее отсекается.
    public var rating: Double {
        didSet { applyRating() }
    }

    public var size: Size {
        didSet { applySize() }
    }

    /// Оценку выбрал пользователь: от 1 до 5. `nil` — звёзды только показывают.
    public var onChange: ((Int) -> Void)? {
        didSet { applyRating() }
    }

    /// Сколько звёзд заполнено.
    public var filledStars: Int {
        guard rating.isFinite else { return 0 }
        return Int(min(max(rating, 0), Double(Self.count)).rounded())
    }

    private let stack = UIStackView()
    private let stars = (0..<count).map { _ in UIImageView() }
    private var sides: [NSLayoutConstraint] = []
    /// Оценка до касания: вернётся, если жест отберёт прокрутка.
    private var ratingBeforeTouch: Double?

    public init(rating: Double = 0, size: Size = .md, onChange: ((Int) -> Void)? = nil) {
        self.rating = rating
        self.size = size
        self.onChange = onChange
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.rating = 0
        self.size = .md
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stack.axis = .horizontal
        stack.spacing = Self.gap
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        for star in stars {
            star.image = PersonalizationIcons.starFill
            star.contentMode = .scaleAspectFit
            stack.addArrangedSubview(star)
        }
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            // Ряд прижат к началу: растянутый хостом компонент звёзд не разъезжает.
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])
        isAccessibilityElement = true
        applySize()
        applyRating()
    }

    private func applySize() {
        NSLayoutConstraint.deactivate(sides)
        sides = stars.flatMap { [
            $0.widthAnchor.constraint(equalToConstant: size.side),
            $0.heightAnchor.constraint(equalToConstant: size.side)
        ] }
        NSLayoutConstraint.activate(sides)
        invalidateIntrinsicContentSize()
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: size.side * CGFloat(Self.count) + Self.gap * CGFloat(Self.count - 1), height: size.side)
    }

    private func applyRating() {
        let filled = filledStars
        for (index, star) in stars.enumerated() {
            star.tintColor = index < filled ? PersonalizationColor.semanticWarningSubtle : PersonalizationColor.neutralSubtle
        }
        accessibilityValue = "\(filled)/\(Self.count)"
        accessibilityTraits = onChange == nil ? .staticText : .adjustable
    }

    // MARK: - Выбор оценки

    /// Ставит выбранную пользователем оценку и сообщает о ней, если она новая.
    private func choose(_ value: Int) {
        let value = min(max(value, 1), Self.count)
        guard value != filledStars else { return }
        rating = Double(value)
        onChange?(value)
        sendActions(for: .valueChanged)
    }

    /// Звезда под точкой ряда: от 1 до 5, шаг звезды — её сторона и зазор.
    func star(at x: CGFloat) -> Int {
        let width = intrinsicContentSize.width
        let distance = effectiveUserInterfaceLayoutDirection == .rightToLeft ? width - x : x
        return min(max(Int((distance / (size.side + Self.gap)).rounded(.down)) + 1, 1), Self.count)
    }

    public override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard onChange != nil else { return false }
        ratingBeforeTouch = rating
        choose(star(at: touch.location(in: stack).x))
        return true
    }

    public override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        choose(star(at: touch.location(in: stack).x))
        return true
    }

    public override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        ratingBeforeTouch = nil
    }

    public override func cancelTracking(with event: UIEvent?) {
        guard let before = ratingBeforeTouch else { return }
        ratingBeforeTouch = nil
        guard before != rating else { return }
        rating = before
        onChange?(filledStars)
        sendActions(for: .valueChanged)
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        onChange != nil && PersonalizationTouchArea.contains(point, in: bounds)
    }

    public override func accessibilityIncrement() {
        if onChange != nil { choose(filledStars + 1) }
    }

    public override func accessibilityDecrement() {
        if onChange != nil { choose(filledStars - 1) }
    }
}
