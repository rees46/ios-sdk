import UIKit

/// Заголовок выдачи поиска и категории.
///
/// Источник: Figma Mobile SDK UI Kit, секция Title (167:3802), символ Search results (167:3807)
/// и Title/Page/Category (733:20353). Поля 16 слева и справа и 8 снизу (у категории снизу
/// поля нет), ряды через 4: заголовок 20/32
/// с кнопкой «назад» `angle-large-left`; ряд выдачи 40 с шагом 12 — фильтр и сортировка,
/// число найденного и переключатель вида в конце; ряд применённых фильтров-тегов.
/// У категории с подкатегориями справа от заголовка ещё стрелка `angle-large-down` — она есть,
/// только если задан `onSubcategories`.
/// Два нижних ряда в макете скрываемые (showResults, showFilters) — здесь они прячутся сами,
/// когда данных нет. Ряд выдачи виден, когда задано число найденного или хост ждёт смены вида
/// (`onViewChanged`): переключатель живёт в нём.
///
/// Собран из готовых компонентов: `PersonalizationTitle`, `PersonalizationButton`,
/// `PersonalizationButtonGroup`, `PersonalizationTag`.
public final class PersonalizationSearchResultsTitle: UIView {

    /// Тег применённого фильтра: подпись и снятие по крестику.
    public struct Filter {
        public let label: String
        public let onRemove: () -> Void

        public init(label: String, onRemove: @escaping () -> Void) {
            self.label = label
            self.onRemove = onRemove
        }
    }

    public var text: String? {
        get { titleRow.text }
        set { titleRow.text = newValue }
    }

    /// Индекс выбранного вида выдачи: 0 — плитка, 1 — список.
    public var selectedViewIndex: Int {
        get { viewSwitch.selectedIndex }
        set { viewSwitch.selectedIndex = newValue }
    }

    public var onBack: (() -> Void)?
    public var onViewChanged: ((Int) -> Void)? {
        didSet { applyResultsRow() }
    }
    public var onFilters: (() -> Void)?
    public var onSort: (() -> Void)?

    /// Нажатие на стрелку подкатегорий. `nil` — без стрелки.
    public var onSubcategories: (() -> Void)? {
        didSet { subcategoriesButton.isHidden = onSubcategories == nil }
    }

    /// Подпись кнопки «назад» для VoiceOver.
    public var backLabel: String? = "Back" {
        didSet { backButton.accessibilityLabel = backLabel }
    }

    /// Подпись стрелки подкатегорий для VoiceOver.
    public var subcategoriesLabel: String? = "Subcategories" {
        didSet { subcategoriesButton.accessibilityLabel = subcategoriesLabel }
    }

    /// Кнопки фильтров и сортировки; в макете они есть всегда, но виджет может их убрать.
    public var showFiltersButton: Bool = true {
        didSet { filtersButton.isHidden = !showFiltersButton }
    }

    public var showSortButton: Bool = true {
        didSet { sortButton.isHidden = !showSortButton }
    }

