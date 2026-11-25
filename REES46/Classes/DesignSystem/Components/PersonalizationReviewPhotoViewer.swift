import UIKit

/// Просмотр фото отзыва во весь экран.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Review/Preview uploaded photo (730:11980).
/// Фон Brand/Black в обеих темах, строка состояния светлая. Фото вписаны по ширине и стоят по центру
/// между верхом безопасной зоны и нижним блоком. «Назад» — кнопка-иконка MD secondary поверх тёмного,
/// в 16 от края и от верха безопасной зоны. Нижний блок 144 над полем 64 (или над нижней безопасной
/// зоной, если она больше): точки полосками и через 32 кнопка удаления — Semantic/Danger с `trash-can-alt`.
/// Удаление есть, только если задан `onRemove`; одно фото — без точек.
///
/// Показывается обычным `present(_:animated:)`. Удаление сообщает номер фото, новый список даёт
/// хост; пустой список закрывает просмотр. Фото адресом хост грузит сам в `imageLoader`.
public final class PersonalizationReviewPhotoViewer: UIViewController {

    public var photos: [PersonalizationImageSource] {
        didSet {
            pager.images = photos
            applyPhotos()
            if photos.isEmpty, !oldValue.isEmpty { close() }
        }
    }

    /// Номер фото на экране. Заданный здесь `onIndexChange` не зовёт.
    public var selectedIndex: Int {
        get { pager.selectedIndex }
        set {
            pager.selectedIndex = newValue
            dots.selectedIndex = pager.selectedIndex
        }
    }

    /// Загружает фото по адресу.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        get { pager.imageLoader }
        set { pager.imageLoader = newValue }
    }

    /// Фото сменил пользователь.
    public var onIndexChange: ((Int) -> Void)?

    /// Нажатие на удаление: номер фото. `nil` — без удаления.
    public var onRemove: ((Int) -> Void)? {
        didSet { removeButton.isHidden = onRemove == nil }
    }

    /// Просмотр закрыт: кнопкой, жестом VoiceOver или пустым списком.
    public var onClose: (() -> Void)?

    /// Подписи для VoiceOver.
    public var backLabel: String? = "Back" {
        didSet { backButton.accessibilityLabel = backLabel }
    }

    public var removeLabel: String? = "Remove photo" {
        didSet { removeButton.accessibilityLabel = removeLabel }
    }

    /// Как VoiceOver называет фото: номер с единицы и всего.
    public var pageLabel: (Int, Int) -> String {
        get { pager.pageLabel }
        set { pager.pageLabel = newValue }
    }

    private static let bottomBlock: CGFloat = 144
    private static let bottomSpace: CGFloat = PersonalizationSpacing.xl7  // 64

    private let pager = PersonalizationPhotoPager(contentMode: .scaleAspectFit, placeholder: .clear)
    private let dots = PersonalizationDots(view: .bar)
    private let backButton = PersonalizationButton(size: .md, view: .secondary, iconStart: PersonalizationIcons.angleLargeLeft)
    private let removeButton = PersonalizationButton(size: .md, view: .primary, iconStart: PersonalizationIcons.trashCanAlt)

    public init(photos: [PersonalizationImageSource], selectedIndex: Int = 0) {
        self.photos = photos
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalPresentationCapturesStatusBarAppearance = true
        pager.images = photos
        pager.selectedIndex = selectedIndex
    }

    required init?(coder: NSCoder) {
        photos = []
        super.init(coder: coder)
    }

    public override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    public override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = PersonalizationColor.brandBlack
        view.accessibilityViewIsModal = true

        backButton.onDark = true
        backButton.accessibilityLabel = backLabel
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        removeButton.fillColor = PersonalizationColor.semanticDanger
        removeButton.accessibilityLabel = removeLabel
        removeButton.addTarget(self, action: #selector(removeTapped), for: .touchUpInside)
        removeButton.isHidden = onRemove == nil
        dots.onDark = true

        let block = UIView()
        let controls = UIStackView(arrangedSubviews: [dots, removeButton])
        controls.axis = .vertical
        controls.alignment = .center
        controls.spacing = PersonalizationSpacing.xl4  // 32
        controls.translatesAutoresizingMaskIntoConstraints = false
        block.addSubview(controls)
        for part in [pager, block, backButton] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        let safe = view.safeAreaLayoutGuide
        let inset = PersonalizationSpacing.xl  // 16
        // Под блоком 64, а с большой безопасной зоной — она.
        let space = block.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -Self.bottomSpace)
        space.priority = .defaultHigh
        NSLayoutConstraint.activate([
            pager.topAnchor.constraint(equalTo: safe.topAnchor),
            pager.bottomAnchor.constraint(equalTo: block.topAnchor),
            pager.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            block.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            block.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            block.heightAnchor.constraint(equalToConstant: Self.bottomBlock),
            block.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -Self.bottomSpace),
            block.bottomAnchor.constraint(lessThanOrEqualTo: safe.bottomAnchor),
            space,
            controls.centerXAnchor.constraint(equalTo: block.centerXAnchor),
            controls.centerYAnchor.constraint(equalTo: block.centerYAnchor),
            controls.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: inset),
            backButton.topAnchor.constraint(equalTo: safe.topAnchor, constant: inset),
            backButton.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: inset)
        ])
        pager.onIndexChange = { [weak self] index in
            self?.dots.selectedIndex = index
            self?.onIndexChange?(index)
        }
        applyPhotos()
    }

    private func applyPhotos() {
        dots.count = photos.count
        dots.selectedIndex = pager.selectedIndex
        dots.isHidden = photos.count < 2
        removeButton.isHidden = onRemove == nil || photos.isEmpty
    }

    @objc private func backTapped() {
        close()
    }

    @objc private func removeTapped() {
        guard !photos.isEmpty else { return }
        onRemove?(selectedIndex)
    }

    /// Закрывает просмотр.
    public func close() {
        if presentingViewController != nil { dismiss(animated: true) }
        onClose?()
    }

    public override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }
}
