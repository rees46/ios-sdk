import UIKit

/// Дата над сообщениями ленты.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Title/Message date (688:8310): строка 14/20
/// Text/Hint по центру. Дату хост отдаёт уже отформатированной.
public final class PersonalizationMessageDate: UIView {

    public var text: String? {
        didSet { applyText() }
    }

    private let label = UILabel()

    public init(text: String? = nil) {
        super.init(frame: .zero)
        self.text = text
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyText()
    }

    private func applyText() {
        label.attributedText = text.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textHint, alignment: .center)
        }
    }
}
