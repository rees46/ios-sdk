import UIKit

// Карусель `slide` попапа v3 (DEV-4872): лента до 12 слайдов с картинкой, подписью и кнопкой,
// стрелки, точки, свайп и автопрокрутка — как фрагмент сайта (`elements/slide.rb` и `SLIDER`
// рантайма компилятора дизайна).
//
// Стрелки и автопрокрутка идут по кругу; свайп (больше 40 и больше вертикального сдвига) и «Далее»
// на краях не листают. Любое ручное переключение (свайп, стрелка, точка, «Далее») выключает
// автопрокрутку. `click` — только переход по ссылке слайда или кнопки-ссылки; навигация кликом не
// считается. Кнопка `close` закрывает попап с `close`.

/// Что рисует карусель: значения после правила умолчаний, ссылки проверены и подставлены.
struct PopupV3SlideSpec {

    enum ButtonAction: String { case link, next, close }

    struct Slide: Equatable {
        /// Только http(s).
        let imageUrl: String?
        let imageAlt: String?
        /// Подпись с разметкой; `nil` — нет.
        let message: String?
        /// Тап по слайду; только безопасные схемы.
        let link: String?
        /// Подпись кнопки; `nil` — кнопки нет (пустая подпись или ссылка без адреса).
        let buttonText: String?
        let buttonAction: ButtonAction
        /// Адрес кнопки `link`: `buttonHref`, иначе ссылка слайда.
        let buttonLink: String?

        var hasButton: Bool { buttonText != nil }
        /// Без картинки подпись стоит по центру слайда.
        var isTextOnly: Bool { imageUrl == nil && message != nil }
    }

    static let maxSlides = 12
    static let minHeight: Double = 80
    static let minInterval: TimeInterval = 1
    /// Свайп листает, если сдвиг больше и больше вертикального.
    static let swipeDistance: CGFloat = 40

    let slides: [Slide]
    let height: Double
    let autoHeight: Bool
    let autoplay: Bool
    /// Секунды автопрокрутки.
    let interval: TimeInterval
    let showsArrows: Bool
    let showsDots: Bool
    let fit: PopupV3ImageSpec.Fit
    let background: CSSColor
    let textColor: CSSColor
    let radius: Double
    let borderWidth: Double
    let borderColor: CSSColor
    let fontFamily: String?
    let messageAlign: PopupV3HAlign
    let messageFontSize: Double
    let messageFontWeight: Double
    let lineHeight: Double
    let buttonStyle: PopupV3ButtonStyle

    static func usesAutoHeight(_ element: PopupV3Element) -> Bool {
        guard element.type == "slide", let flag = element.style["slideAutoHeight"] as? NSNumber else { return false }
        return PopupV3Value.isBool(flag) && flag.boolValue
    }

