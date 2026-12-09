import UIKit

private typealias Style = PersonalizationStoryPollView.Style

/// Рендер вида виджета (`widget_type`): рисует содержимое карточки под вопросом — форму или
/// отвеченное состояние. Отправку, ошибку, «Ответить заново» и удержание слайда ведёт карточка.
/// Новый вид добавляется в `StoryWidgetRenderers.registry`.
protocol StoryWidgetRenderer {
    /// Элемент полон настолько, что его можно нарисовать; иначе виджета нет.
    func accepts(_ widget: PersonalizationStoryWidget) -> Bool
    /// Содержимое карточки: `answered` — отвеченное состояние.
    func build(in card: PersonalizationStoryWidgetView, answered: Bool)
    /// Выделение и доступность без пересборки.
    func update(_ card: PersonalizationStoryWidgetView)
}

/// Реестр рендеров по `widget_type`, как `registry.ts` веба: вид, которого SDK не знает, не
/// рисуется — SDK может быть старше ленты.
enum StoryWidgetRenderers {

    static var registry: [String: StoryWidgetRenderer] = [
        "vote": StoryVoteRenderer()
    ]

    /// Рендер виджета; неизвестный вид или неполный элемент — `nil`.
    static func renderer(for widget: PersonalizationStoryWidget) -> StoryWidgetRenderer? {
        guard !widget.id.isEmpty, let renderer = registry[widget.type], renderer.accepts(widget) else { return nil }
        return renderer
    }
}

/// Голосование (`vote`, DEV-4882): вопрос и от двух вариантов, один выбирается тапом и сразу
/// уходит. После ответа выбранный вариант подсвечен, при `show_results` — доли вариантов полосами.
/// Строки вариантов — как у мини-опроса (`PollOptionRow`).
struct StoryVoteRenderer: StoryWidgetRenderer {

    func accepts(_ widget: PersonalizationStoryWidget) -> Bool {
        widget.options.count >= 2
    }

    func build(in card: PersonalizationStoryWidgetView, answered: Bool) {
        let controller = card.controller
        let widget = controller.widget
        let results = answered && widget.showResults ? controller.results : nil
        let list = UIStackView()
        list.axis = .vertical
        list.spacing = Style.optionGap
        var rows: [PollOptionRow] = []
        for (index, option) in widget.options.enumerated() {
            let row = PollOptionRow(
                option: PersonalizationStoryPoll.Option(id: index, label: option.label),
                index: index,
                percent: results?.percent(of: option.id),
                interactive: !answered
            )
            if !answered {
                let id = option.id
                row.addAction(UIAction { [weak controller] _ in controller?.answer(optionIds: [id]) }, for: .touchUpInside)
            }
            list.addArrangedSubview(row)
            rows.append(row)
        }
        card.optionRows = rows
        card.add(list)
    }

    func update(_ card: PersonalizationStoryWidgetView) {
        let controller = card.controller
        let options = controller.widget.options
        let chosen = controller.chosen
        let form = controller.mode == .form
        for row in card.optionRows where options.indices.contains(row.id) {
            row.isSelected = chosen.contains(options[row.id].id)
            row.isEnabled = form && !controller.isSending
        }
    }
}

/// Карточка виджета слайда — вид карточки опроса (`PersonalizationStoryPollView`): матовая подложка,
/// вопрос, содержимое рендера, «Ответить заново» при `allow_reanswer` и ошибка отправки. Касание,
/// начатое на карточке, слайду не достаётся; пока карточку трогают и пока ответ уходит, слайд стоит
/// (`StoryWidgetController.onHold`).
final class PersonalizationStoryWidgetView: UIView, StoryAppearancePending {

    let controller: StoryWidgetController
    let renderer: StoryWidgetRenderer
    /// Палец лёг на карточку.
    var onPress: (() -> Void)?
    var isAppearancePending = false

