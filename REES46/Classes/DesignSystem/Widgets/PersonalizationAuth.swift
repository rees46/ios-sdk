import UIKit

/// Форма регистрации, как её заполнил покупатель (`PersonalizationRegistrationScreen`). Значения
/// без пробелов по краям; пустой e-mail — `nil`. Согласие на обработку данных в форме не хранится: без
/// него форму не отправить.
public struct PersonalizationRegistrationForm: Equatable, Sendable {
    public var name: String
    public var phone: String
    public var email: String?
    /// Согласие на новости и предложения.
    public var newsletter: Bool

    public init(name: String, phone: String, email: String? = nil, newsletter: Bool = false) {
        self.name = name
        self.phone = phone
        self.email = email
        self.newsletter = newsletter
    }
}

/// Зачем экран просит код: вход или регистрация. Форма регистрации приходит в `checkCode` отдельно.
public enum PersonalizationAuthPurpose: Equatable, Sendable {
    case login
    case registration
}

/// Ответ хоста на `sendCode` и `checkCode`.
public enum PersonalizationAuthResult: Equatable, Sendable {
    case ok
    /// Код неверный: ошибка поля кода. Ответ `sendCode` `wrongCode` экран считает ошибкой (`error(nil)`).
    case wrongCode
    /// Не вышло; сообщение для покупателя или `nil` — текст экрана по умолчанию.
    case error(String?)
}

/// Источник кодов SMS у экранов входа и регистрации кита — сервер хоста.
///
/// Экраны сами кодов не шлют и не проверяют: OTP лояльности требует секрет магазина, а экраны его не
/// держат. Хост отправляет SMS и проверяет код своим сервером, сохраняет вход и профиль — тоже он.
/// Приложению без своего бэкенда — готовый источник на OTP лояльности `PersonalizationLoyaltyAuthSource`,
/// которому хост сам передаёт секрет (и с ним риск: секрет из сборки можно извлечь).
///
/// Методы асинхронные; ответ, пришедший после ухода с экрана или с шага, экран не берёт. Экран держит
/// источник сильной ссылкой.
public protocol PersonalizationAuthSource {

    /// Отправить код на `phone` — номер, как его ввёл покупатель (без пробелов по краям). Так же —
    /// повтор кода с шага кода.
    func sendCode(phone: String, purpose: PersonalizationAuthPurpose) async -> PersonalizationAuthResult

    /// Проверить код, набранный целиком. `form` — форма регистрации (`purpose` `.registration`), у входа
    /// `nil`: хост может завести покупателя до ответа `ok`, а экран скажет «You are registered» уже после.
    func checkCode(phone: String, code: String, purpose: PersonalizationAuthPurpose, form: PersonalizationRegistrationForm?) async -> PersonalizationAuthResult
}

// MARK: - Общее экранов входа и регистрации

/// Тексты и проверки, общие для экранов входа и регистрации.
enum AuthScreenParts {

    static let defaultPhoneLabelText = "Phone"
    static let defaultEmptyPhoneText = "Enter your phone number"
    static let defaultConfirmText = "Confirm"
    static let defaultResendText = "Send the code again"
    static let defaultWrongCodeText = PersonalizationCodeField.defaultErrorText
    static let defaultErrorText = "Something went wrong. Try again."

    static func resendTimerText(_ seconds: Int) -> String {
        "Resend code in \(seconds) s"
    }

    static func codeSentText(_ phone: String) -> String {
        "We sent an SMS with a confirmation code to \(phone)"
    }

    /// Пауза перед повторной отправкой кода, секунды.
    static let resendDelay = 30

