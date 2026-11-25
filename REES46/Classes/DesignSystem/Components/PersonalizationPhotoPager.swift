import UIKit

/// Лента картинок по одной на экран: общая у галереи товара и у просмотра фото.
///
/// Страница — во всю ленту. Справа налево порядок переворачивается. Номер страницы хост может
/// поставить сам: до первой раскладки он запоминается.
final class PersonalizationPhotoPager: UIView {

    var images: [PersonalizationImageSource] = [] {
        didSet {
            guard oldValue != images else { return }
            selectedIndex = clamped(selectedIndex)
            collection.isScrollEnabled = images.count > 1
            collection.reloadData()
            needsPosition = true
            setNeedsLayout()
        }
    }

    /// Загружает картинку по адресу.
    var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { collection.reloadData() }
    }

    /// Страница на экране. Заданная здесь `onIndexChange` не зовёт.
    var selectedIndex: Int = 0 {
        didSet {
            selectedIndex = clamped(selectedIndex)
            guard oldValue != selectedIndex, !isFollowingScroll else { return }
            needsPosition = true
            setNeedsLayout()
        }
    }

    /// Страницу сменил пользователь.
    var onIndexChange: ((Int) -> Void)?

    /// Нажатие на страницу. `nil` — страница не кнопка.
    var onTap: ((Int) -> Void)? {
        didSet { if (oldValue == nil) != (onTap == nil) { collection.reloadData() } }
    }

    /// Как VoiceOver называет страницу: номер с единицы и всего.
    var pageLabel: (Int, Int) -> String = { "Photo \($0) of \($1)" } {
        didSet { collection.reloadData() }
    }

    private let contentFit: UIView.ContentMode
    private let placeholder: UIColor
    private let flow = MirroredFlow()
    private let collection: UICollectionView
    private var needsPosition = false
    private var isFollowingScroll = false
    private var laidOutSize: CGSize = .zero

    /// - Parameters:
    ///   - contentMode: заполнить страницу или вписать в неё.
    ///   - placeholder: фон страницы, пока картинки нет.
    init(contentMode: UIView.ContentMode, placeholder: UIColor) {
        contentFit = contentMode
        self.placeholder = placeholder
        collection = UICollectionView(frame: .zero, collectionViewLayout: flow)
        super.init(frame: .zero)
        flow.scrollDirection = .horizontal
        flow.minimumLineSpacing = 0
        flow.minimumInteritemSpacing = 0
        collection.backgroundColor = .clear
        collection.isPagingEnabled = true
        collection.isScrollEnabled = false
        collection.showsHorizontalScrollIndicator = false
        collection.contentInsetAdjustmentBehavior = .never
        collection.register(Page.self, forCellWithReuseIdentifier: Page.id)
        collection.dataSource = self
        collection.delegate = self
        collection.translatesAutoresizingMaskIntoConstraints = false
        addSubview(collection)
        NSLayoutConstraint.activate([
            collection.topAnchor.constraint(equalTo: topAnchor),
            collection.bottomAnchor.constraint(equalTo: bottomAnchor),
            collection.leadingAnchor.constraint(equalTo: leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private func clamped(_ index: Int) -> Int {
        min(max(index, 0), max(images.count - 1, 0))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != laidOutSize {
            laidOutSize = bounds.size
            flow.invalidateLayout()
            needsPosition = true
        }
        guard needsPosition, bounds.width > 0, !images.isEmpty else { return }
        collection.layoutIfNeeded()
        collection.contentOffset = CGPoint(x: offset(of: selectedIndex), y: 0)
        needsPosition = false
    }

    /// Справа налево первая страница стоит у правого края содержимого.
    private var isMirrored: Bool { effectiveUserInterfaceLayoutDirection == .rightToLeft }

    private func offset(of index: Int) -> CGFloat {
        let page = isMirrored ? images.count - 1 - index : index
        return CGFloat(page) * collection.bounds.width
    }

    private func index(at offset: CGFloat) -> Int {
        guard collection.bounds.width > 0 else { return selectedIndex }
        let page = Int((offset / collection.bounds.width).rounded())
        return clamped(isMirrored ? images.count - 1 - page : page)
    }

    /// Слои страниц для тестов и внешнего вида: видимые страницы ленты.
    var visiblePages: [Page] { collection.visibleCells.compactMap { $0 as? Page } }

    /// Раскладка, которая справа налево переворачивает порядок.
    private final class MirroredFlow: UICollectionViewFlowLayout {
        override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }
    }

    final class Page: UICollectionViewCell {

        static let id = "PersonalizationPhotoPager.Page"

        let imageView = UIImageView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            imageView.clipsToBounds = true
            imageView.frame = contentView.bounds
            imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            contentView.addSubview(imageView)
            isAccessibilityElement = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }
    }
}

extension PersonalizationPhotoPager: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        images.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: Page.id, for: indexPath)
        guard let page = cell as? Page, images.indices.contains(indexPath.item) else { return cell }
        page.imageView.contentMode = contentFit
        page.backgroundColor = placeholder
        images[indexPath.item].show(in: page.imageView, loader: imageLoader)
        page.accessibilityLabel = pageLabel(indexPath.item + 1, images.count)
        page.accessibilityTraits = onTap == nil ? .image : [.image, .button]
        return page
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        // Пока ленты нет, страница не нулевая: раскладка не принимает пустой размер.
        CGSize(width: max(collectionView.bounds.width, 1), height: max(collectionView.bounds.height, 1))
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onTap?(indexPath.item)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // Своя установка страницы, смена картинок и поворот экрана — не листание. Листает и
        // VoiceOver, без касаний, поэтому признак — не палец на ленте.
        guard !needsPosition, bounds.size == laidOutSize else { return }
        follow(index(at: scrollView.contentOffset.x))
    }

    /// Лента долистана до страницы `index` пользователем.
    private func follow(_ index: Int) {
        guard index != selectedIndex else { return }
        isFollowingScroll = true
        selectedIndex = index
        isFollowingScroll = false
        onIndexChange?(index)
    }
}
