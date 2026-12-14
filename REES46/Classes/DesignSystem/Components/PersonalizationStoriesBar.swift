import UIKit

/// Лента сторис: превью в горизонтальной прокрутке.
///
/// Источник: Figma Mobile SDK UI Kit, страница Stories (1:32), фреймы Stories block
/// (светлый и тёмный): `PersonalizationStoryPreview` в ряд с шагом 16 и полем 16.
/// Поле и шаг хост может поменять — `contentInsets` и `spacing`.
///
/// Пока `isLoading`, вместо превью стоят `skeletonCount` заглушек (в макете четыре).
/// Картинки грузит хост через `imageLoader`. Смена `items` с теми же id обновляет
/// превью на месте — состояние кольца и сегменты — без перезагрузки картинок.
///
/// Превью с `videoUrl` играет ролик без звука и по кругу поверх картинки-постера, пока превью
/// видно на экране и приложение не в фоне; на медленной сети, в Low Data Mode и при «Уменьшении
/// движения» — только картинка (`avatar_video.md`).
public final class PersonalizationStoriesBar: UIView {

    /// Превью в ленте.
    public struct Item {
        public var id: String
        public var title: String
        public var imageUrl: String?
        /// `default`, `pinned` или `viewed`; skeleton лента ставит сама на время загрузки.
        public var state: PersonalizationStoryCover.State
        /// Число слайдов: столько сегментов у кольца. 0 — сплошное.
        public var segments: Int
        /// Номера просмотренных слайдов: эти сегменты подсвечены.
        public var seen: Set<Int>
        /// Иконка вместо картинки (папка «Сохраненные»): по центру обложки цветом `iconColor`;
        /// `imageLoader` для такого превью не зовётся.
        public var icon: UIImage?
        public var iconColor: UIColor?
        /// Видео-превью (`avatar_video`): mp4 без звука и по кругу, `imageUrl` — его постер.
        public var videoUrl: String?

        public init(
            id: String,
            title: String,
            imageUrl: String? = nil,
            state: PersonalizationStoryCover.State = .default,
            segments: Int = 0,
            seen: Set<Int> = [],
            icon: UIImage? = nil,
            iconColor: UIColor? = nil,
            videoUrl: String? = nil
        ) {
            self.id = id
            self.title = title
            self.imageUrl = imageUrl
            self.state = state
            self.segments = segments
            self.seen = seen
            self.icon = icon
            self.iconColor = iconColor
            self.videoUrl = videoUrl
        }
    }

    public var items: [Item] = [] {
        didSet { render(previous: oldValue) }
    }

    /// Загрузка: вместо превью заглушки.
    public var isLoading = false {
        didSet {
            guard oldValue != isLoading else { return }
            rebuild()
        }
    }

    /// Сколько заглушек показывать при загрузке.
    public var skeletonCount = 4 {
        didSet { if isLoading { rebuild() } }
    }

    /// Поля ленты. По макету 16 со всех сторон.
    public var contentInsets = UIEdgeInsets(
        top: PersonalizationSpacing.xl,
        left: PersonalizationSpacing.xl,
        bottom: PersonalizationSpacing.xl,
        right: PersonalizationSpacing.xl
    ) {
        didSet { applyInsets() }
    }

    /// Шаг между превью. По макету 16.
    public var spacing: CGFloat = PersonalizationSpacing.xl {
        didSet { stack.spacing = spacing }
    }

    /// Хост кладёт аватар сторис в `UIImageView` своим загрузчиком.
    public var imageLoader: ((UIImageView, Item) -> Void)? {
        // Загрузчик, заданный после `items`, подгружает уже показанные обложки.
        didSet { reloadImages() }
    }

    /// Нажатие на превью: сторис и её индекс в `items`.
    public var onItemTap: ((Item, Int) -> Void)?