    /// Без пробелов и переводов строки по краям.
    static func trimmed(_ text: String?) -> String {
        (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Ошибка телефона: пустой — `emptyText`, иначе — проверка хоста (пустой её ответ — ошибки нет).
    static func phoneError(_ phone: String, empty emptyText: String, validate: ((String) -> String?)?) -> String? {
        if phone.isEmpty { return emptyText }
        guard let error = validate?(phone), !error.isEmpty else { return nil }
        return error
    }

    /// Сколько клавиатура (`end` — её рамка из уведомления, в координатах экрана) закрывает `view` снизу.
    /// Пустая рамка (UIKit шлёт её, например, для плавающей панели сокращений) и плавающая клавиатура
    /// iPad, что кончается выше низа экрана, — не закрывают ничего.
    static func keyboardOverlap(_ end: CGRect, over view: UIView, in window: UIWindow) -> CGFloat {
        let keyboard = window.convert(end, from: nil)
        let frame = view.convert(view.bounds, to: window)
        guard !keyboard.isEmpty, keyboard.maxY >= frame.maxY else { return 0 }
        return max(0, frame.maxY - keyboard.minY)
    }

    /// Простой e-mail: `x@y.z` без пробелов.
    static func isEmail(_ text: String) -> Bool {
        text.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil
    }

    /// Ошибка поля: Danger и сообщение; без ошибки — ничего.
    static func show(_ error: String?, in field: PersonalizationInputField) {
        field.danger = error != nil
        field.message = error
    }
}

/// Часы шага кода: время и тик раз в секунду. Тесты подставляют свои.
final class AuthClock {

    var now: () -> Date = { Date() }

    /// Тик раз в секунду на главном потоке; вернувшееся замыкание его останавливает.
    var everySecond: (@escaping () -> Void) -> () -> Void = { tick in
        let timer = Timer(timeInterval: 1, repeats: true) { _ in tick() }
        RunLoop.main.add(timer, forMode: .common)
        return { timer.invalidate() }
    }
}

/// Код экрана для попапов v3 у экранов входа и регистрации: показ — по `KitScreenShows`, инстанс —
/// по `shopId` или явный, ищется только при непустом коде экрана; без инстанса ничего не сообщается.
final class AuthScreenReporter {

    let shows = KitScreenShows()
    var shopId: String?
    private(set) var sdk: PersonalizationSDK?
    var screenName: String?
    var reportScreen: (PersonalizationSDK, String) -> Void = { sdk, name in sdk.popups.screenOpened(name) }

    /// Имя экрана в логе.
    private let logName: String
    private weak var view: UIView?
    private var instanceHandle: Cancellable?

    init(view: UIView, logName: String, screenName: String, shopId: String?) {
        self.view = view
        self.logName = logName
        self.screenName = screenName
        self.shopId = shopId
    }

    deinit {
        instanceHandle?.cancel()
    }

    var isShowing: Bool { view?.window != nil && !shows.isPending }

    /// Явный инстанс; на экране — это показ с кодом.
    func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
        if isShowing { report() }
    }

    /// Вид вошёл в окно: показ — сразу или по концу перехода.
    func entered(shown: @escaping () -> Void) {
        guard let view else { return }
        shows.entered(view) { [weak self] in
            shown()
            self?.shownWithInstance()
        }
    }

    func left() {
        shows.left()
        instanceHandle?.cancel()
        instanceHandle = nil
    }

    /// Код экрана поменялся на показанном экране без инстанса — его ищут.
    func screenNameChanged() {
        if sdk == nil, isShowing, instanceHandle == nil { resolve() }
    }

    private func shownWithInstance() {
        if sdk != nil {
            report()
        } else if instanceHandle == nil {
            resolve()
        }
    }

    private func resolve() {
        guard OrderScreenParts.reported(screenName) != nil else { return }
        do {
            attach(try Rees46.instance(for: shopId))
        } catch Rees46Error.ambiguousShop(let shops) {
            SdkLogger.area(
                .ui, .warning,
                "\(logName): several shops are registered (\(shops.joined(separator: ", "))), pass shopId; the screen reports no screen code"
            )
        } catch {
            instanceHandle = Rees46.awaitInstance(for: shopId) { [weak self] resolved in
                MainThread.run { self?.attach(resolved) }
            }
        }
    }

    private func report() {
        guard let sdk, let name = OrderScreenParts.reported(screenName) else { return }
        reportScreen(sdk, name)
    }
}

/// Кнопка во всю ширину с лоадером: пока идёт запрос, подписи нет, кнопка выключена и держит высоту.
final class AuthSubmitButton: UIView {

    let button: PersonalizationButton
    let loader = PersonalizationLoader()

    var text: String? {
        didSet { apply() }
    }

    var isLoading = false {
        didSet { apply() }
    }

    /// Можно ли нажать, когда не идёт запрос.
    var isActive = true {
        didSet { apply() }
    }