    init(_ element: PopupV3Element, runtime: [String: String] = [:]) {
        func text(_ value: Any?) -> String? {
            PopupV3Value.string(value).map { element.substitute($0, runtime: runtime) }
        }
        func trimmed(_ value: Any?) -> String? {
            guard let value = text(value)?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return value
        }
        let raw = (element.style["slides"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        if raw.count > Self.maxSlides {
            PopupsV3Log.log("carousel \(element.id) has \(raw.count) slides, only \(Self.maxSlides) are drawn")
        }
        slides = raw.prefix(Self.maxSlides).map { slide in
            let link = PopupV3Links.usable(text(slide["linkHref"]))
            let action = (slide["buttonAction"] as? String).flatMap(ButtonAction.init(rawValue:)) ?? .link
            let buttonLink = action == .link ? PopupV3Links.usable(text(slide["buttonHref"])) ?? link : nil
            var buttonText = trimmed(slide["buttonText"])
            // Кнопка-ссылка без адреса ничего бы не делала — её нет.
            if action == .link && buttonLink == nil { buttonText = nil }
            return Slide(
                imageUrl: PopupV3Links.safeHTTP(text(slide["imageUrl"])),
                imageAlt: text(slide["imageAlt"]),
                message: trimmed(slide["message"]),
                link: link,
                buttonText: buttonText,
                buttonAction: action,
                buttonLink: buttonLink
            )
        }
        height = max(Self.minHeight, element.num("slideHeight", 220))
        autoHeight = Self.usesAutoHeight(element)
        autoplay = element.bool("slideAutoplay") != false
        interval = max(Self.minInterval, element.num("slideIntervalMs", 4000) / 1000)
        let several = slides.count > 1
        showsArrows = several && element.bool("slideShowArrows") != false
        showsDots = several && element.bool("slideShowDots") != false
        fit = element.string("imageObjectFit").flatMap(PopupV3ImageSpec.Fit.init(rawValue:)) ?? .cover
        background = element.color("bgColor", CSSColor(red: 0x0f, green: 0x17, blue: 0x2a, alpha: 255))
        textColor = element.color("textColor", .white)
        radius = element.num("borderRadius", 12)
        borderWidth = element.num("borderWidth", 0)
        borderColor = element.color("borderColor", CSSColor(red: 0xe2, green: 0xe8, blue: 0xf0, alpha: 255))
        fontFamily = element.string("fontFamily")
        messageAlign = PopupV3HAlign(element.value("messageAlign")) ?? .center
        messageFontSize = element.num("messageFontSize", element.num("fontSize", 16))
        messageFontWeight = element.num("messageFontWeight", element.num("fontWeight", 600))
        lineHeight = element.num("lineHeight", 1.35)
        buttonStyle = PopupV3ButtonStyle(
            background: element.color("slideButtonBgColor", .white),
            textColor: element.color("slideButtonTextColor", CSSColor(red: 0x0f, green: 0x17, blue: 0x2a, alpha: 255)),
            fontSize: 14,
            radius: element.num("slideButtonRadius", 10),
            paddingX: 18,
            paddingY: 8
        )
    }

    func viewportHeight(width: CGFloat, image: CGSize?) -> CGFloat {
        guard autoHeight, width.isFinite, width > 0, let image,
              image.width.isFinite, image.width > 0, image.height.isFinite, image.height > 0 else { return CGFloat(height) }
        let scaled = width * image.height / image.width
        return scaled.isFinite ? max(CGFloat(Self.minHeight), scaled) : CGFloat(height)
    }

    /// Ручное листание свайпом: следующий или предыдущий слайд, на краях — `nil`.
    static func swipeTarget(index: Int, count: Int, dx: CGFloat, dy: CGFloat) -> Int? {
        guard abs(dx) >= swipeDistance, abs(dx) >= abs(dy) else { return nil }
        if dx < 0 && index < count - 1 { return index + 1 }
        if dx > 0 && index > 0 { return index - 1 }
        return nil
    }
}

/// Карусель: лента слайдов, стрелки, точки, свайп, автопрокрутка.
final class PopupV3SlideView: UIView, UIGestureRecognizerDelegate {

    static let dotsHeight: CGFloat = 26

    let spec: PopupV3SlideSpec
    let viewport = UIView()
    private let body = UIStackView()
    private lazy var viewportHeight = viewport.heightAnchor.constraint(equalToConstant: CGFloat(spec.height))
    private var relayoutPending = false
    let track = UIView()
    private(set) var pages: [PopupV3SlidePage] = []
    private(set) var dots: [UIControl] = []
    private(set) var arrows: [UIButton] = []
    private(set) var index = 0
    private weak var context: PopupV3RenderContext?
    private let clock: PopupsV3Clock
    private var timer: PopupsV3Timer?
    /// Автопрокрутка выключена ручным переключением или закрытием попапа.
    private(set) var autoplayStopped = false
    private var dragShift: CGFloat = 0
    private var wasInWindow = false
    let pan = UIPanGestureRecognizer()

    /// Без слайдов карусель не рисуется.
    static func make(_ element: PopupV3Element, context: PopupV3RenderContext) -> UIView? {
        let spec = PopupV3SlideSpec(element, runtime: context.runtime)
        guard !spec.slides.isEmpty else {
            PopupsV3Log.log("carousel \(element.id) has no slides, skipped")
            return nil
        }
        let view = PopupV3BoxView(box: element.box)
        view.fill(with: PopupV3SlideView(spec: spec, context: context))
        return view
    }

    init(spec: PopupV3SlideSpec, context: PopupV3RenderContext) {
        self.spec = spec
        self.context = context
        self.clock = context.clock
        super.init(frame: .zero)
        clipsToBounds = true
        layer.cornerRadius = CGFloat(spec.radius)
        layer.borderWidth = CGFloat(spec.borderWidth)
        layer.borderColor = spec.borderColor.uiColor.cgColor
        backgroundColor = spec.background.uiColor
        viewport.translatesAutoresizingMaskIntoConstraints = false
        viewport.clipsToBounds = true
        body.axis = .vertical
        body.translatesAutoresizingMaskIntoConstraints = false
        addSubview(body)
        body.addArrangedSubview(viewport)
        viewport.addSubview(track)
        for (number, slide) in spec.slides.enumerated() {
            let page = PopupV3SlidePage(slide: slide, spec: spec, context: context)
            page.onImageChange = { [weak self] in
                guard let self, number == self.index else { return }
                self.updateHeight()
            }
            page.onLink = { [weak self] link in self?.follow(link) }
            page.onButton = { [weak self] in self?.pressed(slide, at: number) }
            track.addSubview(page)
            pages.append(page)
        }
        if let footer = pages.first?.footer { body.addArrangedSubview(footer) }
        var constraints = [
            body.topAnchor.constraint(equalTo: topAnchor),
            body.leadingAnchor.constraint(equalTo: leadingAnchor),
            body.trailingAnchor.constraint(equalTo: trailingAnchor),
            viewportHeight
        ]
        if spec.showsArrows { constraints += makeArrows() }
        if spec.showsDots {
            constraints += makeDots()
        } else {
            constraints.append(body.bottomAnchor.constraint(equalTo: bottomAnchor))
        }
        NSLayoutConstraint.activate(constraints)
        pan.addTarget(self, action: #selector(panned(_:)))
        pan.delegate = self
        viewport.addGestureRecognizer(pan)
        isAccessibilityElement = false
        updateDots()
        scheduleAutoplay()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.cancel()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateHeight()
        // Вложенный UIStackView раскладывает viewport позже. Ширина карусели уже
        // актуальна, а высота области задана её constraint.
        let size = CGSize(width: bounds.width, height: viewportHeight.constant)
        for (number, page) in pages.enumerated() {
            // У соседнего текстового слайда своя высота даже при картинке высотой 80.
            let height = page.slide.imageUrl == nil ? CGFloat(spec.height) : size.height
            page.frame = CGRect(x: CGFloat(number) * size.width, y: 0, width: size.width, height: height)
        }
        track.bounds = CGRect(x: 0, y: 0, width: size.width * CGFloat(pages.count), height: size.height)
        track.center = CGPoint(x: track.bounds.width / 2, y: size.height / 2)
        placeTrack()
    }

    /// Ширина известна после раскладки. Откладываем relayout рамки, чтобы не вызвать
    /// layoutIfNeeded рекурсивно из layoutSubviews.
    private func updateHeight(footerChanged: Bool = false) {
        guard spec.autoHeight, pages.indices.contains(index) else { return }
        let height = spec.viewportHeight(width: bounds.width, image: pages[index].imageView.image?.size)
        guard viewportHeight.constant != height || footerChanged else { return }
        viewportHeight.constant = height
        guard !relayoutPending else { return }
        relayoutPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.relayoutPending = false
            self.context?.actions?.relayout()
        }
    }

    /// Попап закрыт (карусель ушла с экрана) — автопрокрутка встаёт навсегда.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            wasInWindow = true
        } else if wasInWindow {
            stopAutoplay()
        }
    }

