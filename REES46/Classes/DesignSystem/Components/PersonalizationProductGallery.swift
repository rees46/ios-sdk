import UIKit

/// Галерея товара: картинки по одной, точки, бейдж и сердце.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Product/Details (817:19561). Квадратные картинки
/// во всю ширину со скруглением Button LG, через 4 — точки полосками. Бейдж SM (по умолчанию warning)
/// в 12 от левого и нижнего краёв картинки, сердце LG в 12 от верхнего и правого; на листание они
/// не сдвигаются. Одна картинка — без точек и без листания, ни одной — заглушка.
///
/// Без `onFavoriteChange` сердца нет. Картинки адресом хост грузит сам в `imageLoader`.
/// Справа налево порядок картинок переворачивается.
public final class PersonalizationProductGallery: UIView {

    public var images: [PersonalizationImageSource] = [] {
        didSet {
            pager.images = images
            selectedIndex = pager.selectedIndex
            applyDots()
        }
    }

    /// Загружает картинку по адресу.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        get { pager.imageLoader }
        set { pager.imageLoader = newValue }
    }

    /// Номер картинки на экране. Заданный здесь `onIndexChange` не зовёт.
    public var selectedIndex: Int {
        get { pager.selectedIndex }
        set {
            pager.selectedIndex = newValue
            dots.selectedIndex = pager.selectedIndex
        }
    }

    /// Текст бейджа. `nil` или пустой — без бейджа.
    public var badgeText: String? {
        didSet { applyBadge() }
    }

    public var badgeView: PersonalizationBadge.View {
        get { badge.view }
        set { badge.view = newValue }
    }

    /// Товар в избранном. Нажатие на сердце меняет его само.
    public var isFavorite = false {
        didSet { heart.checked = isFavorite }
    }

    /// Картинку сменил пользователь.
    public var onIndexChange: ((Int) -> Void)?

    /// Нажатие на сердце: новое значение. `nil` — без сердца.
    public var onFavoriteChange: ((Bool) -> Void)? {
        didSet { applyHeart() }
    }

    /// Нажатие на картинку: её номер.
    public var onImageTap: ((Int) -> Void)? {
        get { pager.onTap }
        set { pager.onTap = newValue }
    }

    /// Как VoiceOver называет картинку: номер с единицы и всего.
    public var pageLabel: (Int, Int) -> String {
        get { pager.pageLabel }
        set { pager.pageLabel = newValue }
    }

    /// Подпись сердца для VoiceOver.
    public var favoriteLabel: String? = "Favorite" {
        didSet { heart.accessibilityLabel = favoriteLabel }
    }

    private let frameView = UIView()
    private let pager = PersonalizationPhotoPager(contentMode: .scaleAspectFill, placeholder: PersonalizationColor.neutral50)
    private let badge = PersonalizationBadge(size: .sm, view: .warning)
    private let heart = PersonalizationHeartBadge(size: .lg)
    private let dots = PersonalizationDots(view: .bar)

    public init(images: [PersonalizationImageSource] = []) {
        super.init(frame: .zero)
        setup()
        self.images = images
        pager.images = images
        applyDots()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        frameView.clipsToBounds = true
        // Заглушка галереи без картинок.
        frameView.backgroundColor = PersonalizationColor.neutral50
        frameView.layer.cornerRadius = PersonalizationRadius.buttonLg  // 12
        badge.isUserInteractionEnabled = false
        heart.accessibilityLabel = favoriteLabel
        heart.isHidden = true
        dots.isUserInteractionEnabled = false
        for view in [pager, badge, heart] {
            view.translatesAutoresizingMaskIntoConstraints = false
            frameView.addSubview(view)
        }
        let column = UIStackView(arrangedSubviews: [frameView, dots])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.sm  // 4
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        let inset = PersonalizationSpacing.lg  // 12
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            frameView.heightAnchor.constraint(equalTo: frameView.widthAnchor),
            pager.topAnchor.constraint(equalTo: frameView.topAnchor),
            pager.bottomAnchor.constraint(equalTo: frameView.bottomAnchor),
            pager.leadingAnchor.constraint(equalTo: frameView.leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: frameView.trailingAnchor),
            badge.leadingAnchor.constraint(equalTo: frameView.leadingAnchor, constant: inset),
            badge.bottomAnchor.constraint(equalTo: frameView.bottomAnchor, constant: -inset),
            badge.trailingAnchor.constraint(lessThanOrEqualTo: frameView.trailingAnchor, constant: -inset),
            heart.topAnchor.constraint(equalTo: frameView.topAnchor, constant: inset),
            heart.trailingAnchor.constraint(equalTo: frameView.trailingAnchor, constant: -inset)
        ])
        pager.onIndexChange = { [weak self] index in
            self?.dots.selectedIndex = index
            self?.onIndexChange?(index)
        }
        applyBadge()
        applyDots()
    }

    private func applyDots() {
        dots.count = images.count
        dots.selectedIndex = pager.selectedIndex
        dots.isHidden = images.count < 2
    }

    private func applyBadge() {
        badge.text = badgeText
        badge.isHidden = (badgeText ?? "").isEmpty
    }

    private func applyHeart() {
        heart.isHidden = onFavoriteChange == nil
        heart.onChange = onFavoriteChange == nil ? nil : { [weak self] checked in
            self?.isFavorite = checked
            self?.onFavoriteChange?(checked)
        }
    }
}