    let backdrop = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialLight))
    let scroll = UIScrollView()
    let stack = UIStackView()
    let press = UILongPressGestureRecognizer()
    /// Строки вариантов (рендер голосования); id строки — индекс варианта.
    var optionRows: [PollOptionRow] = []
    private(set) var questionLabel: UILabel?
    private(set) var reanswerLink: PollLink?
    private(set) var errorLabel: UILabel?

    init(controller: StoryWidgetController, renderer: StoryWidgetRenderer) {
        self.controller = controller
        self.renderer = renderer
        super.init(frame: .zero)
        setup()
        controller.onChange = { [weak self] change in
            switch change {
            case .rebuild: self?.rebuild()
            case .update: self?.update()
            }
        }
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setup() {
        overrideUserInterfaceStyle = .light
        backgroundColor = .clear
        layer.cornerRadius = Style.cardRadius
        layer.borderWidth = Style.cardBorderWidth
        layer.borderColor = Style.cardBorder.cgColor
        accessibilityIdentifier = "story-widget-\(controller.widget.type)"

        backdrop.isUserInteractionEnabled = false
        backdrop.clipsToBounds = true
        backdrop.layer.cornerRadius = Style.cardRadius
        backdrop.contentView.backgroundColor = Style.tint
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backdrop)

        scroll.clipsToBounds = true
        scroll.layer.cornerRadius = Style.cardRadius
        scroll.alwaysBounceVertical = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        stack.axis = .vertical
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        let content = scroll.contentLayoutGuide
        // Высота по содержимому сильнее положения по рамке (600), слабее сжатия текстов (750):
        // не влезает ниже — карточка поднимается, не влезает совсем — прокручивается.
        let fit = heightAnchor.constraint(equalTo: stack.heightAnchor, constant: 2 * Style.padding)
        fit.priority = UILayoutPriority(700)
        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: Style.padding),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Style.padding),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Style.padding),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Style.padding),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -2 * Style.padding),
            fit
        ])

        press.minimumPressDuration = 0
        press.allowableMovement = .greatestFiniteMagnitude
        press.cancelsTouchesInView = false
        press.delaysTouchesEnded = false
        press.delegate = self
        press.addTarget(self, action: #selector(pressed(_:)))
        addGestureRecognizer(press)
    }

    /// На экране — карточка живая; ушла — ни перерисовки, ни удержания.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            controller.attach()
        } else {
            controller.detach()
        }
    }

    @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            controller.isPressed = true
            onPress?()
        case .ended, .cancelled, .failed:
            controller.isPressed = false
        default:
            break
        }
    }

    // MARK: - Содержимое

    /// Вопрос, содержимое рендера, «Ответить заново», ошибка.
    func rebuild() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        optionRows = []
        questionLabel = nil
        reanswerLink = nil
        let answered = controller.mode == .answered
        if let question = controller.widget.question {
            let label = PersonalizationStoryPollView.label(question, font: Style.questionFont, color: Style.text, lineHeight: Style.questionLineHeight)
            add(label)
            questionLabel = label
        }
        renderer.build(in: self, answered: answered)
        if answered, controller.widget.allowReanswer {
            let link = PollLink(title: controller.texts.reanswer)
            link.addAction(UIAction { [weak self] _ in self?.controller.reanswer() }, for: .touchUpInside)
            let row = UIStackView(arrangedSubviews: [link])
            row.axis = .vertical
            row.alignment = .leading
            add(row, gap: Style.fieldGap)
            reanswerLink = link
        }
        let error = PersonalizationStoryPollView.label(controller.texts.error, font: Style.errorFont, color: Style.error)
        error.isHidden = true
        add(error, gap: Style.fieldGap)
        errorLabel = error
        update()
    }

    func update() {
        if !isAppearancePending { alpha = controller.isSending ? Style.sendingAlpha : 1 }
        renderer.update(self)
        reanswerLink?.isEnabled = !controller.isSending
        if let errorLabel {
            let show = controller.showsError
            if show, errorLabel.isHidden { UIAccessibility.post(notification: .announcement, argument: controller.texts.error) }
            errorLabel.isHidden = !show
        }
    }

    /// Следующий блок карточки: `gap` — зазор от предыдущего, по умолчанию 16.
    func add(_ view: UIView, gap: CGFloat? = nil) {
        if let last = stack.arrangedSubviews.last {
            stack.setCustomSpacing(gap ?? Style.blockGap, after: last)
        }
        stack.addArrangedSubview(view)
    }
}

extension PersonalizationStoryWidgetView: UIGestureRecognizerDelegate {

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        other.view?.isDescendant(of: self) ?? false
    }

    /// Жесты снаружи (тап и удержание слайда, листание, свайп закрытия) ждут провала нажатия
    /// карточки, а оно срабатывает сразу.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === press, let view = other.view, !view.isDescendant(of: self) else { return false }
        return other is UIPanGestureRecognizer || other is UITapGestureRecognizer || other is UILongPressGestureRecognizer
    }
}
