import UIKit

/// Блок товаров: заголовок, товары, у карусели — точки. Товары даёт хост.
///
/// Источник: Figma Mobile SDK UI Kit, секция Card — Recommender/Carousel (90:655),
/// Recommender/Grid (126:1944), Recommender/List (126:2551).
/// У карусели поля 16 со всех сторон, заголовок с кнопкой «Show all», лента и точки-полоски
/// под ней через 16; лента идёт от края до края блока, карточки начинаются в 16 от края.
/// У плитки и списка только заголовок, шаг 12.
///
/// Собран из `PersonalizationTitle`, `PersonalizationButton`,
/// `PersonalizationProductsList`, `PersonalizationDots`. Тот же блок с данными SDK —
/// `PersonalizationRecommenderBlock`: он сам грузит рекомендации или коллекцию.
public final class PersonalizationProductsBlock: UIView {

    public var layout: PersonalizationProductsList.Layout = .carousel {
        didSet { applyLayout() }
    }

    /// Заголовок. `nil` или пустая строка без кнопки «показать все» — блок без строки заголовка.
    public var text: String? {
        get { title.text }
        set {
            title.text = newValue
            applyLayout()
        }
    }

    /// Подпись кнопки «показать все» у карусели. `nil` — без кнопки.
    public var showAllText: String? {
        didSet {
            showAllButton.text = showAllText
            applyLayout()
        }
    }

    public var onShowAll: (() -> Void)?

    /// Точки под каруселью (showDots в макете). По умолчанию выключены: лента прокручивается
    /// свободно, а не постранично, и точка на каждый товар индикатором не служит.
    public var showDots: Bool = false {
        didSet { applyLayout() }
    }

    public var products: [PersonalizationProduct] {
        get { list.products }
        set {
            list.products = newValue
            dots.count = newValue.count
        }
    }

    public var imageLoader: ((UIImageView, PersonalizationProduct) -> Void)? {
        get { list.imageLoader }
        set { list.imageLoader = newValue }
    }

    public var onProductAction: ((PersonalizationProduct) -> Void)? {
        get { list.onProductAction }
        set { list.onProductAction = newValue }
    }

    /// Нажатие на карточку — открыть товар.
    public var onProductTap: ((PersonalizationProduct) -> Void)? {
        get { list.onProductTap }
        set { list.onProductTap = newValue }
    }

    /// Id товаров в избранном, см. `PersonalizationProductsList.favoriteIds`.
    public var favoriteIds: Set<String> {
        get { list.favoriteIds }
        set { list.favoriteIds = newValue }
    }

    /// Нажатие на сердце карточки: товар и новое значение. `nil` — карточки без сердец.
    public var onFavoriteChange: ((PersonalizationProduct, Bool) -> Void)? {
        get { list.onFavoriteChange }
        set { list.onFavoriteChange = newValue }
    }

    /// Пропорция картинок карточек, см. `PersonalizationProductCard.imageAspect`.
    public var imageAspect: PersonalizationProductImage.Aspect {
        get { list.imageAspect }
        set { list.imageAspect = newValue }
    }

    /// Рейтинг на карточках, см. `PersonalizationProductCard.showRating`.
    public var showRating: Bool {
        get { list.showRating }
        set { list.showRating = newValue }
    }

    private let stack = UIStackView()
    private let titleRow = UIView()
    private let dotsRow = UIView()
    /// Поля блока, которые зависят от вида: верх и низ стека, бока заголовка и точек.
    private var padded: [NSLayoutConstraint] = []
    private let title = PersonalizationTitle()
    private let showAllButton = PersonalizationButton(size: .sm, view: .ghost)
    private let list = PersonalizationProductsList()
    private let dots = PersonalizationDots()

    public init(layout: PersonalizationProductsList.Layout = .carousel) {
        super.init(frame: .zero)
        self.layout = layout
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stack.axis = .vertical
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        for (row, part) in [(titleRow, title as UIView), (dotsRow, dots)] {
            part.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(part)
            padded += [
                part.leadingAnchor.constraint(equalTo: row.leadingAnchor),
                part.trailingAnchor.constraint(equalTo: row.trailingAnchor)
            ]
            NSLayoutConstraint.activate([
                part.topAnchor.constraint(equalTo: row.topAnchor),
                part.bottomAnchor.constraint(equalTo: row.bottomAnchor)
            ])
        }
        padded += [stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor)]
        NSLayoutConstraint.activate(padded + [
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        stack.addArrangedSubview(titleRow)
        stack.addArrangedSubview(list)
        stack.addArrangedSubview(dotsRow)

        showAllButton.iconEnd = PersonalizationIcons.angleLargeRight
        showAllButton.addTarget(self, action: #selector(showAllTapped), for: .touchUpInside)
        list.onFirstVisibleChanged = { [weak self] index in self?.dots.selectedIndex = index }

        applyLayout()
    }

    /// Высота блока при ширине `width` — без раскладки, по видимым рядам стека;
    /// товары считает `PersonalizationProductsList.contentHeight(forWidth:)`.
    func fittingHeight(forWidth width: CGFloat) -> CGFloat {
        let rows = stack.arrangedSubviews.filter { !$0.isHidden }
        let heights = rows.map { row -> CGFloat in
            if row === list { return list.contentHeight(forWidth: width) }
            return row.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height
        }
        return ceil(heights.reduce(0, +) + CGFloat(max(0, rows.count - 1)) * stack.spacing + 2 * padding)
    }

    /// Поля блока: у карусели 16, у плитки и списка их даёт хост.
    private var padding: CGFloat {
        layout == .carousel ? PersonalizationSpacing.xl : 0  // 16
    }

    @objc private func showAllTapped() {
        onShowAll?()
    }

    private func applyLayout() {
        let carousel = layout == .carousel
        stack.spacing = carousel ? PersonalizationSpacing.xl : PersonalizationSpacing.lg  // 16 / 12
        // Поля: верх и низ, бока заголовка и точек; лента — во всю ширину с полями внутри.
        let padding = self.padding
        for (index, constraint) in padded.enumerated() {
            constraint.constant = index % 2 == 0 ? padding : -padding
        }
        list.carouselInset = padding
        list.layout = layout
        title.trailing = carousel && !(showAllText ?? "").isEmpty ? showAllButton : nil
        // Пустой ряд заголовка всё равно занял бы шаг стека над товарами.
        titleRow.isHidden = (text ?? "").isEmpty && title.trailing == nil
        dotsRow.isHidden = !(carousel && showDots)
    }
}
