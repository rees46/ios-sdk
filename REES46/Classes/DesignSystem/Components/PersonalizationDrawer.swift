import UIKit

/// Меню категорий во весь экран.
///
/// Источник: Figma Mobile SDK UI Kit, компоненты Drawer/Catalog (815:14081), Drawer/Title
/// (746:21554), Drawer/Menuitem (735:21277) и Scrollbar (746:21622). Фон Background/Generic,
/// поля 16. Заголовок 20/24 полужирный Text/Primary, со второго уровня — «назад»
/// `angle-large-left` Text/Secondary, справа крестик `cross-large` Text/Hint.
///
/// Первый уровень — строки 40, полужирные Text/Primary, со стрелкой `angle-right`, если внутри
/// что-то есть. Дальше экран уровня показывает его строки и сразу под каждой — вложенные: строки 32,
/// отступ 32, 40 и 48 (уровни 2–4). Строка с вложенными — полужирная Text/Primary, без них — обычная
/// Text/Secondary. Активная — Text/Brand со стрелкой перед текстом. Если список длиннее экрана,
/// справа видна полоса прокрутки.
///
/// Уровни открывает и закрывает сам компонент; хост получает `onSelect` для строки без вложенных,
/// `onBack` и `onClose`.
public final class PersonalizationDrawer: UIView {

    public struct Item {
        public let id: String
        public let title: String
        public let children: [Item]

        public init(id: String, title: String, children: [Item] = []) {
            self.id = id
            self.title = title
            self.children = children
        }
    }

    /// Заголовок первого уровня; дальше заголовок — название открытой строки.
    public var title: String? {
        didSet { applyTitle() }
    }

    /// Дерево категорий. Новое дерево оставляет открытыми те уровни, что в нём ещё есть.
    public var items: [Item] {
        didSet { reopen(opened.map(\.item.id)) }
    }

    /// Активная строка: открытая сейчас категория.
    public var activeId: String? {
        didSet { reload() }
    }

    /// Выбрана строка без вложенных.
    public var onSelect: ((Item) -> Void)?

    /// Нажато «назад»; уровень к этому моменту уже закрыт.
    public var onBack: (() -> Void)?

    public var onClose: (() -> Void)?

    /// Подписи кнопок для VoiceOver.
    public var backLabel: String? = "Back" {
        didSet { backButton.accessibilityLabel = backLabel }
    }

    public var closeLabel: String? = "Close" {
        didSet { closeButton.accessibilityLabel = closeLabel }
    }

    /// Открытые строки, от первого уровня к текущему. Пусто — открыт первый.
    public var path: [Item] { opened.map(\.item) }

    /// Номер открытого уровня, с единицы.
    public var level: Int { opened.last?.level ?? 1 }

    private static let iconSide: CGFloat = 24
    private static let titleStyle = PersonalizationTextStyle(size: 20, lineHeight: 24, tracking: 0, weight: .semibold)

    private let titleLabel = UILabel()
    private let backButton = PersonalizationIconControl(icon: PersonalizationIcons.angleLargeLeft, side: iconSide)
    private let closeButton = PersonalizationIconControl(icon: PersonalizationIcons.crossLarge, side: iconSide)
    private let table = UITableView(frame: .zero, style: .plain)
    private let scrollbar = Scrollbar()
    private var rows: [Row] = []
    private var opened: [Opened] = []

    /// Открытая строка и уровень её вложенных. `offset` — прокрутка экрана, с которого её открыли:
    /// «назад» возвращает на то же место.
    private struct Opened {
        let item: Item
        let level: Int
        var offset: CGPoint = .zero
    }