    /// Кнопка LG 48 или MD 40.
    init(size: PersonalizationButton.Size = .lg) {
        button = PersonalizationButton(size: size, view: .primary)
        super.init(frame: .zero)
        loader.isUserInteractionEnabled = false
        for view in [button, loader] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            // Без подписи, пока идёт запрос, кнопка держит высоту своего размера.
            button.heightAnchor.constraint(equalToConstant: size == .lg ? 48 : 40),
            loader.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            loader.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])
        apply()
    }

    required init?(coder: NSCoder) { nil }

    private func apply() {
        button.isEnabled = isActive && !isLoading
        button.text = isLoading ? nil : text
        button.accessibilityLabel = text
        loader.isHidden = !isLoading
        if isLoading { loader.startAnimating() } else { loader.stopAnimating() }
    }
}

/// Тело экранов входа, регистрации и нового отзыва: заголовок страницы — первая строка прокрутки, под ним шаг, под
/// шагом — подпись хоста (`noteText`). Клавиатура не закрывает активное поле и кнопку шага: прокрутка
/// отступает на высоту клавиатуры и доводит их до видимой части. Тосты — у верхнего края: внизу
/// клавиатура.
final class AuthScreenBody: UIView {

    let title = PersonalizationPageTitle()
    let scroll = UIScrollView()
    /// Содержимое прокрутки: заголовок и шаги.
    let page = UIView()
    let toastHost = UIView()
    /// Подпись хоста под шагом: SM/Default 14/20 Text/Hint по центру, поля 16 по бокам и снизу; от шага —
    /// его нижнее поле 16.
    let noteLabel = UILabel()
    let noteRow = UIView()

    /// Подпись хоста под шагом; `nil` и пустая — без неё.
    var noteText: String? {
        didSet { layoutShownStep() }
    }

    /// Что держать над клавиатурой: активное поле и кнопку шага.
    var focusViews: () -> [UIView] = { [] }

    /// Прокручивается ли тело само; `false` — высота по содержимому, клавиатуру обслуживает хост.
    var isScrollEnabled = true {
        didSet { applyScrolling() }
    }

    /// Насколько клавиатура закрывает тело снизу.
    private(set) var keyboardOverlap: CGFloat = 0

    private let stepsBox = UIView()
    private var fitsContent: NSLayoutConstraint?
    private var fillsHeight: NSLayoutConstraint?
    private var steps: [UIView] = []
    private var stepBottom: [NSLayoutConstraint] = []
    /// Показанный шаг, растянут ли он и есть ли под ним подпись.
    private var shown: (step: UIView, fills: Bool, note: Bool)?

    init() {
        super.init(frame: .zero)
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16
        let titleRow = UIView()
        title.showBack = false
        title.translatesAutoresizingMaskIntoConstraints = false
        titleRow.addSubview(title)

        for view in [titleRow, stepsBox] {
            view.translatesAutoresizingMaskIntoConstraints = false
            page.addSubview(view)
        }
        page.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(page)
        scroll.keyboardDismissMode = .interactive
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        toastHost.isUserInteractionEnabled = false
        toastHost.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toastHost)

        noteLabel.numberOfLines = 0
        noteLabel.translatesAutoresizingMaskIntoConstraints = false
        noteRow.addSubview(noteLabel)
        noteRow.isHidden = true
        noteRow.translatesAutoresizingMaskIntoConstraints = false
        stepsBox.addSubview(noteRow)

