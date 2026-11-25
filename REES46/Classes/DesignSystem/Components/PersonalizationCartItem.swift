import UIKit

/// Товар в корзине.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Shopping cart (657:12418). Колонка с шагом 4:
/// сверху картинка 120x120 и справа через 12 цена 16/24 полужирная со старой ценой 14/20 Text/Hint
/// (не зачёркнутой) и название 14/20 до четырёх строк; снизу ряд 32 — сердце и корзина-удаление
/// (ghost SM), справа поле количества SM шириной 110 и кнопка secondary SM. В левом верхнем углу
/// картинки — чекбокс на плашке 24x24 Brand/Background.
///
/// Часть без своего колбэка не рисуется: нет чекбокса, сердца, удаления, кнопки. Поле количества
/// стоит всегда, без `onQuantityChange` оно выключено. Нажатие сразу меняет выбор, сердце и число,
/// заданное хостом главнее. На узком экране нижний ряд переносится на две строки.
/// Картинку хост грузит сам в `image.imageView`.
public final class PersonalizationCartItem: UIView {

    private static let imageSide: CGFloat = 120
    private static let quantityWidth: CGFloat = 110
    private static let bottomHeight: CGFloat = 32
    private static let nameLines = 4

    /// Изображение: хост грузит картинку в `image.imageView`.
    public let image = PersonalizationProductImage()

    public var price: String? {
        didSet { applyTexts() }
    }

    /// Старая цена, не зачёркнутая. `nil` — не показывать.
    public var oldPrice: String? {
        didSet { applyTexts() }
    }

    public var name: String? {
        didSet { applyTexts() }
    }

    /// Отмечен ли товар.
    public var selected = false {
        didSet { plate.checked = selected }
    }

    public var isFavorite = false {
        didSet { applyFavorite() }
    }

    public var quantity = 1 {
        didSet { showQuantity() }
    }

    public var minQuantity = 1 {
        didSet { applyQuantity() }
    }

    /// `nil` — без верхней границы.
    public var maxQuantity: Int? {
        didSet { applyQuantity() }
    }

    public var quantityEnabled = true {
        didSet { applyQuantity() }
    }

    /// Подпись кнопки. `nil` или пустая — без кнопки.
    public var actionText: String? {
        didSet { applyParts() }
    }

    /// Отметил или снял пользователь. `nil` — без чекбокса.
    public var onSelectedChange: ((Bool) -> Void)? {
        didSet { applyParts() }
    }

    /// Нажатие на сердце: новое значение. `nil` — без сердца.
    public var onFavoriteChange: ((Bool) -> Void)? {
        didSet { applyParts() }
    }

    /// Нажатие на удаление. `nil` — без него.
    public var onRemove: (() -> Void)? {
        didSet { applyParts() }
    }

    /// Новое число — кнопками или вводом, всегда в границах. `nil` — поле выключено.
    public var onQuantityChange: ((Int) -> Void)? {
        didSet { applyQuantity() }
    }

    /// Нажатие на кнопку. `nil` — без кнопки.
    public var onAction: (() -> Void)? {
        didSet { applyParts() }
    }

    /// Нажатие на картинку или название — открыть товар.
    public var onTap: (() -> Void)? {
        didSet { applyTap() }
    }

    /// Подписи для VoiceOver.
    public var selectLabel: String? = "Select" { didSet { applyLabels() } }
    public var favoriteLabel: String? = "Favorite" { didSet { applyLabels() } }
    public var removeLabel: String? = "Remove" { didSet { applyLabels() } }
    public var quantityLabel: String? = "Quantity" { didSet { applyLabels() } }
    public var decreaseLabel: String? = "Decrease" { didSet { applyLabels() } }
    public var increaseLabel: String? = "Increase" { didSet { applyLabels() } }

