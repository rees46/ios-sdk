import UIKit

/// Аватар: инициалы на цветном фоне или картинка. Фон — `view`: по умолчанию Neutral Subtle,
/// ещё Semantic/Info, Success, Warning и Danger Subtle; инициалы во всех видах Text/Secondary.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Avatar (688:8058). LG 80 радиус 12, MD 60 радиус 10,
/// SM 40 радиус 8; инициалы 30/40, 24/36 и 18/28 полужирным, Text/Secondary. Картинка заполняет
/// квадрат с обрезкой, пока её нет — видны инициалы.
public final class PersonalizationAvatar: UIView {

    public enum Size {
        case lg, md, sm

        var side: CGFloat {
            switch self {
            case .lg: return 80
            case .md: return 60
            case .sm: return 40
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .lg: return PersonalizationRadius.buttonLg  // 12
            case .md: return PersonalizationRadius.buttonMd  // 10
            case .sm: return PersonalizationRadius.buttonSm  // 8
            }
        }

        var textStyle: PersonalizationTextStyle {
            switch self {
            case .lg: return PersonalizationTypography.xl3Emphasized
            case .md: return PersonalizationTypography.xl2Emphasized
            case .sm: return PersonalizationTypography.lgEmphasized
            }
        }
    }

    /// Фон под инициалами.
    public enum View {
        case neutral, info, success, warning, danger

        var backgroundColor: UIColor {
            switch self {
            case .neutral: return PersonalizationColor.neutralSubtle
            case .info: return PersonalizationColor.semanticInfoSubtle
            case .success: return PersonalizationColor.semanticSuccessSubtle
            case .warning: return PersonalizationColor.semanticWarningSubtle
            case .danger: return PersonalizationColor.semanticDangerSubtle
            }
        }
    }

    public var view: View {
        didSet { backgroundColor = view.backgroundColor }
    }

    /// Инициалы: видны, пока нет картинки.
    public var initials: String? {
        didSet { applyText() }
    }

    public var size: Size {
        didSet {
            applySize()
            applyText()
        }
    }

    /// Готовая картинка.
    public var image: UIImage? {
        get { imageView.image }
        set { imageView.image = newValue }
    }

    /// Загружает картинку в переданную вью; зовётся, когда задан. Пока картинки нет, видны инициалы.
    public var imageLoader: ((UIImageView) -> Void)? {
        didSet { imageLoader?(imageView) }
    }

    private let label = UILabel()
    private let imageView = ImageView()
    private var sides: [NSLayoutConstraint] = []

    public init(initials: String? = nil, size: Size = .md, image: UIImage? = nil, view: View = .neutral) {
        self.initials = initials
        self.size = size
        self.view = view
        super.init(frame: .zero)
        setup()
        imageView.image = image
    }

    required init?(coder: NSCoder) {
        self.size = .md
        self.view = .neutral
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        clipsToBounds = true
        backgroundColor = view.backgroundColor
        label.numberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.onChange = { [weak self] in self?.applyText() }
        addSubview(imageView)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: PersonalizationSpacing.sm),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        // Квадрат не растягивается: в строке рядом с именем тянуться должно имя.
        for axis in [NSLayoutConstraint.Axis.horizontal, .vertical] {
            setContentHuggingPriority(.required, for: axis)
        }
        isAccessibilityElement = true
        accessibilityTraits = .image
        applySize()
        applyText()
    }

    private func applySize() {
        layer.cornerRadius = size.cornerRadius
        NSLayoutConstraint.deactivate(sides)
        sides = [
            widthAnchor.constraint(equalToConstant: size.side),
            heightAnchor.constraint(equalToConstant: size.side)
        ]
        NSLayoutConstraint.activate(sides)
    }

    private func applyText() {
        accessibilityLabel = initials
        // Под картинкой с прозрачностью инициалы бы просвечивали.
        label.isHidden = imageView.image != nil
        label.attributedText = initials.map {
            size.textStyle.attributed($0, color: PersonalizationColor.textSecondary, alignment: .center, lineBreak: .byClipping)
        }
    }

    /// Сообщает о картинке, которую загрузчик хоста поставит позже сам.
    private final class ImageView: UIImageView {
        var onChange: (() -> Void)?

        override var image: UIImage? {
            didSet { onChange?() }
        }
    }
}