        fitsContent = scroll.frameLayoutGuide.heightAnchor.constraint(equalTo: scroll.contentLayoutGuide.heightAnchor)
        // Страница не ниже видимой части: шаг «успех» стоит посередине.
        fillsHeight = page.heightAnchor.constraint(greaterThanOrEqualTo: scroll.safeAreaLayoutGuide.heightAnchor)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            toastHost.topAnchor.constraint(equalTo: scroll.topAnchor),
            toastHost.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            toastHost.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            toastHost.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            page.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            page.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            page.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),

            titleRow.topAnchor.constraint(equalTo: page.topAnchor),
            titleRow.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            titleRow.trailingAnchor.constraint(equalTo: page.trailingAnchor),
            title.topAnchor.constraint(equalTo: titleRow.topAnchor),
            title.bottomAnchor.constraint(equalTo: titleRow.bottomAnchor),
            title.leadingAnchor.constraint(equalTo: titleRow.leadingAnchor, constant: padding),
            title.trailingAnchor.constraint(equalTo: titleRow.trailingAnchor, constant: -padding),

            stepsBox.topAnchor.constraint(equalTo: titleRow.bottomAnchor),
            stepsBox.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            stepsBox.trailingAnchor.constraint(equalTo: page.trailingAnchor),
            stepsBox.bottomAnchor.constraint(equalTo: page.bottomAnchor),

            noteRow.leadingAnchor.constraint(equalTo: stepsBox.leadingAnchor),
            noteRow.trailingAnchor.constraint(equalTo: stepsBox.trailingAnchor),
            noteLabel.topAnchor.constraint(equalTo: noteRow.topAnchor),
            noteLabel.bottomAnchor.constraint(equalTo: noteRow.bottomAnchor, constant: -padding),
            noteLabel.leadingAnchor.constraint(equalTo: noteRow.leadingAnchor, constant: padding),
            noteLabel.trailingAnchor.constraint(equalTo: noteRow.trailingAnchor, constant: -padding)
        ])

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        center.addObserver(self, selector: #selector(editingBegan(_:)), name: UITextField.textDidBeginEditingNotification, object: nil)
        center.addObserver(self, selector: #selector(editingBegan(_:)), name: UITextView.textDidBeginEditingNotification, object: nil)
        applyScrolling()
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// Шаги экрана: виден один, он и задаёт высоту.
    func setSteps(_ views: [UIView]) {
        steps = views
        for view in views {
            view.translatesAutoresizingMaskIntoConstraints = false
            stepsBox.addSubview(view)
            NSLayoutConstraint.activate([
                view.topAnchor.constraint(equalTo: stepsBox.topAnchor),
                view.leadingAnchor.constraint(equalTo: stepsBox.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: stepsBox.trailingAnchor)
            ])
        }
    }

    /// Показать шаг, прочие скрыть; прокрутка — к началу. `fills` — шаг растягивается на остаток
    /// видимой высоты (успех посередине), иначе он своей высоты, сверху. `note` — есть ли под шагом
    /// подпись хоста.
    func show(_ step: UIView, fills: Bool = false, note: Bool = true) {
        for view in steps { view.isHidden = view !== step }
        shown = (step, fills, note)
        layoutShownStep()
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top), animated: false)
    }

    /// Подпись под показанным шагом, низ — по шагу или по подписи.
    private func layoutShownStep() {
        let text = noteText ?? ""
        noteLabel.attributedText = PersonalizationTypography.smDefault.attributed(text, color: PersonalizationColor.textHint, alignment: .center)
        guard let shown else { return }
        let hasNote = shown.note && !text.isEmpty
        noteRow.isHidden = !hasNote
        // Скрытые шаги в высоте не участвуют: низ держит только видимый — или подпись под ним.
        NSLayoutConstraint.deactivate(stepBottom)
        let last = hasNote ? noteRow : shown.step
        let bottom = last.bottomAnchor.constraint(equalTo: stepsBox.bottomAnchor)
        // Без растяжения — слабее всего: высоту шага задаёт его содержимое.
        bottom.priority = shown.fills ? .required : UILayoutPriority(1)
        stepBottom = [
            noteRow.topAnchor.constraint(equalTo: shown.step.bottomAnchor),
            last.bottomAnchor.constraint(lessThanOrEqualTo: stepsBox.bottomAnchor),
            bottom
        ]
        NSLayoutConstraint.activate(stepBottom)
    }

    func showToast(_ text: String) {
        _ = PersonalizationToast.show(text, in: toastHost, position: .top)
    }

    private func applyScrolling() {
        scroll.isScrollEnabled = isScrollEnabled
        scroll.alwaysBounceVertical = isScrollEnabled
        scroll.scrollsToTop = isScrollEnabled
        scroll.contentInsetAdjustmentBehavior = isScrollEnabled ? .automatic : .never
        fitsContent?.isActive = !isScrollEnabled
        fillsHeight?.isActive = isScrollEnabled
        if !isScrollEnabled { setKeyboardOverlap(0) }
    }

    // MARK: - Клавиатура

    @objc private func keyboardChanged(_ note: Notification) {
        guard isScrollEnabled, let window else { return }
        let hiding = note.name == UIResponder.keyboardWillHideNotification
        var overlap: CGFloat = 0
        if !hiding, let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
            overlap = AuthScreenParts.keyboardOverlap(end, over: self, in: window)
        }
        setKeyboardOverlap(overlap)
        revealFocus(animated: true)
    }

    @objc private func editingBegan(_ note: Notification) {
        guard isScrollEnabled, let field = note.object as? UIView, field.isDescendant(of: self) else { return }
        revealFocus(animated: true)
    }

    private func setKeyboardOverlap(_ overlap: CGFloat) {
        keyboardOverlap = overlap
        // Нижнюю безопасную зону прокрутка уже учла; клавиатура закрывает и её.
        let extra = max(0, overlap - (isScrollEnabled ? safeAreaInsets.bottom : 0))
        scroll.contentInset.bottom = extra
        scroll.verticalScrollIndicatorInsets.bottom = extra
    }

    /// Активное поле и кнопка шага — в видимой части, с полем 16; не помещаются вместе — только поле. Не
    /// помещается и многострочное поле — строка с кареткой: её и печатают.
    func revealFocus(animated: Bool) {
        guard isScrollEnabled, keyboardOverlap > 0 else { return }
        layoutIfNeeded()
        let views = focusViews().filter { !$0.isHidden && $0.window != nil }
        let rects = views.map { $0.convert($0.bounds, to: scroll) }
        guard let first = rects.first else { return }
        let insetTop = scroll.adjustedContentInset.top
        let insetBottom = scroll.adjustedContentInset.bottom
        let visible = scroll.bounds.height - insetTop - insetBottom
        let gap = PersonalizationSpacing.xl  // 16
        var target = rects.dropFirst().reduce(first) { $0.union($1) }
        if target.height + 2 * gap > visible { target = first }
        if target.height + 2 * gap > visible, let caret = caret(in: views[0]) { target = caret }
        var offset = scroll.contentOffset.y
        if target.maxY + gap > offset + insetTop + visible { offset = target.maxY + gap - insetTop - visible }
        if target.minY - gap < offset + insetTop { offset = target.minY - gap - insetTop }
        let lowest = max(-insetTop, scroll.contentSize.height + insetBottom - scroll.bounds.height)
        offset = min(max(offset, -insetTop), lowest)
        guard offset != scroll.contentOffset.y else { return }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: offset), animated: animated)
    }

    /// Каретка активного `UITextView` внутри `view`; у однострочных полей его нет — `nil`.
    private func caret(in view: UIView) -> CGRect? {
        guard let text = activeTextView(in: view), let end = text.selectedTextRange?.end else { return nil }
        var caret = text.caretRect(for: end)
        guard !caret.isNull, !caret.isInfinite else { return nil }
        // Набранное, до чего поле ещё не прокрутилось само, — у его края.
        caret.origin.y = max(text.bounds.minY, min(caret.minY, text.bounds.maxY - caret.height))
        return text.convert(caret, to: scroll)
    }

    private func activeTextView(in view: UIView) -> UITextView? {
        if let text = view as? UITextView, text.isFirstResponder { return text }
        return view.subviews.lazy.compactMap { self.activeTextView(in: $0) }.first
    }
}

