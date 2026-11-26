import UIKit

/// Блок товаров: заголовок, товары, у карусели — точки. Товары даёт хост.
///
/// Источник: Figma Mobile SDK UI Kit, секция Card — Recommender/Carousel (90:655),
/// Recommender/Grid (126:1944), Recommender/List (126:2551).
/// Поля 16 со всех сторон, ряды через 16. У карусели заголовок с кнопкой «Show all», лента
/// и точки-полоски под ней; лента идёт от края до края блока, карточки начинаются в 16 от края.
/// У плитки и списка только заголовок и товары в полях блока.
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
    private let listRow = UIView()
    private let dotsRow = UIView()
    /// Бока заголовка и точек, верх и низ стека — всегда 16.
    private var padded: [NSLayoutConstraint] = []
    /// Бока товаров: у карусели лента во всю ширину, поля внутри неё.
    private var listSides: [NSLayoutConstraint] = []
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
        list.translatesAutoresizingMaskIntoConstraints = false
        listRow.addSubview(list)
        listSides = [
            list.leadingAnchor.constraint(equalTo: listRow.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: listRow.trailingAnchor)
        ]
        NSLayoutConstraint.activate(listSides + [
            list.topAnchor.constraint(equalTo: listRow.topAnchor),
            list.bottomAnchor.constraint(equalTo: listRow.bottomAnchor)
        ])
        NSLayoutConstraint.activate(padded + [
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        stack.addArrangedSubview(titleRow)
        stack.addArrangedSubview(listRow)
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
            if row === listRow { return list.contentHeight(forWidth: width - 2 * listSide) }
            return row.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height
        }
        return ceil(heights.reduce(0, +) + CGFloat(max(0, rows.count - 1)) * stack.spacing + 2 * padding)
    }

    /// Поля блока.
    private var padding: CGFloat { PersonalizationSpacing.xl }  // 16

    /// Бока товаров: лента карусели во всю ширину, плитка и список в полях блока.
    private var listSide: CGFloat { layout == .carousel ? 0 : padding }

    @objc private func showAllTapped() {
        onShowAll?()
    }

    private func applyLayout() {
        let carousel = layout == .carousel
        stack.spacing = PersonalizationSpacing.xl  // 16
        // Поля: верх и низ, бока заголовка и точек; лента карусели — во всю ширину с полями внутри.
        let padding = self.padding
        for (index, constraint) in padded.enumerated() {
            constraint.constant = index % 2 == 0 ? padding : -padding
        }
        listSides[0].constant = listSide
        listSides[1].constant = -listSide
        list.carouselInset = carousel ? padding : 0
        list.layout = layout
        title.trailing = carousel && !(showAllText ?? "").isEmpty ? showAllButton : nil
        // Пустой ряд заголовка всё равно занял бы шаг стека над товарами.
        titleRow.isHidden = (text ?? "").isEmpty && title.trailing == nil
        dotsRow.isHidden = !(carousel && showDots)
    }
}
