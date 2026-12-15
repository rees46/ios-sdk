import UIKit

/// Фото отзыва: ряд плиток 60x60.
///
/// Источник: Figma Mobile SDK UI Kit, компоненты Card/Review/Uploaded photos (730:11446) и
/// Image/Uploaded photo preview (730:11226). Шаг 8, радиус Button SM, рамка 1 внутри Line/Generic
/// Subtle, картинка заполняет плитку. С `onRemove` в правом верхнем углу плашка 18x18
/// Brand/Background с `trash-can-alt-fill` 16 Semantic/Danger; с `onAdd`, пока фото меньше
/// `maxPhotos`, в конце пустая плитка с `plus-large` 24 Text/Hint. Не влезающие плитки
/// прокручиваются.
///
/// Плитка целиком открывает фото, её угол 28x28 удаляет: середина плитки в него не входит. Фото
/// адресом хост грузит сам в `imageLoader`.
public final class PersonalizationReviewPhotos: UIView {

    static let side: CGFloat = 60

    public var photos: [PersonalizationImageSource] = [] {
        didSet { if oldValue != photos { rebuild() } }
    }

    /// Сколько фото можно добавить.
    public var maxPhotos = 5 {
        didSet { rebuild() }
    }

    /// Загружает фото по адресу.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { rebuild() }
    }

    /// Нажатие на плитку: номер фото.
    public var onPhotoTap: ((Int) -> Void)? {
        didSet { if (oldValue == nil) != (onPhotoTap == nil) { rebuild() } }
    }

    /// Нажатие на удаление: номер фото. `nil` — фото не правятся.
    public var onRemove: ((Int) -> Void)? {
        didSet { if (oldValue == nil) != (onRemove == nil) { rebuild() } }
    }

    /// Нажатие на пустую плитку. `nil` — без неё.
    public var onAdd: (() -> Void)? {
        didSet { if (oldValue == nil) != (onAdd == nil) { rebuild() } }
    }

    /// Как VoiceOver называет фото: номер с единицы и всего.
    public var photoLabel: (Int, Int) -> String = { "Photo \($0) of \($1)" } {
        didSet { rebuild() }
    }

    /// Подписи кнопок для VoiceOver.
    public var removeLabel: String? = "Remove photo" {
        didSet { rebuild() }
    }

    public var addLabel: String? = "Add photo" {
        didSet { rebuild() }
    }

    private let scroll = UIScrollView()
    private let row = UIStackView()
    private lazy var height = heightAnchor.constraint(equalToConstant: 0)

    public init(photos: [PersonalizationImageSource] = []) {
        super.init(frame: .zero)
        self.photos = photos
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        scroll.showsHorizontalScrollIndicator = false
        row.axis = .horizontal
        row.spacing = PersonalizationSpacing.md  // 8
        for view in [scroll, row] { view.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(scroll)
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            height,
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        ])
        rebuild()
    }

    private func rebuild() {
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, photo) in photos.enumerated() {
            let tile = Tile()
            photo.show(in: tile.imageView, loader: imageLoader)
            tile.isPhotoTappable = onPhotoTap != nil
            tile.onTap = { [weak self] in self?.onPhotoTap?(index) }
            tile.onRemove = onRemove == nil ? nil : { [weak self] in self?.onRemove?(index) }
            tile.accessibilityLabel = photoLabel(index + 1, photos.count)
            tile.removeLabel = removeLabel
            row.addArrangedSubview(tile)
        }
        if onAdd != nil, photos.count < maxPhotos {
            let tile = Tile()
            tile.showPlaceholder()
            tile.onTap = { [weak self] in self?.onAdd?() }
            tile.accessibilityLabel = addLabel
            row.addArrangedSubview(tile)
        }
        // Пустой ряд места не держит.
        height.constant = row.arrangedSubviews.isEmpty ? 0 : Self.side
    }

    // MARK: - Плитка

    final class Tile: UIControl {

        private static let plusSide: CGFloat = 24

        let imageView = UIImageView()
        var onTap: (() -> Void)?

        var isPhotoTappable = true {
            didSet { accessibilityTraits = isPhotoTappable ? [.image, .button] : .image }
        }

        /// Удаление: плашка в углу. `nil` — без неё.
        var onRemove: (() -> Void)? {
            didSet {
                remove.isHidden = onRemove == nil
                applyActions()
            }
        }

        var removeLabel: String? {
            didSet { applyActions() }
        }

        let remove = RemoveCorner()
        private let plus = UIImageView(image: PersonalizationIcons.plusLarge)

        init() {
            super.init(frame: .zero)
            clipsToBounds = true
            layer.cornerRadius = PersonalizationRadius.buttonSm  // 8
            // Рамка у картинки, а не у плитки: у той она легла бы поверх плашки.
            imageView.layer.cornerRadius = PersonalizationRadius.buttonSm
            imageView.layer.borderWidth = 1
            backgroundColor = PersonalizationColor.neutral50
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            plus.contentMode = .scaleAspectFit
            plus.tintColor = PersonalizationColor.textHint
            plus.isHidden = true
            remove.isHidden = true
            remove.addTarget(self, action: #selector(removeTapped), for: .touchUpInside)
            for view in [imageView, plus, remove] {
                view.translatesAutoresizingMaskIntoConstraints = false
                addSubview(view)
            }
            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: side),
                heightAnchor.constraint(equalToConstant: side),
                imageView.topAnchor.constraint(equalTo: topAnchor),
                imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
                imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
                imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
                plus.centerXAnchor.constraint(equalTo: centerXAnchor),
                plus.centerYAnchor.constraint(equalTo: centerYAnchor),
                plus.widthAnchor.constraint(equalToConstant: Self.plusSide),
                plus.heightAnchor.constraint(equalToConstant: Self.plusSide),
                remove.topAnchor.constraint(equalTo: topAnchor),
                remove.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
            addTarget(self, action: #selector(tapped), for: .touchUpInside)
            isAccessibilityElement = true
            accessibilityTraits = [.image, .button]
            applyBorder()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func showPlaceholder() {
            backgroundColor = .clear
            plus.isHidden = false
            accessibilityTraits = .button
        }

        @objc private func tapped() { if isPhotoTappable { onTap?() } }
        @objc private func removeTapped() { onRemove?() }

        /// Плитка — один элемент VoiceOver, удаление — его действие.
        private func applyActions() {
            guard onRemove != nil, let removeLabel else {
                accessibilityCustomActions = nil
                return
            }
            accessibilityCustomActions = [UIAccessibilityCustomAction(name: removeLabel) { [weak self] _ in
                self?.onRemove?()
                return true
            }]
        }

        private func applyBorder() {
            imageView.layer.borderColor = PersonalizationColor.lineGenericSubtle.resolvedColor(with: traitCollection).cgColor
        }

        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            // cgColor не переключается на смену темы сам.
            applyBorder()
        }
    }

    /// Угол плитки, который удаляет фото: площадка 28x28, в её внешнем углу плашка 18x18 с полями 2
    /// со стороны картинки.
    final class RemoveCorner: UIControl {

        static let area: CGFloat = 28
        static let plateSide: CGFloat = 18
        private static let iconSide: CGFloat = 16

        let plate = UIView()
        let icon = UIImageView(image: PersonalizationIcons.trashCanAltFill)

        init() {
            super.init(frame: .zero)
            plate.backgroundColor = PersonalizationColor.brandBackground
            plate.layer.cornerRadius = PersonalizationRadius.md  // 6
            plate.isUserInteractionEnabled = false
            icon.tintColor = PersonalizationColor.semanticDanger
            icon.contentMode = .scaleAspectFit
            for view in [plate, icon] { view.translatesAutoresizingMaskIntoConstraints = false }
            addSubview(plate)
            plate.addSubview(icon)
            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: Self.area),
                heightAnchor.constraint(equalToConstant: Self.area),
                plate.topAnchor.constraint(equalTo: topAnchor),
                plate.trailingAnchor.constraint(equalTo: trailingAnchor),
                plate.widthAnchor.constraint(equalToConstant: Self.plateSide),
                plate.heightAnchor.constraint(equalToConstant: Self.plateSide),
                icon.topAnchor.constraint(equalTo: plate.topAnchor),
                icon.trailingAnchor.constraint(equalTo: plate.trailingAnchor),
                icon.widthAnchor.constraint(equalToConstant: Self.iconSide),
                icon.heightAnchor.constraint(equalToConstant: Self.iconSide)
            ])
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            // Скруглён угол, обращённый к картинке.
            plate.layer.maskedCorners = effectiveUserInterfaceLayoutDirection == .rightToLeft ? .layerMaxXMaxYCorner : .layerMinXMaxYCorner
        }
    }
}