    public let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var previews: [PersonalizationStoryPreview] = []
    private var insetConstraints: [NSLayoutConstraint] = []
    /// Прокрутки, от которых зависит, видно ли превью: своя и прокрутки хоста над лентой.
    private var scrollObservations: [NSKeyValueObservation] = []
    private var notificationTokens: [NSObjectProtocol] = []
    private var isInBackground = false
    private var videosUpdateScheduled = false

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyInsets()
        observeVideoConditions()
    }

    deinit {
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
    }

    private func applyInsets() {
        NSLayoutConstraint.deactivate(insetConstraints)
        let content = scrollView.contentLayoutGuide
        insetConstraints = [
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: contentInsets.top),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -contentInsets.bottom),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: contentInsets.left),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -contentInsets.right),
            // Прокрутка только по горизонтали: по вертикали содержимое ровно по рамке.
            stack.heightAnchor.constraint(
                equalTo: scrollView.frameLayoutGuide.heightAnchor,
                constant: -(contentInsets.top + contentInsets.bottom)
            )
        ]
        NSLayoutConstraint.activate(insetConstraints)
        invalidateIntrinsicContentSize()
    }

    /// Высота — одна строка превью плюс поля; ширину задаёт хост.
    public override var intrinsicContentSize: CGSize {
        CGSize(
            width: UIView.noIntrinsicMetric,
            height: contentInsets.top + PersonalizationStoryPreview.height + contentInsets.bottom
        )
    }

    // MARK: - Видео-превью

    public override func layoutSubviews() {
        super.layoutSubviews()
        scheduleVideosUpdate()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        observeScrolls()
        // Плеер на весь экран (`fullScreen`) убирает ленту из окна — видео встают.
        updateVideos()
    }

    private func observeVideoConditions() {
        let center = NotificationCenter.default
        let names: [(Notification.Name, Bool?)] = [
            (UIApplication.didEnterBackgroundNotification, true),
            (UIApplication.willEnterForegroundNotification, false),
            (UIAccessibility.reduceMotionStatusDidChangeNotification, nil),
            (PersonalizationStoryNetwork.didChange, nil)
        ]
        notificationTokens = names.map { name, background in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                if let background { self.isInBackground = background }
                self.updateVideos()
            }
        }
    }

    /// Следить за прокруткой своей ленты и всех прокруток над ней (лента в таблице хоста).
    private func observeScrolls() {
        scrollObservations = []
        guard window != nil else { return }
        var view: UIView? = scrollView
        while let current = view {
            if let scroll = current as? UIScrollView {
                scrollObservations.append(scroll.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                    self?.scheduleVideosUpdate()
                })
            }
            view = current.superview
        }
    }

    private func scheduleVideosUpdate() {
        guard !videosUpdateScheduled else { return }
        videosUpdateScheduled = true
        // После раскладки: рамки превью в стеке ставятся позже раскладки ленты.
        DispatchQueue.main.async { [weak self] in
            self?.videosUpdateScheduled = false
            self?.updateVideos()
        }
    }

    /// Видео играют только у превью на экране; остальные освобождают плееры.
    func updateVideos() {
        let active = !isLoading && !isInBackground && window != nil
        for preview in previews {
            let video = preview.cover.avatarVideo
            video.isOnScreen = active && video.url != nil && Self.isVisible(preview.cover)
            // Сеть или Reduce Motion могли смениться при той же видимости.
            video.update()
        }
    }

    /// Хоть часть вида видна в окне: не скрыта и не обрезана прокрутками и обрезающими предками.
    static func isVisible(_ view: UIView) -> Bool {
        guard let window = view.window, !view.isHidden, view.alpha > 0.01 else { return false }
        var rect = view.convert(view.bounds, to: window)
        var ancestor = view.superview
        while let current = ancestor, current !== window {
            if current.isHidden || current.alpha <= 0.01 { return false }
            if current.clipsToBounds || current is UIScrollView {
                rect = rect.intersection(current.convert(current.bounds, to: window))
            }
            ancestor = current.superview
        }
        rect = rect.intersection(window.bounds)
        return !rect.isNull && rect.width > 0 && rect.height > 0
    }

    /// Те же сторис в том же порядке — обновить превью на месте, иначе собрать заново.
    private func render(previous: [Item]) {
        guard !isLoading else { return }
        defer { scheduleVideosUpdate() }
        let sameStories = previous.map(\.id) == items.map(\.id) && previews.count == items.count
        guard sameStories else {
            rebuild()
            return
        }
        for (index, item) in items.enumerated() {
            let preview = previews[index]
            apply(item, to: preview)
            if previous[index].imageUrl != item.imageUrl || previous[index].icon != item.icon {
                preview.cover.imageView.image = nil
                loadImage(item, into: preview)
            }
        }
    }

    private func rebuild() {
        previews.forEach {
            $0.cover.avatarVideo.url = nil
            $0.removeFromSuperview()
        }
        previews = []
        if isLoading {
            for _ in 0..<max(0, skeletonCount) {
                let preview = PersonalizationStoryPreview(state: .skeleton)
                stack.addArrangedSubview(preview)
                previews.append(preview)
            }
            return
        }
        for (index, item) in items.enumerated() {
            let preview = PersonalizationStoryPreview()
            apply(item, to: preview)
            preview.onTap = { [weak self] in
                guard let self, index < self.items.count else { return }
                self.onItemTap?(self.items[index], index)
            }
            stack.addArrangedSubview(preview)
            previews.append(preview)
            loadImage(item, into: preview)
        }
        scheduleVideosUpdate()
    }

    private func reloadImages() {
        guard !isLoading, previews.count == items.count else { return }
        for (index, item) in items.enumerated() where item.icon == nil {
            imageLoader?(previews[index].cover.imageView, item)
        }
    }

    /// Картинка превью: иконка — сама, по центру; иначе — загрузчик хоста.
    private func loadImage(_ item: Item, into preview: PersonalizationStoryPreview) {
        let imageView = preview.cover.imageView
        guard let icon = item.icon else {
            imageView.contentMode = .scaleAspectFill
            imageLoader?(imageView, item)
            return
        }
        imageView.contentMode = .center
        imageView.image = icon
        imageView.tintColor = item.iconColor
    }

    private func apply(_ item: Item, to preview: PersonalizationStoryPreview) {
        preview.title = item.title
        preview.state = item.state
        preview.cover.segments = item.segments
        preview.cover.seen = item.seen
        // У иконки (папка «Сохраненные») видео нет.
        preview.cover.avatarVideo.url = item.icon == nil ? item.videoUrl : nil
    }
}
