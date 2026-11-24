import UIKit

/// Выпадающее меню: список с одним выбранным пунктом.
///
/// Источник: Figma Mobile SDK UI Kit, компоненты Dropdown (733:18862) и Dropdown/Menuitem
/// (733:18837). Фон Background/Modal, радиус Button MD, поле 4, шаг 2, тень Elevation 2. Пункт —
/// высота 32, поля 4 и 12, радиус 6, текст 16/24 Text/Secondary; выбранный — фон Text/Brand,
/// светлый текст и галка `check-large`, недоступный — Text/Hint.
///
/// Обычно меню показывает `show(under:in:)`: поверх экрана под своим якорем. Закрывают его выбор
/// пункта, нажатие мимо или `dismiss()`. Список длиннее места под якорем прокручивается; если
/// под якорем он не помещается, а над ним места больше, меню открывается вверх.
/// То же меню можно положить и обычной вью.
public final class PersonalizationDropdown: UIView {

    public struct Item {
        public let id: String
        public let text: String
        public let isEnabled: Bool

        public init(id: String, text: String, isEnabled: Bool = true) {
            self.id = id
            self.text = text
            self.isEnabled = isEnabled
        }
    }

    public var items: [Item] {
        didSet { rebuild() }
    }

    /// Выбранный пункт; `nil` — не выбран ни один.
    public var selectedId: String? {
        didSet { applySelection() }
    }

    /// Пункт выбрал пользователь.
    public var onSelected: ((String) -> Void)?

    /// Показанное меню закрылось: выбором, нажатием мимо или `dismiss()`.
    public var onDismiss: (() -> Void)?

    /// Меню показано поверх экрана.
    public var isShown: Bool { overlay != nil }

    private static let padding = PersonalizationSpacing.sm  // 4
    private static let gap = PersonalizationSpacing.xs      // 2
    private static let fadeDuration: TimeInterval = 0.15

    private let surface = UIView()
    /// Второй слой тени Elevation 2: `CALayer` рисует одну тень, первую несёт слой меню.
    private let secondShadow = CALayer()
    private let scroll = UIScrollView()
    private let column = UIStackView()
    private var rows: [Row] = []
    private weak var overlay: Overlay?