/// Шаг «код» экранов входа и регистрации: иконка `check-rosette`, текст с номером, поле кода, кнопка
/// подтверждения и повтор отправки через 30 с.
///
/// Макет «PersonalAccount / Registration» (678:20330), «Code fill» (679:23558), «Code error»
/// (678:20547): поля 16; иконка 80 Semantic/Success по центру, 16 от верха; через 16 текст LG/Default
/// 18/28 Text/Secondary по центру; через 16 поле кода (ошибка — в 16 под ячейками); через 16
/// «Confirm» LG primary 48 во всю ширину; через 16 строка повтора высотой 28 по центру: отсчёт
/// LG/Default Text/Hint, после него — ссылка кита тем же LG/Default 18/28 цветом Brand/Primary темы:
/// на смене отсчёта ссылкой кегль и высота строки не меняются.
///
/// Набран весь код — проверка сразу, и код, который хост поставил в поле сам (`code`, `fill`), тоже:
/// поле экран слушает не через его `onChange` / `onComplete`, они остаются хосту. «Confirm» активна,
/// когда код набран. Пока идёт проверка, кнопка в загрузке, поле выключено, повтора нет. `wrongCode` —
/// ошибка поля; `error` — `onFailure` с сообщением и пустое поле; `ok` — `onChecked`, один раз: шаг
/// остановлен до нового `start` — поле, кнопка и ссылка выключены, отсчёт стоит, фокуса и клавиатуры
/// нет. Повтор зовёт `sendCode` и запускает отсчёт заново; пока он идёт, код не проверяется: новый код
/// стёр бы проверяемый.
/// `wrongCode` в ответ на повтор — ошибка без сообщения; ответ повтора, пришедший к проверке или
/// после `ok`, ничего на шаге не меняет.
///
/// Фокус и клавиатура — только у показанного экрана (`isScreenShown`, тот же признак, что у кода
/// экрана): ответ, пришедший к непоказанному, ставит фокус при показе (`screenShown()`).
///
/// Отсчёт — по часам (`Date`), не по тикам и не по времени работы системы: сон устройства и фон идут в
/// счёт. На возврате на экран и в приложение он сразу пересчитан, а не со следующим тиком.
final class AuthCodeStep: UIView {