    // MARK: - Листание

    private func placeTrack() {
        track.transform = CGAffineTransform(translationX: -CGFloat(index) * bounds.width + dragShift, y: 0)
    }

    /// Слайд `next` (по кругу), с анимацией.
    func go(to next: Int, animated: Bool = true) {
        let count = pages.count
        guard count > 0 else { return }
        let previous = index
        index = ((next % count) + count) % count
        if previous != index, spec.autoHeight {
            let old = pages[previous].footer, new = pages[index].footer
            old?.removeFromSuperview()
            if let new { body.addArrangedSubview(new) }
            updateHeight(footerChanged: old != nil || new != nil)
        }
        dragShift = 0
        updateDots()
        let move = { self.placeTrack() }
        if animated && window != nil {
            UIView.animate(withDuration: 0.32, delay: 0, options: [.curveEaseInOut, .allowUserInteraction], animations: move)
        } else {
            move()
        }
        pages.enumerated().forEach { $0.element.accessibilityElementsHidden = $0.offset != index }
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// Ручное переключение: автопрокрутка выключается.
    func manual(_ next: Int) {
        stopAutoplay()
        go(to: next)
    }

    func previous() { manual(index - 1) }

    func next() { manual(index + 1) }

    func select(_ dot: Int) { manual(dot) }

    private func pressed(_ slide: PopupV3SlideSpec.Slide, at number: Int) {
        guard number == index || pages.count == 1 else { return }
        switch slide.buttonAction {
        case .next:
            // На последнем слайде «Далее» ничего не делает.
            if index < pages.count - 1 { manual(index + 1) }
        case .close:
            stopAutoplay()
            context?.actions?.close()
        case .link:
            if let link = slide.buttonLink { follow(link) }
        }
    }

    private func follow(_ link: String) {
        context?.actions?.event("click", channel: nil)
        context?.actions?.open(link)
    }

    // MARK: - Автопрокрутка

    private func scheduleAutoplay() {
        timer?.cancel()
        timer = nil
        guard spec.autoplay, !autoplayStopped, pages.count > 1 else { return }
        timer = clock.schedule(after: spec.interval) { [weak self] in
            guard let self, self.timer != nil else { return }
            self.timer = nil
            // Попап закрыт — дальше не листаем.
            if self.wasInWindow && self.window == nil { return self.stopAutoplay() }
            self.go(to: self.index + 1)
            self.scheduleAutoplay()
        }
    }

    func stopAutoplay() {
        autoplayStopped = true
        timer?.cancel()
        timer = nil
    }

    /// Автопрокрутка ждёт следующего шага.
    var isAutoplaying: Bool { timer != nil }

    // MARK: - Свайп

    /// Ось — по первому сдвигу: горизонтальный листает карусель, вертикальный уходит прокрутке
    /// и свайп-закрытию боттомшита.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        let velocity = pan.velocity(in: viewport)
        return pages.count > 1 && abs(velocity.x) > abs(velocity.y)
    }