    public init(title: String? = nil, items: [Item] = [], activeId: String? = nil) {
        self.title = title
        self.items = items
        self.activeId = activeId
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.items = []
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric

        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        titleLabel.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        backButton.tintColor = PersonalizationColor.textSecondary
        closeButton.tintColor = PersonalizationColor.textHint
        backButton.accessibilityLabel = backLabel
        closeButton.accessibilityLabel = closeLabel
        backButton.onTap = { [weak self] in
            self?.back()
            self?.onBack?()
        }
        closeButton.onTap = { [weak self] in self?.onClose?() }

        let heading = UIStackView(arrangedSubviews: [backButton, titleLabel, closeButton])
        heading.axis = .horizontal
        heading.alignment = .top
        heading.spacing = PersonalizationSpacing.md  // 8
        heading.setContentHuggingPriority(.required, for: .vertical)

        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.showsVerticalScrollIndicator = false
        table.contentInsetAdjustmentBehavior = .never
        table.estimatedRowHeight = 0
        table.estimatedSectionHeaderHeight = 0
        table.estimatedSectionFooterHeight = 0
        table.sectionHeaderTopPadding = 0
        table.register(Cell.self, forCellReuseIdentifier: Cell.id)
        table.dataSource = self
        table.delegate = self

        for view in [heading, table, scrollbar] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let padding = PersonalizationSpacing.paddingX  // 16
        let guide = safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            heading.topAnchor.constraint(equalTo: guide.topAnchor, constant: padding),
            heading.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: padding),
            heading.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -padding),
            heading.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.iconSide),
            table.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: PersonalizationSpacing.md),  // 8
            table.leadingAnchor.constraint(equalTo: heading.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: heading.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -padding),
            // Полоса стоит в поле справа, вплотную к строкам.
            scrollbar.topAnchor.constraint(equalTo: table.topAnchor),
            scrollbar.bottomAnchor.constraint(equalTo: table.bottomAnchor),
            scrollbar.leadingAnchor.constraint(equalTo: table.trailingAnchor),
            scrollbar.widthAnchor.constraint(equalToConstant: Scrollbar.width)
        ])
        reload()
    }

    // MARK: - Уровни

    /// Открывает уровень, на котором лежит строка `id`: её вложенные или, если их нет, соседей.
    public func open(id: String) {
        guard var found = Self.path(to: id, in: items), let item = found.last else { return }
        if item.children.isEmpty { found.removeLast() }
        reopen(found.map(\.id))
    }

    /// Закрывает уровень. На первом ничего не делает.
    public func back() {
        guard let closed = opened.popLast() else { return }
        reload(levelChanged: true)
        table.layoutIfNeeded()
        table.contentOffset = closed.offset
    }

    private func push(_ row: Row) {
        opened.append(Opened(item: row.item, level: row.level + 1, offset: table.contentOffset))
        reload(levelChanged: true)
    }

    /// Открывает строки по очереди. На экране уровня видны и вложенные строки, поэтому следующая
    /// открытая лежит либо среди строк уровня, либо на один глубже.
    private func reopen(_ ids: [String]) {
        var opened: [Opened] = []
        for id in ids {
            let level = opened.last?.level ?? 1
            let siblings = opened.last?.item.children ?? items
            guard let found = Self.path(to: id, in: siblings), let item = found.last,
                  found.count <= (opened.isEmpty ? 1 : 2), !item.children.isEmpty else { break }
            opened.append(Opened(item: item, level: level + found.count))
        }
        self.opened = opened
        reload(levelChanged: true)
    }

    private static func path(to id: String, in items: [Item]) -> [Item]? {
        for item in items {
            if item.id == id { return [item] }
            if let rest = path(to: id, in: item.children) { return [item] + rest }
        }
        return nil
    }

    private func reload(levelChanged: Bool = false) {
        rows = opened.last.map { opened in
            opened.item.children.flatMap { item in
                [Row(item: item, level: opened.level)] + item.children.map { Row(item: $0, level: opened.level + 1) }
            }
        } ?? items.map { Row(item: $0, level: 1) }
        applyTitle()
        table.reloadData()
        if levelChanged {
            table.contentOffset = .zero
            UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
        }
        setNeedsLayout()
    }

    private func applyTitle() {
        backButton.isHidden = opened.isEmpty
        titleLabel.attributedText = (opened.last?.item.title ?? title).map {
            Self.titleStyle.attributed($0, color: PersonalizationColor.textPrimary)
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        table.layoutIfNeeded()
        updateScrollbar()
    }

    private func updateScrollbar() {
        scrollbar.show(content: table.contentSize.height, visible: table.bounds.height, offset: table.contentOffset.y)
    }

    public override func accessibilityPerformEscape() -> Bool {
        guard !opened.isEmpty else {
            onClose?()
            return onClose != nil
        }
        back()
        onBack?()
        return true
    }

    // MARK: - Строка

    struct Row {
        let item: Item
        let level: Int

        var hasChildren: Bool { !item.children.isEmpty }
        var height: CGFloat { level == 1 ? 40 : 32 }

        /// Отступ текста; глубже четвёртого уровня в макете ничего нет.
        var indent: CGFloat { level == 1 ? 0 : 32 + CGFloat(min(level, 4) - 2) * 8 }

        func style(active: Bool) -> (text: PersonalizationTextStyle, color: UIColor) {
            let emphasized = level == 1 || hasChildren
            let text = emphasized ? PersonalizationTypography.baseEmphasized : PersonalizationTypography.baseDefault
            if active { return (text, PersonalizationColor.textBrand) }
            return (text, emphasized ? PersonalizationColor.textPrimary : PersonalizationColor.textSecondary)
        }
    }

    final class Cell: UITableViewCell {

        static let id = "PersonalizationDrawerCell"

        private static let gap = PersonalizationSpacing.md  // 8

        let titleLabel = UILabel()
        let activeIcon = UIImageView(image: PersonalizationIcons.angleRight)
        let arrow = UIImageView(image: PersonalizationIcons.angleRight)
        private lazy var indent = titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor)
        private lazy var end = titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)

        override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
            super.init(style: style, reuseIdentifier: reuseIdentifier)
            backgroundColor = .clear
            selectionStyle = .none
            activeIcon.tintColor = PersonalizationColor.textBrand
            arrow.tintColor = PersonalizationColor.textHint
            for icon in [activeIcon, arrow] {
                icon.contentMode = .scaleAspectFit
                NSLayoutConstraint.activate([
                    icon.widthAnchor.constraint(equalToConstant: iconSide),
                    icon.heightAnchor.constraint(equalToConstant: iconSide)
                ])
            }
            for view in [activeIcon, titleLabel, arrow] {
                view.translatesAutoresizingMaskIntoConstraints = false
                contentView.addSubview(view)
                view.centerYAnchor.constraint(equalTo: contentView.centerYAnchor).isActive = true
            }
            NSLayoutConstraint.activate([
                activeIcon.trailingAnchor.constraint(equalTo: titleLabel.leadingAnchor, constant: -Self.gap),
                arrow.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                indent,
                end
            ])
            isAccessibilityElement = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func show(_ row: Row, active: Bool) {
            // У первого уровня в макете нет ни отступа, ни активной строки.
            let active = active && row.level > 1
            let style = row.style(active: active)
            titleLabel.attributedText = style.text.attributed(row.item.title, color: style.color, lineBreak: .byTruncatingTail)
            indent.constant = row.indent
            activeIcon.isHidden = !active
            arrow.isHidden = !(row.level == 1 && row.hasChildren)
            end.constant = arrow.isHidden ? 0 : -(iconSide + Self.gap)
            accessibilityLabel = row.item.title
            accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: active)
        }

        override func setHighlighted(_ highlighted: Bool, animated: Bool) {
            super.setHighlighted(highlighted, animated: animated)
            contentView.alpha = highlighted ? PersonalizationOpacity.disabled : 1
        }
    }

    // MARK: - Полоса прокрутки

    /// Дорожка 10 с ползунком 6. Не перетаскивается: только показывает, где список.
    final class Scrollbar: UIView {

        static let width: CGFloat = 10

        private static let padding = PersonalizationSpacing.xs  // 2
        private static let minimumThumb: CGFloat = 24

        let thumb = UIView()

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            backgroundColor = PersonalizationColor.lineGenericSubtle
            thumb.backgroundColor = PersonalizationColor.lineGeneric
            layer.cornerRadius = Self.width / 2
            thumb.layer.cornerRadius = Self.width / 2 - Self.padding
            addSubview(thumb)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        /// Полоса видна, только когда список длиннее видимого.
        func show(content: CGFloat, visible: CGFloat, offset: CGFloat) {
            isHidden = visible <= 0 || content <= visible + 0.5
            guard !isHidden else { return }
            let track = bounds.height - 2 * Self.padding
            let height = min(track, max(Self.minimumThumb, track * visible / content))
            // Оттянутый за край список ползунок за дорожку не уводит.
            let progress = min(max(offset / (content - visible), 0), 1)
            thumb.frame = CGRect(
                x: Self.padding,
                y: Self.padding + (track - height) * progress,
                width: Self.width - 2 * Self.padding,
                height: height
            )
        }
    }
}

extension PersonalizationDrawer: UITableViewDataSource, UITableViewDelegate {

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    public func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        rows.indices.contains(indexPath.row) ? rows[indexPath.row].height : 0
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: Cell.id, for: indexPath)
        if let cell = cell as? Cell, rows.indices.contains(indexPath.row) {
            let row = rows[indexPath.row]
            cell.show(row, active: row.item.id == activeId)
        }
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard rows.indices.contains(indexPath.row) else { return }
        let row = rows[indexPath.row]
        if row.hasChildren {
            push(row)
        } else {
            onSelect?(row.item)
        }
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateScrollbar()
    }
}
