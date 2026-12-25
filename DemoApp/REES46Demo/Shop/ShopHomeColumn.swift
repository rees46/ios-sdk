import UIKit
import REES46

/// The rows of Home under its header, one column: the search row, the shop's banners, the stories, the
/// recommender carousel and the categories, with the gaps of the page — 12 under the search row, then 24.
///
/// The row of the banners is there while their group has any: the group tells its changes, and without
/// banners the row is hidden with its gap, so the stories stand 12 under the search row. The search mode
/// hides every row but its own; the banners it hides count no show until they are back.
final class ShopHomeColumn: UIStackView {

    /// The search panel is open.
    var isSearching = false {
        didSet {
            blockRows.forEach { $0.isHidden = isSearching }
            updateBanners()
        }
    }

    private let banners: PersonalizationBannerGroupView
    private let bannersRow: UIView
    /// Rows hidden by the search alone.
    private let blockRows: [UIView]

    /// `bannersRow` holds `banners` at the page's margins, the other rows their widgets.
    init(searchRow: UIView, banners: PersonalizationBannerGroupView, bannersRow: UIView, stories: UIView, recommender: UIView, categories: UIView) {
        self.banners = banners
        self.bannersRow = bannersRow
        blockRows = [stories, recommender, categories]
        super.init(frame: .zero)
        axis = .vertical
        [searchRow, bannersRow, stories, recommender, categories].forEach(addArrangedSubview)
        // A hidden row takes its gap along: the gap of the row before it stays.
        setCustomSpacing(PersonalizationSpacing.lg, after: searchRow)      // 12
        setCustomSpacing(PersonalizationSpacing.xl3, after: bannersRow)    // 24
        // 24 between the rows; the carousel brings 16 of them as its own padding.
        setCustomSpacing(PersonalizationSpacing.md, after: stories)        // 8
        setCustomSpacing(PersonalizationSpacing.md, after: recommender)    // 8
        banners.onChange = { [weak self] _ in self?.updateBanners() }
        updateBanners()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateBanners() {
        let hidden = isSearching || banners.isEmpty
        // UIStackView counts repeated writes of `isHidden`: only a change goes to it.
        if bannersRow.isHidden != hidden { bannersRow.isHidden = hidden }
    }
}