    /// Высота строки повтора — из макета.
    static let resendRowHeight: CGFloat = 28

    let codeField: PersonalizationCodeField
    let icon = UIImageView()
    let messageLabel = UILabel()
    let confirm = AuthSubmitButton()
    let timerLabel = UILabel()
    let resendLink = PersonalizationLink()
    let clock = AuthClock()

    var source: PersonalizationAuthSource? {
        didSet { render() }
    }

    var confirmText: String = AuthScreenParts.defaultConfirmText {
        didSet { render() }
    }

    var resendText: String = AuthScreenParts.defaultResendText {
        didSet { render() }
    }

    var resendTimerText: (Int) -> String = AuthScreenParts.resendTimerText {
        didSet { render() }
    }

    var codeSentText: (String) -> String = AuthScreenParts.codeSentText {
        didSet { render() }
    }

    /// Показан ли экран: в окне и не посреди перехода, как для кода экрана.
    var isScreenShown: () -> Bool = { true }

    /// Код верный.
    var onChecked: (() -> Void)?
    /// Отправить или проверить не удалось: сообщение хоста или `nil`.
    var onFailure: ((String?) -> Void)?

    private(set) var phone: String?
    private(set) var shownPhone: String?
    private(set) var purpose: PersonalizationAuthPurpose = .login
    /// Форма регистрации для `checkCode`; у входа `nil`.
    private(set) var form: PersonalizationRegistrationForm?
    private(set) var isChecking = false
    private(set) var isResending = false
    /// Код принят: шаг больше ничего не шлёт.
    private(set) var isDone = false
    /// Когда можно отправить код ещё раз.
    private(set) var resendAt: Date?
    /// Шаг открыт: от `start` до `stop`. Закрытый код не проверяет, даже если поле заполнили.
    private(set) var isOpen = false

    private var seq = 0
    private var stopTicking: (() -> Void)?
    private let resendRow = UIView()
    /// Фокус полю нужен, но экран не показан: поставить при показе.
    private var focusOnShow = false