    public init(items: [Item] = [], selectedId: String? = nil) {
        self.items = items
        self.selectedId = selectedId
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.items = []
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        surface.clipsToBounds = true
        surface.backgroundColor = PersonalizationColor.backgroundModal
        surface.layer.cornerRadius = PersonalizationRadius.buttonMd  // 10
        surface.translatesAutoresizingMaskIntoConstraints = false
        addSubview(surface)
        layer.insertSublayer(secondShadow, below: surface.layer)

        scroll.contentInsetAdjustmentBehavior = .never
        scroll.alwaysBounceVertical = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(scroll)

        column.axis = .vertical
        column.alignment = .fill
        column.spacing = Self.gap
        column.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(column)

        let fitsContent = scroll.frameLayoutGuide.heightAnchor.constraint(equalTo: scroll.contentLayoutGuide.heightAnchor)
        // Слабее места на экране: длинный список прокручивается.
        fitsContent.priority = .defaultLow
        NSLayoutConstraint.activate([
            surface.topAnchor.constraint(equalTo: topAnchor),
            surface.bottomAnchor.constraint(equalTo: bottomAnchor),
            surface.leadingAnchor.constraint(equalTo: leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: surface.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            column.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: Self.padding),
            column.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -Self.padding),
            column.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: Self.padding),
            column.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -Self.padding),
            column.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -2 * Self.padding),
            fitsContent
        ])
        applyShadow()
        rebuild()
    }

    private func rebuild() {
        rows.forEach { $0.removeFromSuperview() }
        rows = items.map { item in
            let row = Row(item: item)
            row.onTap = { [weak self] in self?.choose(item.id) }
            column.addArrangedSubview(row)
            return row
        }
        applySelection()
    }

    private func applySelection() {
        for (item, row) in zip(items, rows) { row.show(selected: item.id == selectedId) }
        overlay?.setNeedsLayout()
    }

    private func choose(_ id: String) {
        selectedId = id
        onSelected?(id)
        dismiss()
    }

    /// Размер меню без прокрутки.
    var contentSize: CGSize {
        let height = CGFloat(rows.count) * Row.height + CGFloat(max(0, rows.count - 1)) * Self.gap
        let width = rows.map(\.fittingWidth).max() ?? 0
        return CGSize(width: ceil(width) + 2 * Self.padding, height: height + 2 * Self.padding)
    }

    // MARK: - Показ

    /// Показывает меню под `anchor` поверх экрана: не у́же якоря, в 4 под ним, начала совпадают,
    /// до краёв контейнера не меньше 16. Контейнер по умолчанию — окно якоря.
    ///
    /// Вызывать с главного потока. Если якорь не на экране и контейнер не передан, показать
    /// некуда — вызов ничего не делает.
    public func show(under anchor: UIView, in container: UIView? = nil) {
        guard let host = container ?? anchor.window else { return }
        dismiss(animated: false)
        removeFromSuperview()

        let overlay = Overlay(menu: self, anchor: anchor)
        overlay.frame = host.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.onTapOutside = { [weak self] in self?.dismiss() }
        host.addSubview(overlay)
        self.overlay = overlay
        overlay.layoutIfNeeded()
        scrollToSelected()

        overlay.alpha = 0
        UIView.animate(withDuration: Self.fadeDuration) { overlay.alpha = 1 }
        UIAccessibility.post(notification: .screenChanged, argument: rows.first { $0.isChosen } ?? rows.first)
    }

    /// Закрывает показанное меню.
    public func dismiss() {
        dismiss(animated: true)
    }

    private func dismiss(animated: Bool) {
        guard let overlay else { return }
        self.overlay = nil
        overlay.isUserInteractionEnabled = false
        guard animated, overlay.window != nil else {
            overlay.removeFromSuperview()
            onDismiss?()
            return
        }
        UIView.animate(withDuration: Self.fadeDuration, animations: { overlay.alpha = 0 }, completion: { _ in
            overlay.removeFromSuperview()
        })
        onDismiss?()
    }

    private func scrollToSelected() {
        guard let row = rows.first(where: \.isChosen) else { return }
        layoutIfNeeded()
        scroll.scrollRectToVisible(row.convert(row.bounds, to: scroll), animated: false)
    }

    // MARK: - Тень

    public override func layoutSubviews() {
        super.layoutSubviews()
        // Форма тени задана явно, иначе слой вычислял бы её по альфе содержимого каждый кадр.
        let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: bounds.size), cornerRadius: PersonalizationRadius.buttonMd).cgPath
        layer.shadowPath = path
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        secondShadow.frame = bounds
        secondShadow.shadowPath = path
        CATransaction.commit()
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // cgColor тени не переключается на смену темы сам.
        applyShadow()
    }

    /// Elevation 2 двумя слоями: первый на слое меню, второй на подслое под подложкой.
    private func applyShadow() {
        for (shadow, target) in zip(PersonalizationElevation.e2, [layer, secondShadow]) { shadow.apply(to: target) }
    }

    // MARK: - Пункт

    final class Row: UIControl {

        static let height: CGFloat = 32

        private static let checkSide: CGFloat = 20
        private static let padding = PersonalizationSpacing.lg  // 12
        private static let gap = PersonalizationSpacing.md      // 8

        let item: Item
        var onTap: (() -> Void)?
        private(set) var isChosen = false

        private let label = UILabel()
        private let check = UIImageView(image: PersonalizationIcons.checkLarge)

        init(item: Item) {
            self.item = item
            super.init(frame: .zero)
            isEnabled = item.isEnabled
            layer.cornerRadius = PersonalizationRadius.md  // 6
            check.contentMode = .scaleAspectFit
            check.tintColor = PersonalizationColor.textLightPrimary
            label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)

            let stack = UIStackView(arrangedSubviews: [label, check])
            stack.axis = .horizontal
            stack.alignment = .center
            stack.spacing = Self.gap
            stack.isUserInteractionEnabled = false
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: Self.height),
                stack.centerYAnchor.constraint(equalTo: centerYAnchor),
                stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
                stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
                check.widthAnchor.constraint(equalToConstant: Self.checkSide),
                check.heightAnchor.constraint(equalToConstant: Self.checkSide)
            ])
            addTarget(self, action: #selector(tapped), for: .touchUpInside)
            isAccessibilityElement = true
            accessibilityLabel = item.text
            show(selected: false)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        @objc private func tapped() {
            onTap?()
        }

        var fittingWidth: CGFloat {
            label.intrinsicContentSize.width + 2 * Self.padding + (isChosen ? Self.gap + Self.checkSide : 0)
        }

        func show(selected: Bool) {
            isChosen = selected
            backgroundColor = selected ? PersonalizationColor.textBrand : PersonalizationColor.backgroundTransparent
            check.isHidden = !selected
            let color: UIColor
            if selected {
                color = PersonalizationColor.textLightPrimary
            } else {
                color = item.isEnabled ? PersonalizationColor.textSecondary : PersonalizationColor.textHint
            }
            label.attributedText = PersonalizationTypography.baseDefault.attributed(item.text, color: color, lineBreak: .byTruncatingTail)
            accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: selected, enabled: item.isEnabled)
        }
    }

    // MARK: - Слой поверх экрана

    /// Занимает весь контейнер: держит меню под якорем и ловит нажатия мимо него.
    private final class Overlay: UIView {

        private static let margin = PersonalizationSpacing.xl  // 16
        private static let gap = PersonalizationSpacing.sm     // 4

        var onTapOutside: (() -> Void)?

        private let menu: PersonalizationDropdown
        private let backdrop = UIControl()
        private weak var anchor: UIView?

        init(menu: PersonalizationDropdown, anchor: UIView) {
            self.menu = menu
            self.anchor = anchor
            super.init(frame: .zero)
            accessibilityViewIsModal = true
            menu.translatesAutoresizingMaskIntoConstraints = true
            backdrop.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            backdrop.addTarget(self, action: #selector(tappedOutside), for: .touchUpInside)
            addSubview(backdrop)
            addSubview(menu)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        @objc private func tappedOutside() {
            onTapOutside?()
        }

        override func accessibilityPerformEscape() -> Bool {
            onTapOutside?()
            return true
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let anchor else { return }
            let area = bounds.inset(by: safeAreaInsets).insetBy(dx: Self.margin, dy: 0)
            let start = anchor.convert(anchor.bounds, to: self)
            let size = menu.contentSize
            let width = min(max(size.width, start.width), area.width)
            let below = area.maxY - Self.margin - start.maxY - Self.gap
            let above = start.minY - Self.gap - area.minY - Self.margin
            let upwards = size.height > below && above > below
            let height = max(0, min(size.height, upwards ? above : below))
            let leading = effectiveUserInterfaceLayoutDirection == .rightToLeft ? start.maxX - width : start.minX
            menu.frame = CGRect(
                x: min(max(leading, area.minX), area.maxX - width),
                y: upwards ? start.minY - Self.gap - height : start.maxY + Self.gap,
                width: width,
                height: height
            )
        }
    }
}