    /// Прокрутка рамки, свайп-закрытие и лента группы баннеров ждут, пока карусель не откажется от жеста.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, other is UIPanGestureRecognizer, let host = other.view else { return false }
        return viewport.isDescendant(of: host) && other.view !== viewport
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        let translation = pan.translation(in: viewport)
        switch pan.state {
        case .began:
            timer?.cancel()
            timer = nil
        case .changed:
            // На краях лента тянется втрое слабее и не листает.
            let atEdge = (translation.x > 0 && index == 0) || (translation.x < 0 && index == pages.count - 1)
            dragShift = atEdge ? translation.x / 3 : translation.x
            placeTrack()
        case .ended, .cancelled, .failed:
            if pan.state == .ended, let target = PopupV3SlideSpec.swipeTarget(index: index, count: pages.count, dx: translation.x, dy: translation.y) {
                manual(target)
            } else {
                go(to: index)
                scheduleAutoplay()
            }
        default:
            break
        }
    }

    // MARK: - Стрелки и точки

    private func makeArrows() -> [NSLayoutConstraint] {
        let texts = context?.texts ?? .current
        var constraints: [NSLayoutConstraint] = []
        for (glyph, label, forward) in [("‹", texts.previous, false), ("›", texts.next, true)] {
            let arrow = UIButton(type: .custom)
            arrow.translatesAutoresizingMaskIntoConstraints = false
            arrow.setTitle(glyph, for: .normal)
            arrow.setTitleColor(.white, for: .normal)
            arrow.titleLabel?.font = .systemFont(ofSize: 18)
            arrow.backgroundColor = CSSColor(red: 15, green: 23, blue: 42, alpha: 140).uiColor
            arrow.layer.cornerRadius = 14
            arrow.accessibilityLabel = label
            arrow.accessibilityIdentifier = forward ? "popupV3.slide.next" : "popupV3.slide.previous"
            arrow.popupV3OnTap { [weak self] in
                if forward { self?.next() } else { self?.previous() }
            }
            viewport.addSubview(arrow)
            arrows.append(arrow)
            constraints += [
                arrow.widthAnchor.constraint(equalToConstant: 28),
                arrow.heightAnchor.constraint(equalToConstant: 28),
                arrow.centerYAnchor.constraint(equalTo: viewport.centerYAnchor),
                forward
                    ? viewport.trailingAnchor.constraint(equalTo: arrow.trailingAnchor, constant: 8)
                    : arrow.leadingAnchor.constraint(equalTo: viewport.leadingAnchor, constant: 8)
            ]
        }
        return constraints
    }

    private func makeDots() -> [NSLayoutConstraint] {
        let texts = context?.texts ?? .current
        let row = UIStackView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = 6
        row.alignment = .center
        addSubview(row)
        var constraints = [
            row.topAnchor.constraint(equalTo: body.bottomAnchor, constant: 8),
            row.centerXAnchor.constraint(equalTo: centerXAnchor),
            row.heightAnchor.constraint(equalToConstant: 8),
            bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: 10)
        ]
        for number in pages.indices {
            let dot = UIControl()
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.layer.cornerRadius = 4
            dot.isAccessibilityElement = true
            dot.accessibilityTraits = .button
            dot.accessibilityLabel = String(format: texts.slideNumber, number + 1)
            dot.popupV3OnTap { [weak self] in self?.select(number) }
            let width = dot.widthAnchor.constraint(equalToConstant: 8)
            dotWidths.append(width)
            constraints += [width, dot.heightAnchor.constraint(equalToConstant: 8)]
            row.addArrangedSubview(dot)
            dots.append(dot)
        }
        return constraints
    }

    private var dotWidths: [NSLayoutConstraint] = []

    /// Активная точка шире и цвета текста.
    private func updateDots() {
        for (number, dot) in dots.enumerated() {
            let active = number == index
            dotWidths[number].constant = active ? 16 : 8
            dot.backgroundColor = active ? spec.textColor.uiColor : UIColor(white: 1, alpha: 0.45)
            if active { dot.accessibilityTraits.insert(.selected) } else { dot.accessibilityTraits.remove(.selected) }
        }
    }
}