    private let imageContainer = UIView()
    private let plate = CheckPlate()
    private let priceLabel = UILabel()
    private let oldPriceLabel = UILabel()
    private lazy var priceRow = PersonalizationPairRow(
        priceLabel, oldPriceLabel, gap: PersonalizationSpacing.sm, lineGap: 0, alignment: .firstBaseline
    )
    private let nameLabel = UILabel()
    private let heartButton = PersonalizationButton(size: .sm, view: .ghost, iconStart: PersonalizationIcons.heart)
    private let removeButton = PersonalizationButton(size: .sm, view: .ghost, iconStart: PersonalizationIcons.trashCanAlt)
    private let field = PersonalizationInputField(size: .sm, type: .number)
    private let actionButton = PersonalizationButton(size: .sm, view: .secondary)
    private let tools = UIStackView()
    private let purchase = UIStackView()
    private lazy var bottomRow = PersonalizationPairRow(
        tools, purchase, gap: PersonalizationSpacing.lg, lineGap: PersonalizationSpacing.sm,
        placement: .spaceBetween, wrappedToEnd: true
    )

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        image.layer.cornerRadius = PersonalizationRadius.buttonSm  // 8
        image.translatesAutoresizingMaskIntoConstraints = false
        imageContainer.addSubview(image)
        plate.translatesAutoresizingMaskIntoConstraints = false
        plate.onTap = { [weak self] in self?.selectTapped() }
        imageContainer.addSubview(plate)

        nameLabel.numberOfLines = Self.nameLines
        oldPriceLabel.numberOfLines = 1
        // Название занимает остаток высоты картинки и стоит у её верха.
        let texts = UIStackView(arrangedSubviews: [priceRow, nameLabel, PersonalizationFlexibleSpace(axis: .vertical)])
        texts.axis = .vertical
        texts.alignment = .fill
        texts.spacing = PersonalizationSpacing.sm  // 4
        texts.setCustomSpacing(0, after: nameLabel)

        let top = UIStackView(arrangedSubviews: [imageContainer, texts])
        top.axis = .horizontal
        top.alignment = .top
        top.spacing = PersonalizationSpacing.lg  // 12

