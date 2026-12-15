import UIKit

/// Плашка у нижнего края экрана: «к оформлению», «применить».
///
/// Источник: Figma Mobile SDK UI Kit, компонент Modal/Template (665:13604). Фон Background/Modal,
/// верхние углы — радиус Modal, поля 16 по вертикали и 20 по горизонтали, шаг между вью 20.
/// Содержимое даёт хост: свободную ширину забирает вью, которая слабее держит свой размер.
/// В макете плашка тёмная в обеих темах, поэтому тема вью всегда тёмная — и у содержимого тоже.
///
/// Прижатая к низу экрана, она продолжает фон под системную полосу, а содержимое держит над ней.
public final class PersonalizationModalBar: UIView {

    /// Содержимое, слева направо.
    public var content: [UIView] {
        didSet {
            oldValue.forEach { $0.removeFromSuperview() }
            content.forEach(stack.addArrangedSubview)
        }
    }

    let stack = UIStackView()

    public init(content: [UIView] = []) {
        self.content = content
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.content = []
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        overrideUserInterfaceStyle = .dark
        backgroundColor = PersonalizationColor.backgroundModal
        layer.cornerRadius = PersonalizationRadius.modal
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        clipsToBounds = true

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.gapModal  // 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let vertical = PersonalizationSpacing.xl             // 16
        let horizontal = PersonalizationSpacing.paddingModal // 20
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: vertical),
            stack.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -vertical),
            stack.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: horizontal),
            stack.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -horizontal)
        ])
        content.forEach(stack.addArrangedSubview)
    }
}
