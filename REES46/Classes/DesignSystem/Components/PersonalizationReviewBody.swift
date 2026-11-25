import UIKit

/// Раздел отзыва: «Достоинства», «Недостатки», «Комментарий» — подписи у хоста.
public struct PersonalizationReviewSection: Equatable {
    public let title: String
    public let text: String

    public init(title: String, text: String) {
        self.title = title
        self.text = text
    }
}

/// Общая часть отзывов: рекомендация, разделы и фото. Пустая часть места не держит.
final class PersonalizationReviewBody: UIView {

    var recommendation: String? {
        didSet { applyTexts() }
    }

    var sections: [PersonalizationReviewSection] = [] {
        didSet { if oldValue != sections { rebuildSections() } }
    }

    let photos = PersonalizationReviewPhotos()

    /// Показать нечего: общий стек тогда не держит под эту часть шаг.
    var isEmpty: Bool { (recommendation ?? "").isEmpty && sections.isEmpty && photos.photos.isEmpty }

    private let column = UIStackView()
    private let recommendationLabel = UILabel()
    private var sectionViews: [UIView] = []

    /// - Parameter gap: шаг между рекомендацией, разделами и фото.
    init(gap: CGFloat) {
        super.init(frame: .zero)
        recommendationLabel.numberOfLines = 0
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = gap
        column.addArrangedSubview(recommendationLabel)
        column.addArrangedSubview(photos)
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyTexts()
        applyPhotos()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Фото поменялись.
    func applyPhotos() {
        photos.isHidden = photos.photos.isEmpty
        isHidden = isEmpty
    }

    private func applyTexts() {
        recommendationLabel.attributedText = recommendation.map {
            PersonalizationTypography.baseEmphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        recommendationLabel.isHidden = (recommendation ?? "").isEmpty
        isHidden = isEmpty
    }

    private func rebuildSections() {
        sectionViews.forEach { $0.removeFromSuperview() }
        sectionViews = sections.map { section in
            let title = UILabel()
            title.numberOfLines = 0
            title.attributedText = PersonalizationTypography.baseEmphasized.attributed(section.title, color: PersonalizationColor.textPrimary)
            title.isHidden = section.title.isEmpty
            let text = UILabel()
            text.numberOfLines = 0
            text.attributedText = PersonalizationTypography.baseDefault.attributed(section.text, color: PersonalizationColor.textSecondary)
            text.isHidden = section.text.isEmpty
            let view = UIStackView(arrangedSubviews: [title, text])
            view.axis = .vertical
            view.spacing = PersonalizationSpacing.sm  // 4
            return view
        }
        for (index, view) in sectionViews.enumerated() {
            column.insertArrangedSubview(view, at: 1 + index)
        }
        isHidden = isEmpty
    }
}