        heartButton.addTarget(self, action: #selector(favoriteTapped), for: .touchUpInside)
        removeButton.iconColor = PersonalizationColor.textSecondary
        removeButton.addTarget(self, action: #selector(removeTapped), for: .touchUpInside)
        tools.axis = .horizontal
        tools.spacing = PersonalizationSpacing.md  // 8
        tools.addArrangedSubview(heartButton)
        tools.addArrangedSubview(removeButton)

        field.onNumberChange = { [weak self] number in self?.numberChanged(number) }
        field.textField.addTarget(self, action: #selector(editingEnded), for: .editingDidEnd)
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        purchase.axis = .horizontal
        purchase.alignment = .center
        purchase.spacing = PersonalizationSpacing.xl  // 16
        purchase.addArrangedSubview(field)
        purchase.addArrangedSubview(actionButton)

        let column = UIStackView(arrangedSubviews: [top, bottomRow])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.sm  // 4
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)

        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageContainer.widthAnchor.constraint(equalToConstant: Self.imageSide),
            imageContainer.heightAnchor.constraint(equalToConstant: Self.imageSide),
            image.topAnchor.constraint(equalTo: imageContainer.topAnchor),
            image.leadingAnchor.constraint(equalTo: imageContainer.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: imageContainer.trailingAnchor),
            plate.topAnchor.constraint(equalTo: imageContainer.topAnchor),
            plate.leadingAnchor.constraint(equalTo: imageContainer.leadingAnchor),
            texts.heightAnchor.constraint(greaterThanOrEqualTo: imageContainer.heightAnchor),
            field.widthAnchor.constraint(equalToConstant: Self.quantityWidth),
            bottomRow.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.bottomHeight)
        ])

        for view in [imageContainer, nameLabel] {
            let tap = UITapGestureRecognizer(target: self, action: #selector(itemTapped))
            tap.delegate = self
            view.addGestureRecognizer(tap)
        }
        applyTexts()
        applyParts()
        applyFavorite()
        applyQuantity()
        applyLabels()
        applyTap()
    }

    @objc private func itemTapped() { onTap?() }
    @objc private func removeTapped() { onRemove?() }
    @objc private func actionTapped() { onAction?() }

    private func selectTapped() {
        selected.toggle()
        onSelectedChange?(selected)
    }

    @objc private func favoriteTapped() {
        isFavorite.toggle()
        onFavoriteChange?(isFavorite)
    }

    // MARK: - Количество

    private func numberChanged(_ number: Double?) {
        // Пока вводят, число бывает пустым и за границами: наружу идёт только годное.
        guard let number, let value = Int(exactly: number), value >= minQuantity,
              value <= maxQuantity ?? .max, value != quantity else { return }
        quantity = value
        onQuantityChange?(value)
    }

    @objc private func editingEnded() {
        showQuantity()
    }

    private func applyQuantity() {
        field.minimum = Double(minQuantity)
        field.maximum = maxQuantity.map(Double.init)
        field.isEnabled = quantityEnabled && onQuantityChange != nil
        showQuantity()
    }

    private func showQuantity() {
        guard field.number != Double(quantity) else { return }
        field.number = Double(quantity)
    }

    // MARK: - Вид

    private func applyTexts() {
        priceLabel.attributedText = price.map {
            PersonalizationTypography.baseEmphasized.attributed($0, color: PersonalizationColor.textPrimary, lineBreak: .byTruncatingTail)
        }
        oldPriceLabel.attributedText = oldPrice.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textHint, lineBreak: .byTruncatingTail)
        }
        oldPriceLabel.isHidden = (oldPrice ?? "").isEmpty
        nameLabel.attributedText = name.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textPrimary, lineBreak: .byTruncatingTail)
        }
        priceRow.update()
    }

    private func applyFavorite() {
        heartButton.iconStart = isFavorite ? PersonalizationIcons.heartFill : PersonalizationIcons.heart
        heartButton.iconColor = isFavorite ? PersonalizationColor.semanticDanger : PersonalizationColor.textSecondary
        if isFavorite { heartButton.accessibilityTraits.insert(.selected) } else { heartButton.accessibilityTraits.remove(.selected) }
    }

    private func applyParts() {
        plate.isHidden = onSelectedChange == nil
        heartButton.isHidden = onFavoriteChange == nil
        removeButton.isHidden = onRemove == nil
        tools.isHidden = heartButton.isHidden && removeButton.isHidden
        actionButton.text = actionText
        actionButton.isHidden = onAction == nil || (actionText ?? "").isEmpty
        bottomRow.update()
    }

    private func applyTap() {
        // Без обработчика касания проходят дальше, а название остаётся просто текстом.
        for view in [imageContainer, nameLabel] {
            view.gestureRecognizers?.forEach { $0.isEnabled = onTap != nil }
        }
        nameLabel.isUserInteractionEnabled = onTap != nil
        nameLabel.accessibilityTraits = onTap == nil ? .staticText : .button
    }

    private func applyLabels() {
        plate.accessibilityLabel = selectLabel
        heartButton.accessibilityLabel = favoriteLabel
        removeButton.accessibilityLabel = removeLabel
        field.textField.accessibilityLabel = quantityLabel
        field.decreaseLabel = decreaseLabel
        field.increaseLabel = increaseLabel
    }

    /// Чекбокс на плашке в углу картинки. Площадка касания 44 сдвинута внутрь картинки.
    private final class CheckPlate: UIControl {

        private static let side: CGFloat = 24

        var checked = false {
            didSet { applyState() }
        }

        var onTap: (() -> Void)?

        private let checkbox = PersonalizationCheckbox()

        init() {
            super.init(frame: .zero)
            backgroundColor = PersonalizationColor.brandBackground
            layer.cornerRadius = PersonalizationRadius.md  // 6
            checkbox.isUserInteractionEnabled = false
            checkbox.isAccessibilityElement = false
            checkbox.translatesAutoresizingMaskIntoConstraints = false
            addSubview(checkbox)
            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: Self.side),
                heightAnchor.constraint(equalToConstant: Self.side),
                checkbox.topAnchor.constraint(equalTo: topAnchor),
                checkbox.leadingAnchor.constraint(equalTo: leadingAnchor),
                checkbox.widthAnchor.constraint(equalToConstant: PersonalizationCheckbox.side),
                checkbox.heightAnchor.constraint(equalToConstant: PersonalizationCheckbox.side)
            ])
            addTarget(self, action: #selector(tapped), for: .touchUpInside)
            isAccessibilityElement = true
            applyState()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        @objc private func tapped() { onTap?() }

        private func applyState() {
            checkbox.checkState = checked ? .checked : .unchecked
            accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: checked)
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // Скруглён угол, обращённый к картинке.
            layer.maskedCorners = effectiveUserInterfaceLayoutDirection == .rightToLeft ? .layerMinXMaxYCorner : .layerMaxXMaxYCorner
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            PersonalizationTouchArea.contains(point, inside: self)
        }
    }
}

extension PersonalizationCartItem: UIGestureRecognizerDelegate {
    /// Касание чекбокса — его: нажатие на картинку тогда не начинается.
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        !(touch.view is UIControl)
    }
}