    private let column = UIStackView()
    private let titleRow = PersonalizationTitle()
    private let backButton = PersonalizationButton(size: .md, view: .ghost)
    private let subcategoriesButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.angleLargeDown)
    private let viewSwitch = PersonalizationButtonGroup(size: .md)

    private let resultsRow = UIStackView()
    private let filtersButton = PersonalizationButton(size: .md, view: .ghost)
    private let sortButton = PersonalizationButton(size: .md, view: .ghost)
    private let foundPrefix = UILabel()
    private let foundCount = UILabel()
    private let foundGroup = UIStackView()
    private let foundSuffix = UILabel()

    private let filtersRow = UIStackView()
    /// Задано ли число найденного: без него ряд выдачи держит только переключатель.
    private var hasResults = false
    private var columnInsets: [NSLayoutConstraint] = []

    /// Поле под рядами: у выдачи поиска 8, у категории его нет.
    var bottomInset: CGFloat = PersonalizationSpacing.md {
        didSet { columnInsets.last?.constant = -bottomInset }
    }

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.sm  // 4
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        let side = PersonalizationSpacing.paddingX  // 16
        columnInsets = [
            column.topAnchor.constraint(equalTo: topAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: side),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -side),
            column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -bottomInset)
        ]
        NSLayoutConstraint.activate(columnInsets)

        backButton.iconStart = PersonalizationIcons.angleLargeLeft
        backButton.accessibilityLabel = backLabel
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)

        // Button group/Template/List type: простые `grid-2x2` и `list` в обоих состояниях.
        viewSwitch.items = [
            .init(icon: PersonalizationIcons.grid2x2),
            .init(icon: PersonalizationIcons.list)
        ]
        viewSwitch.onSelected = { [weak self] index in self?.onViewChanged?(index) }

        subcategoriesButton.iconColor = PersonalizationColor.textHint
        subcategoriesButton.accessibilityLabel = subcategoriesLabel
        subcategoriesButton.isHidden = true
        subcategoriesButton.addTarget(self, action: #selector(subcategoriesTapped), for: .touchUpInside)
        titleRow.leading = backButton
        titleRow.trailing = subcategoriesButton
        column.addArrangedSubview(titleRow)

        buildResultsRow()
        buildFiltersRow()
    }

    private func buildResultsRow() {
        filtersButton.iconStart = PersonalizationIcons.equalizerHorizontal
        filtersButton.addTarget(self, action: #selector(filtersTapped), for: .touchUpInside)
        sortButton.iconStart = PersonalizationIcons.arrowsUpDown
        sortButton.addTarget(self, action: #selector(sortTapped), for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [filtersButton, sortButton])
        controls.axis = .horizontal
        controls.alignment = .center
        controls.spacing = PersonalizationSpacing.sm  // 4

        let found = foundGroup
        [foundPrefix, foundCount, foundSuffix].forEach(found.addArrangedSubview)
        found.axis = .horizontal
        found.alignment = .center
        found.spacing = PersonalizationSpacing.sm  // 4

        resultsRow.axis = .horizontal
        resultsRow.alignment = .center
        resultsRow.spacing = PersonalizationSpacing.lg  // 12
        resultsRow.addArrangedSubview(controls)
        resultsRow.addArrangedSubview(found)
        resultsRow.addArrangedSubview(PersonalizationFlexibleSpace())
        resultsRow.addArrangedSubview(viewSwitch)
        resultsRow.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.rowHeight).isActive = true
        resultsRow.isHidden = true
        column.addArrangedSubview(resultsRow)
    }

    private func buildFiltersRow() {
        filtersRow.axis = .horizontal
        filtersRow.alignment = .center
        filtersRow.spacing = PersonalizationSpacing.sm  // 4
        filtersRow.isHidden = true
        column.addArrangedSubview(filtersRow)
    }

    @objc private func backTapped() { onBack?() }
    @objc private func filtersTapped() { onFilters?() }
    @objc private func sortTapped() { onSort?() }
    @objc private func subcategoriesTapped() { onSubcategories?() }

    /// Строка «найдено N товаров». Слова — параметры, локализация за интегратором.
    /// Не задана — ряд скрыт. `count` = `nil` — число ещё неизвестно (выдача грузится):
    /// кнопки на месте, а «Найдено 0» не показывается.
    public func setResults(prefix: String?, count: Int?, suffix: String?) {
        hasResults = prefix != nil || suffix != nil
        foundGroup.isHidden = !hasResults || count == nil
        applyResultsRow()
        guard hasResults else { return }
        foundPrefix.attributedText = found(prefix ?? "", emphasized: false)
        // Без приставки («N products» у категории) пустая подпись не оставляет отступа перед числом.
        foundPrefix.isHidden = (prefix ?? "").isEmpty
        foundCount.attributedText = found(count.map { "\($0)" } ?? "", emphasized: true)
        foundSuffix.attributedText = found(suffix ?? "", emphasized: true)
    }

    private func applyResultsRow() {
        resultsRow.isHidden = !hasResults && onViewChanged == nil
    }

    /// Применённые фильтры. Пусто — ряд скрыт.
    public func setFilters(_ filters: [Filter]) {
        filtersRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        filtersRow.isHidden = filters.isEmpty
        for filter in filters {
            let tag = PersonalizationTag(
                text: filter.label,
                view: .secondary,
                onRemove: filter.onRemove
            )
            filtersRow.addArrangedSubview(tag)
        }
        filtersRow.addArrangedSubview(PersonalizationFlexibleSpace())
    }

    private static let rowHeight: CGFloat = 40

    private func found(_ string: String, emphasized: Bool) -> NSAttributedString {
        var attributes = emphasized
            ? PersonalizationTypography.smEmphasized.attributes
            : PersonalizationTypography.smDefault.attributes
        attributes[.foregroundColor] = PersonalizationColor.textSecondary
        return NSAttributedString(string: string, attributes: attributes)
    }
}