    init(codeField: PersonalizationCodeField) {
        self.codeField = codeField
        super.init(frame: .zero)
        let padding = PersonalizationSpacing.xl  // 16

        icon.image = PersonalizationIcons.checkRosette
        icon.tintColor = PersonalizationColor.semanticSuccess
        icon.contentMode = .scaleAspectFit
        icon.isAccessibilityElement = false
        let iconRow = UIView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconRow.addSubview(icon)

        messageLabel.numberOfLines = 0

        codeField.onDigitsChanged = { [weak self] in self?.digitsChanged() }
        resendLink.textStyle = PersonalizationTypography.lgDefault
        resendLink.textColor = { PersonalizationColor.brandPrimary }
        confirm.button.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        resendLink.addTarget(self, action: #selector(resendTapped), for: .touchUpInside)

        // Строка 28: отсчёт или ссылка, обе по центру. Длинный отсчёт хоста переносится и строку растит.
        timerLabel.numberOfLines = 0
        for view in [timerLabel, resendLink] {
            view.translatesAutoresizingMaskIntoConstraints = false
            resendRow.addSubview(view)
        }

        let stack = UIStackView(arrangedSubviews: [iconRow, messageLabel, codeField, confirm, resendRow])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = padding
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let rowHeight = resendRow.heightAnchor.constraint(equalToConstant: Self.resendRowHeight)
        rowHeight.priority = .defaultLow
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            icon.topAnchor.constraint(equalTo: iconRow.topAnchor),
            icon.bottomAnchor.constraint(equalTo: iconRow.bottomAnchor),
            icon.centerXAnchor.constraint(equalTo: iconRow.centerXAnchor),
            icon.widthAnchor.constraint(equalToConstant: 80),
            icon.heightAnchor.constraint(equalToConstant: 80),
            resendRow.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.resendRowHeight),
            rowHeight,
            timerLabel.centerYAnchor.constraint(equalTo: resendRow.centerYAnchor),
            timerLabel.leadingAnchor.constraint(equalTo: resendRow.leadingAnchor),
            timerLabel.trailingAnchor.constraint(equalTo: resendRow.trailingAnchor),
            resendLink.centerYAnchor.constraint(equalTo: resendRow.centerYAnchor),
            resendLink.centerXAnchor.constraint(equalTo: resendRow.centerXAnchor),
            resendLink.leadingAnchor.constraint(greaterThanOrEqualTo: resendRow.leadingAnchor),
            resendLink.trailingAnchor.constraint(lessThanOrEqualTo: resendRow.trailingAnchor)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(foreground), name: UIApplication.willEnterForegroundNotification, object: nil)
        // Высоту строки держит только видимый отсчёт; скрытый её не растит.
        timerFits = [
            timerLabel.topAnchor.constraint(greaterThanOrEqualTo: resendRow.topAnchor),
            timerLabel.bottomAnchor.constraint(lessThanOrEqualTo: resendRow.bottomAnchor)
        ]
        render()
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        stopTicking?()
        NotificationCenter.default.removeObserver(self)
    }

    /// Вернулись в приложение: отсчёт — сразу по часам; кончился, пока были в фоне, — тиков больше нет.
    @objc private func foreground() {
        guard window != nil else { return }
        tick()
    }

    private var timerFits: [NSLayoutConstraint] = []

    /// Код отправлен: шаг для `phone`, отсчёт с 30 с, поле пустое и в фокусе. `form` — форма
    /// регистрации для `checkCode`, у входа `nil`.
    func start(phone: String, shownPhone: String, purpose: PersonalizationAuthPurpose, form: PersonalizationRegistrationForm? = nil) {
        stop()
        self.phone = phone
        self.shownPhone = shownPhone
        self.purpose = purpose
        self.form = form
        isDone = false
        isOpen = true
        codeField.clear()
        codeField.isEnabled = true
        resendAt = clock.now().addingTimeInterval(TimeInterval(AuthScreenParts.resendDelay))
        startTicking()
        render()
        focusField()
    }

    /// Шаг закрыт: ответы, что ещё в пути, не нужны; отсчёт стоит.
    func stop() {
        seq += 1
        isOpen = false
        isChecking = false
        isResending = false
        focusOnShow = false
        stopTicking?()
        stopTicking = nil
        resendAt = nil
        render()
    }

    /// Ушли с экрана: ответы, что ещё в пути, не нужны, загрузки нет; отсчёт идёт по часам.
    func dropAnswers() {
        seq += 1
        isChecking = false
        isResending = false
        stopTicking?()
        stopTicking = nil
        render()
    }

    /// Секунд до повтора; 0 — можно повторить.
    var secondsLeft: Int {
        guard let resendAt else { return 0 }
        return max(0, Int(resendAt.timeIntervalSince(clock.now()).rounded(.up)))
    }

    /// Экран показан: фокус, отложенный, пока его не было видно, — в поле.
    func screenShown() {
        render()
        if focusOnShow { focusField() }
    }

    /// Фокус и клавиатура — у показанного экрана; у непоказанного — при показе.
    private func focusField() {
        guard isScreenShown() else {
            focusOnShow = true
            return
        }
        focusOnShow = false
        codeField.becomeFirstResponder()
    }

    private func startTicking() {
        guard stopTicking == nil, resendAt != nil, window != nil, !isDone else { return }
        stopTicking = clock.everySecond { [weak self] in self?.tick() }
    }

    private func tick() {
        render()
        if secondsLeft == 0 {
            stopTicking?()
            stopTicking = nil
        }
    }

    /// Ушёл с экрана — ответы в пути не нужны, загрузки нет, тиков нет; вернулся — отсчёт по часам.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            startTicking()
            render()
        } else {
            dropAnswers()
        }
    }

    func render() {
        let busy = isChecking || isResending
        messageLabel.attributedText = shownPhone.map {
            PersonalizationTypography.lgDefault.attributed(codeSentText($0), color: PersonalizationColor.textSecondary, alignment: .center)
        }
        confirm.text = confirmText
        confirm.isLoading = isChecking
        // Пока идёт повтор, код не проверяется: ответ повтора стёр бы его.
        confirm.isActive = source != nil && codeField.isComplete && !isDone && !isResending
        codeField.isEnabled = !isChecking && !isDone

        let left = secondsLeft
        let waiting = left > 0
        timerLabel.isHidden = !waiting
        resendLink.isHidden = waiting
        timerLabel.attributedText = PersonalizationTypography.lgDefault.attributed(
            resendTimerText(left), color: PersonalizationColor.textHint, alignment: .center
        )
        resendLink.text = resendText
        resendLink.isEnabled = source != nil && !busy && !isDone
        resendLink.alpha = resendLink.isEnabled ? 1 : PersonalizationOpacity.disabled
        // Для VoiceOver ссылка — кнопка с подписью.
        resendLink.isAccessibilityElement = true
        resendLink.accessibilityLabel = resendText
        resendLink.accessibilityTraits = resendLink.isEnabled ? .button : [.button, .notEnabled]
        if waiting { NSLayoutConstraint.activate(timerFits) } else { NSLayoutConstraint.deactivate(timerFits) }
    }

    @objc private func confirmTapped() {
        check()
    }

    /// Цифры поменялись — ввод покупателя или код хоста: ошибка снята, кнопка — по набранному, полный
    /// код — на проверку.
    private func digitsChanged() {
        if codeField.danger { codeField.danger = false }
        render()
        if codeField.isComplete { check() }
    }

    /// Код из SMS, прочитанный хостом, — как ввод. Закрытый шаг и выключенное поле его не берут.
    func fill(_ code: String) {
        guard isOpen else { return }
        codeField.fill(code)
    }

    /// Проверка набранного кода; вторая, пока идёт первая, не уходит, как и проверка во время повтора
    /// и после `ok`.
    func check() {
        guard isOpen, let source, let phone, codeField.isComplete, !isChecking, !isResending, !isDone else { return }
        let code = codeField.code
        let purpose = self.purpose
        let form = self.form
        isChecking = true
        render()
        let current = seq
        _Concurrency.Task { @MainActor [weak self] in
            let result = await source.checkCode(phone: phone, code: code, purpose: purpose, form: form)
            self?.checked(result, seq: current)
        }
    }

    private func checked(_ result: PersonalizationAuthResult, seq current: Int) {
        guard current == seq, isChecking else { return }
        isChecking = false
        switch result {
        case .ok:
            // Шаг остановлен: отсчёт стоит, фокуса и клавиатуры нет.
            isDone = true
            focusOnShow = false
            stopTicking?()
            stopTicking = nil
            codeField.resignFirstResponder()
            render()
            onChecked?()
        case .wrongCode:
            codeField.danger = true
            render()
            focusField()
        case .error(let message):
            codeField.clear()
            render()
            onFailure?(message)
            focusField()
        }
    }

    @objc private func resendTapped() {
        resend()
    }

    /// Новый код: `sendCode` и отсчёт заново; пока запрос идёт, второго нет.
    func resend() {
        guard let source, let phone, !isResending, !isChecking, !isDone, secondsLeft == 0 else { return }
        let purpose = self.purpose
        isResending = true
        render()
        let current = seq
        _Concurrency.Task { @MainActor [weak self] in
            let result = await source.sendCode(phone: phone, purpose: purpose)
            self?.resent(result, seq: current)
        }
    }

    private func resent(_ result: PersonalizationAuthResult, seq current: Int) {
        guard current == seq, isResending else { return }
        isResending = false
        // К проверке или к принятому коду ответ повтора опоздал: поле, ошибка, отсчёт и фокус — как есть.
        guard !isChecking, !isDone else { return render() }
        switch result {
        case .ok:
            codeField.clear()
            resendAt = clock.now().addingTimeInterval(TimeInterval(AuthScreenParts.resendDelay))
            startTicking()
            render()
            focusField()
        case .wrongCode:
            // Отправке неверного кода не бывает: это ошибка без сообщения.
            render()
            onFailure?(nil)
        case .error(let message):
            render()
            onFailure?(message)
        }
    }
}