/// Слайд: картинка, подпись (внизу на затемнении или по центру без картинки), кнопка у нижнего края.
final class PopupV3SlidePage: UIView, UIGestureRecognizerDelegate {

    let slide: PopupV3SlideSpec.Slide
    let imageView = UIImageView()
    private(set) var caption: PopupV3Label?
    private(set) var button: PopupV3ButtonControl?
    private let shade = CAGradientLayer()
    private let captionBox = UIView()
    var onLink: ((String) -> Void)?
    var onImageChange: (() -> Void)?
    /// В авторежиме подпись и кнопка не отнимают место у картинки.
    private(set) var footer: UIStackView?
    var onButton: (() -> Void)?

    init(slide: PopupV3SlideSpec.Slide, spec: PopupV3SlideSpec, context: PopupV3RenderContext) {
        self.slide = slide
        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = spec.background.uiColor
        var constraints: [NSLayoutConstraint] = []
        let buttonSpace: CGFloat = slide.hasButton ? 56 : 0
        if spec.autoHeight, slide.imageUrl != nil, slide.message != nil || slide.hasButton {
            let stack = UIStackView()
            stack.axis = .vertical
            stack.alignment = .center
            stack.spacing = 10
            stack.isLayoutMarginsRelativeArrangement = true
            stack.layoutMargins = UIEdgeInsets(top: 10, left: 12, bottom: 12, right: 12)
            footer = stack
        }
        if let url = slide.imageUrl {
            imageView.translatesAutoresizingMaskIntoConstraints = false
            imageView.clipsToBounds = true
            imageView.isAccessibilityElement = slide.imageAlt != nil
            imageView.accessibilityLabel = slide.imageAlt
            switch spec.fit {
            case .cover: imageView.contentMode = .scaleAspectFill
            case .contain: imageView.contentMode = .scaleAspectFit
            case .fill: imageView.contentMode = .scaleToFill
            case .none: imageView.contentMode = .center
            }
            addSubview(imageView)
            constraints += [
                imageView.topAnchor.constraint(equalTo: topAnchor),
                imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
                imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
                imageView.trailingAnchor.constraint(equalTo: trailingAnchor)
            ]
            PersonalizationStoryImages.shared.load(url) { [weak self] picture in
                self?.display(picture)
            }
        }
        if let message = slide.message {
            let label = PopupV3Label()
            label.translatesAutoresizingMaskIntoConstraints = false
            label.attributedText = PopupV3Fonts.attributed(
                PopupV3Markup.spans(message), size: spec.messageFontSize, weight: spec.messageFontWeight, family: spec.fontFamily,
                color: spec.textColor, lineHeight: spec.lineHeight, align: PopupV3Fonts.alignment(spec.messageAlign)
            )
            label.accessibilityLabel = PopupV3Markup.plain(message)
            captionBox.translatesAutoresizingMaskIntoConstraints = false
            captionBox.isUserInteractionEnabled = false
            if let footer {
                footer.addArrangedSubview(label)
                constraints.append(label.widthAnchor.constraint(equalTo: footer.layoutMarginsGuide.widthAnchor))
            } else if slide.isTextOnly {
                captionBox.addSubview(label)
                addSubview(captionBox)
                // Без картинки — по центру слайда, поля 16/20, над кнопкой.
                constraints += [
                    captionBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
                    trailingAnchor.constraint(equalTo: captionBox.trailingAnchor, constant: 20),
                    captionBox.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -buttonSpace / 2),
                    // Если высота задана впритык, сначала уступает поле над подписью.
                    captionBox.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 16).withPriority(.defaultHigh),
                    label.topAnchor.constraint(equalTo: captionBox.topAnchor),
                    label.bottomAnchor.constraint(equalTo: captionBox.bottomAnchor),
                    label.leadingAnchor.constraint(equalTo: captionBox.leadingAnchor),
                    label.trailingAnchor.constraint(equalTo: captionBox.trailingAnchor)
                ]
            } else {
                captionBox.addSubview(label)
                addSubview(captionBox)
                // Поверх картинки внизу, на затемнении (прозрачный → 55 % чёрного).
                shade.colors = [UIColor.clear.cgColor, UIColor(white: 0, alpha: 0.55).cgColor]
                captionBox.layer.insertSublayer(shade, at: 0)
                constraints += [
                    captionBox.leadingAnchor.constraint(equalTo: leadingAnchor),
                    captionBox.trailingAnchor.constraint(equalTo: trailingAnchor),
                    captionBox.bottomAnchor.constraint(equalTo: bottomAnchor),
                    captionBox.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
                    label.topAnchor.constraint(equalTo: captionBox.topAnchor, constant: 10),
                    captionBox.bottomAnchor.constraint(equalTo: label.bottomAnchor, constant: 10 + buttonSpace),
                    label.leadingAnchor.constraint(equalTo: captionBox.leadingAnchor, constant: 12),
                    captionBox.trailingAnchor.constraint(equalTo: label.trailingAnchor, constant: 12)
                ]
            }
            caption = label
        }
        if let text = slide.buttonText {
            let control = PopupV3ButtonControl(text: text, style: spec.buttonStyle, family: spec.fontFamily, weight: 600, lineHeight: 1.3)
            control.translatesAutoresizingMaskIntoConstraints = false
            control.accessibilityIdentifier = "popupV3.slide.button"
            if slide.buttonAction == .link { control.accessibilityTraits.insert(.link) }
            let once = PopupV3Debounce()
            control.popupV3OnTap { [weak self] in
                guard once.allow() else { return }
                self?.onButton?()
            }
            if let footer {
                footer.addArrangedSubview(control)
                constraints.append(control.widthAnchor.constraint(lessThanOrEqualTo: footer.layoutMarginsGuide.widthAnchor))
            } else {
                addSubview(control)
                constraints += [
                    control.centerXAnchor.constraint(equalTo: centerXAnchor),
                    bottomAnchor.constraint(equalTo: control.bottomAnchor, constant: 12),
                    control.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24)
                ]
            }
            button = control
        }
        NSLayoutConstraint.activate(constraints)
        if slide.link != nil {
            for area in [self, footer].compactMap({ $0 }) {
                let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
                tap.delegate = self
                area.addGestureRecognizer(tap)
            }
            accessibilityTraits.insert(.link)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        shade.frame = captionBox.bounds
    }

    func display(_ picture: PersonalizationStoryPicture?) {
        switch picture {
        case .image(let image)?: imageView.image = image
        case .gif(let gif)?: imageView.image = UIImage(data: gif.data)
        case nil: imageView.image = nil
        }
        onImageChange?()
    }

    /// Тап по слайду — ссылка слайда (по кнопке — действие кнопки).
    @objc func tapped() {
        if let link = slide.link { onLink?(link) }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var node = touch.view
        while let current = node, current !== self {
            if current is UIControl { return false }
            node = current.superview
        }
        return true
    }
}
