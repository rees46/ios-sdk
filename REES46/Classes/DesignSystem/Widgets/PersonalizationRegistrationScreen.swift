import UIKit

/// Регистрация по телефону и коду из SMS — подключаемый экран кита, сосед экрана входа.
///
/// Макет: страница PersonalAccount, фреймы «Registration / Form» (651:8252), «Registration / Form error»
/// (665:15879), шаг кода «Registration» (678:20330) и «Registration / Success» (730:12511). Заголовок
/// страницы — первая строка прокрутки.
///
/// Шаги:
/// - **форма** — заголовок `titleText` («Sign up»), поля `nameField` «Name», `phoneField` «Phone»
///   (телефонная клавиатура) и `emailField` «E-mail» (LG, через 16), чекбоксы `consentCheckbox`
///   «I agree to the processing of personal data» (обязательный) и `newsletterCheckbox` «I want to receive
///   news and offers» и кнопка `signUpText` («Sign up»). Без согласия кнопка выключена. Проверка по
///   нажатию: пустое имя — «Enter your name»; пустой телефон — «Enter your phone number», непустой —
///   `validatePhone` хоста; e-mail необязателен, введённый — вида `x@y.z`, иначе «Enter a valid e-mail».
///   Ошибки — под полями (Danger и сообщение), как в «Form error»; правка поля снимает его ошибку.
///   Клавиша «Next» ведёт Name → Phone → E-mail, «Done» у E-mail только убирает клавиатуру: ниже ещё
///   согласие (у телефонной клавиатуры iPhone своей клавиши нет — «Next» телефона есть на iPad и у
///   внешней клавиатуры). Затем `source.sendCode(phone, .registration)`;
/// - **код** — как у экрана входа: `check-rosette`, текст с номером (`formatPhone`), `codeField`,
///   «Confirm», повтор через 30 с; `source.checkCode(phone, code, .registration, form)`;
/// - **успех** — состояние кита: `check-rosette` 80 Semantic/Success, `successText` («You are
///   registered») и кнопка `continueText` («Continue») → `onRegistered(form)`, один раз: второе
///   «Continue» и `goBack()` после него ничего не делают. В макете «Registration / Success»
///   (730:12511) только иконка; текст и кнопка — наши: без кнопки с шага не уйти.
///
/// Форма уходит хосту четвёртым параметром `checkCode`: хост может завести покупателя до ответа `ok`.
/// Тексты чекбоксов заменяемые; ссылок чекбокс кита не умеет — текст согласия простой. Под формой и
/// под шагом кода — подпись хоста `noteText` мелким текстом по центру; на успехе её нет.
///
/// Стрелка «назад» на шаге кода возвращает к форме (введённое остаётся); на форме она есть только с
/// `onBack`; на шаге успеха её нет — дальше «Continue». Системный свайп «назад» — навигация хоста: шаг
/// назад вместо закрытия экрана он делает через `goBack()`; на успехе `goBack()` — то же, что
/// «Continue»: покупатель уже зарегистрирован, и уход назад не должен его потерять. Жест «назад»
/// VoiceOver (Z двумя пальцами) — тот же `goBack()`.
///
/// Коды, проверка и сохранение покупателя — у хоста (`source`); экран секрета не держит, сервер сам не
/// зовёт и ничего не хранит. Без источника поля есть, кнопка выключена, а на каждый показ в лог уходит
/// предупреждение. Ответ, пришедший после ухода с экрана или с шага, не берётся. Тост ошибки хоста,
/// клавиатура и фокус только у показанного экрана, `screenName` (по умолчанию `registration`), инстанс и
/// показы — как у экрана входа.
public final class PersonalizationRegistrationScreen: UIView {

    /// Шаг экрана.
    public enum Step {
        case form, code, success
    }

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "registration"

    public static let defaultTitleText = "Sign up"
    public static let defaultNameLabelText = "Name"
    public static let defaultPhoneLabelText = AuthScreenParts.defaultPhoneLabelText
    public static let defaultEmailLabelText = "E-mail"
    public static let defaultConsentText = "I agree to the processing of personal data"
    public static let defaultNewsletterText = "I want to receive news and offers"
    public static let defaultSignUpText = "Sign up"
    public static let defaultEmptyNameText = "Enter your name"
    public static let defaultEmptyPhoneText = AuthScreenParts.defaultEmptyPhoneText
    public static let defaultInvalidEmailText = "Enter a valid e-mail"
    public static let defaultConfirmText = AuthScreenParts.defaultConfirmText
    public static let defaultResendText = AuthScreenParts.defaultResendText
    public static let defaultWrongCodeText = AuthScreenParts.defaultWrongCodeText
    public static let defaultErrorText = AuthScreenParts.defaultErrorText
    public static let defaultSuccessText = "You are registered"
    public static let defaultContinueText = "Continue"

    /// «Resend code in 29 s».
    public static func defaultResendTimerText(_ seconds: Int) -> String {
        AuthScreenParts.resendTimerText(seconds)
    }

    /// «We sent an SMS with a confirmation code to +7 …».
    public static func defaultCodeSentText(_ phone: String) -> String {
        AuthScreenParts.codeSentText(phone)
    }

    /// Заголовок страницы; стрелка — на шаге кода всегда, на форме — с `onBack`, на успехе — нет.
    public var title: PersonalizationPageTitle { body.title }

    /// Поля формы. Подпись, сообщение и Danger ставит экран; плейсхолдеры и прочее — хост.
    /// `onTextChange` полей занят экраном.
    public let nameField = PersonalizationInputField(size: .lg, type: .input)
    public let phoneField = PersonalizationInputField(size: .lg, type: .input)
    public let emailField = PersonalizationInputField(size: .lg, type: .input)

    /// Согласие на обработку данных — без него форму не отправить. Галочка, поставленная или снятая хостом
    /// (`checkState`), сразу включает или выключает «Sign up».
    public let consentCheckbox = PersonalizationCheckboxWithLabel()
    /// Согласие на новости и предложения — `newsletter` формы.
    public let newsletterCheckbox = PersonalizationCheckboxWithLabel()

    /// Поле кода; длину (по умолчанию 6) и подпись VoiceOver задаёт хост. Его `onChange` и
    /// `onComplete` — хосту: экран слушает поле сам. Код, поставленный хостом (`code`), — то же, что
    /// ввод; код из SMS лучше подать через `fillCode(_:)`.
    public let codeField = PersonalizationCodeField()

    /// Шаг успеха: иконка `check-rosette` Semantic/Success, текст и «Continue».
    public let successState = PersonalizationState(icon: PersonalizationIcons.checkRosette, theme: .success)

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String? {
        get { reporter.shopId }
        set { reporter.shopId = newValue }
    }

    /// Инстанс SDK — явный или найденный по `shopId`; нужен только для кода экрана.
    public var sdk: PersonalizationSDK? { reporter.sdk }

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? {
        get { reporter.screenName }
        set {
            reporter.screenName = newValue
            reporter.screenNameChanged()
        }
    }

    // MARK: - Хост

    /// Источник кодов; `nil` — кнопка выключена.
    public var source: PersonalizationAuthSource? {
        didSet {
            codeStep.source = source
            render()
        }
    }

    /// Проверка непустого телефона: текст ошибки или `nil`. Пустой телефон экран проверяет сам.
    public var validatePhone: ((String) -> String?)?

    /// Телефон для текста шага кода; `nil` — как введён.
    public var formatPhone: ((String) -> String)?

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    public var titleText: String? = PersonalizationRegistrationScreen.defaultTitleText {
        didSet { titleText = OrderScreenParts.text(titleText, or: Self.defaultTitleText); applyTexts() }
    }

    public var nameLabelText: String? = PersonalizationRegistrationScreen.defaultNameLabelText {
        didSet { nameLabelText = OrderScreenParts.text(nameLabelText, or: Self.defaultNameLabelText); applyTexts() }
    }

    public var phoneLabelText: String? = PersonalizationRegistrationScreen.defaultPhoneLabelText {
        didSet { phoneLabelText = OrderScreenParts.text(phoneLabelText, or: Self.defaultPhoneLabelText); applyTexts() }
    }

    public var emailLabelText: String? = PersonalizationRegistrationScreen.defaultEmailLabelText {
        didSet { emailLabelText = OrderScreenParts.text(emailLabelText, or: Self.defaultEmailLabelText); applyTexts() }
    }

    /// Подпись хоста мелким текстом по центру под формой и под шагом кода (условия, подсказка); на
    /// успехе её нет. `nil` и пустая — без неё.
    public var noteText: String? {
        didSet { body.noteText = noteText }
    }

    public var consentText: String? = PersonalizationRegistrationScreen.defaultConsentText {
        didSet { consentText = OrderScreenParts.text(consentText, or: Self.defaultConsentText); applyTexts() }
    }

    public var newsletterText: String? = PersonalizationRegistrationScreen.defaultNewsletterText {
        didSet { newsletterText = OrderScreenParts.text(newsletterText, or: Self.defaultNewsletterText); applyTexts() }
    }

    public var signUpText: String? = PersonalizationRegistrationScreen.defaultSignUpText {
        didSet { signUpText = OrderScreenParts.text(signUpText, or: Self.defaultSignUpText); applyTexts() }
    }

    public var emptyNameText: String? = PersonalizationRegistrationScreen.defaultEmptyNameText {
        didSet { emptyNameText = OrderScreenParts.text(emptyNameText, or: Self.defaultEmptyNameText) }
    }

    public var emptyPhoneText: String? = PersonalizationRegistrationScreen.defaultEmptyPhoneText {
        didSet { emptyPhoneText = OrderScreenParts.text(emptyPhoneText, or: Self.defaultEmptyPhoneText) }
    }

    public var invalidEmailText: String? = PersonalizationRegistrationScreen.defaultInvalidEmailText {
        didSet { invalidEmailText = OrderScreenParts.text(invalidEmailText, or: Self.defaultInvalidEmailText) }
    }

    public var confirmText: String? = PersonalizationRegistrationScreen.defaultConfirmText {
        didSet { confirmText = OrderScreenParts.text(confirmText, or: Self.defaultConfirmText); applyTexts() }
    }

    public var resendText: String? = PersonalizationRegistrationScreen.defaultResendText {
        didSet { resendText = OrderScreenParts.text(resendText, or: Self.defaultResendText); applyTexts() }
    }

    public var wrongCodeText: String? = PersonalizationRegistrationScreen.defaultWrongCodeText {
        didSet { wrongCodeText = OrderScreenParts.text(wrongCodeText, or: Self.defaultWrongCodeText); applyTexts() }
    }

    /// Тост, когда хост не смог отправить или проверить код и не дал своего сообщения.
    public var errorText: String? = PersonalizationRegistrationScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText) }
    }

    public var successText: String? = PersonalizationRegistrationScreen.defaultSuccessText {
        didSet { successText = OrderScreenParts.text(successText, or: Self.defaultSuccessText); applyTexts() }
    }

    public var continueText: String? = PersonalizationRegistrationScreen.defaultContinueText {
        didSet { continueText = OrderScreenParts.text(continueText, or: Self.defaultContinueText); applyTexts() }
    }

    /// Отсчёт до повтора: секунды → текст.
    public var resendTimerText: (Int) -> String = PersonalizationRegistrationScreen.defaultResendTimerText {
        didSet { codeStep.resendTimerText = resendTimerText }
    }

    /// Текст над полем кода: телефон (после `formatPhone`) → текст.
    public var codeSentText: (String) -> String = PersonalizationRegistrationScreen.defaultCodeSentText {
        didSet { codeStep.codeSentText = codeSentText }
    }

    // MARK: - Колбэки

    /// Стрелка на форме; `nil` — без стрелки там.
    public var onBack: (() -> Void)? {
        didSet { render() }
    }

    /// «Continue» на шаге успеха: форма, с которой покупатель зарегистрировался. Один раз на регистрацию.
    public var onRegistered: ((PersonalizationRegistrationForm) -> Void)?

    /// Хост не смог отправить или проверить код: его сообщение или `nil`. Экран уже показал тост.
    public var onError: ((String?) -> Void)?

    // MARK: - Состояние

    public private(set) var step: Step = .form

    /// Форма, с которой ушёл код; `nil` — ещё не уходил.
    public private(set) var form: PersonalizationRegistrationForm?

    /// Идёт ли отправка кода с формы.
    public private(set) var isSending = false

    /// Идёт ли проверка кода.
    public var isChecking: Bool { codeStep.isChecking }

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота по
    /// содержимому, клавиатуру и безопасную зону обслуживает внешняя.
    public var isScrollEnabled: Bool {
        get { body.isScrollEnabled }
        set { body.isScrollEnabled = newValue }
    }

    /// Шаг назад: с кода — к форме (`true`); на успехе — то же, что «Continue»: `onRegistered(form)` и
    /// `true`, без `onRegistered` — `false`, после «Continue» — `true` без второго вызова. На форме —
    /// `false`: уходить с экрана решает хост.
    @discardableResult
    public func goBack() -> Bool {
        if step == .success { return continueRegistered() }
        guard step == .code else { return false }
        codeStep.stop()
        codeField.resignFirstResponder()
        step = .form
        body.show(formStep)
        render()
        return true
    }

    /// Код из SMS, который прочитал хост, — как ввод покупателя: цифры текста по ячейкам, полный код
    /// уходит на проверку. Только на шаге кода и пока поле включено; текст SMS годится — берутся цифры.
    public func fillCode(_ code: String) {
        guard step == .code else { return }
        codeStep.fill(code)
    }

    /// Жест «назад» VoiceOver: как `goBack()` — с кода к форме, на успехе «Continue»; на форме —
    /// `false`, решает хост.
    public override func accessibilityPerformEscape() -> Bool {
        goBack()
    }

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана.
    public func attach(_ sdk: PersonalizationSDK) {
        reporter.attach(sdk)
    }

    // MARK: - Внутреннее; тесты подставляют своё

    /// Поле формы с ошибкой.
    enum Field: CaseIterable {
        case name, phone, email
    }

    let body = AuthScreenBody()
    lazy var codeStep = AuthCodeStep(codeField: codeField)
    let formStep = UIStackView()
    let signUp = AuthSubmitButton()

    lazy var reporter = AuthScreenReporter(view: self, logName: "Registration screen", screenName: Self.defaultScreenName, shopId: nil)

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void {
        get { reporter.reportScreen }
        set { reporter.reportScreen = newValue }
    }

    /// Тост экрана — у верхнего края.
    lazy var showToast: (String) -> Void = { [weak self] text in self?.body.showToast(text) }

    var shows: KitScreenShows { reporter.shows }

    /// Ошибки полей на экране.
    private(set) var errors: [Field: String] = [:]

    private var seq = 0
    /// «Continue» уже отдал форму: второй раз не отдаёт.
    private var handedOver = false

    public init(shopId: String? = nil) {
        super.init(frame: .zero)
        reporter.shopId = shopId
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        nameField.textField.textContentType = .name
        nameField.textField.autocapitalizationType = .words
        nameField.textField.returnKeyType = .next
        phoneField.textField.keyboardType = .phonePad
        phoneField.textField.textContentType = .telephoneNumber
        phoneField.textField.returnKeyType = .next
        emailField.textField.keyboardType = .emailAddress
        emailField.textField.textContentType = .emailAddress
        emailField.textField.autocapitalizationType = .none
        emailField.textField.autocorrectionType = .no
        emailField.textField.returnKeyType = .done
        nameField.textField.addTarget(self, action: #selector(nameReturned), for: .editingDidEndOnExit)
        phoneField.textField.addTarget(self, action: #selector(phoneReturned), for: .editingDidEndOnExit)
        emailField.textField.addTarget(self, action: #selector(emailReturned), for: .editingDidEndOnExit)
        nameField.onTextChange = { [weak self] _ in self?.edited(.name) }
        phoneField.onTextChange = { [weak self] _ in self?.edited(.phone) }
        emailField.onTextChange = { [weak self] _ in self?.edited(.email) }
        // Галочку ставит и покупатель, и хост кодом: «Sign up» следует за ней всегда.
        consentCheckbox.stateDidChange = { [weak self] in self?.render() }
        signUp.button.addTarget(self, action: #selector(signUpTapped), for: .touchUpInside)

        // Поля и чекбоксы через 16, кнопка — ниже ещё через 16 + 16, как в макете.
        formStep.axis = .vertical
        formStep.alignment = .fill
        formStep.spacing = padding
        formStep.isLayoutMarginsRelativeArrangement = true
        formStep.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        [nameField, phoneField, emailField, consentCheckbox, newsletterCheckbox, signUp].forEach(formStep.addArrangedSubview)
        formStep.setCustomSpacing(2 * padding, after: newsletterCheckbox)

        codeStep.isScreenShown = { [weak self] in self?.reporter.isShowing ?? false }
        codeStep.onChecked = { [weak self] in self?.registered() }
        codeStep.onFailure = { [weak self] message in self?.failed(message) }
        successState.iconTint = PersonalizationColor.semanticSuccess
        successState.onAction = { [weak self] in self?.continueTapped() }

        body.title.onBack = { [weak self] in self?.backTapped() }
        body.focusViews = { [weak self] in self?.focusViews ?? [] }
        body.setSteps([formStep, codeStep, successState])
        body.translatesAutoresizingMaskIntoConstraints = false
        addSubview(body)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: topAnchor),
            body.bottomAnchor.constraint(equalTo: bottomAnchor),
            body.leadingAnchor.constraint(equalTo: leadingAnchor),
            body.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyTexts()
        applyErrors()
        body.show(formStep)
        render()
    }

    private func applyTexts() {
        body.title.text = titleText
        nameField.label = nameLabelText
        phoneField.label = phoneLabelText
        emailField.label = emailLabelText
        consentCheckbox.text = consentText
        newsletterCheckbox.text = newsletterText
        signUp.text = signUpText
        codeStep.confirmText = confirmText ?? Self.defaultConfirmText
        codeStep.resendText = resendText ?? Self.defaultResendText
        codeField.errorText = wrongCodeText
        successState.title = successText
        successState.actionText = continueText
    }

    private func applyErrors() {
        AuthScreenParts.show(errors[.name], in: nameField)
        AuthScreenParts.show(errors[.phone], in: phoneField)
        AuthScreenParts.show(errors[.email], in: emailField)
    }

    private func render() {
        body.title.showBack = step == .code || (step == .form && onBack != nil)
        signUp.isLoading = isSending
        signUp.isActive = source != nil && consentCheckbox.checkState == .checked
        for field in [nameField, phoneField, emailField] { field.isEnabled = !isSending }
        consentCheckbox.isEnabled = !isSending
        newsletterCheckbox.isEnabled = !isSending
        codeStep.render()
    }

    /// Что держать над клавиатурой: активное поле и кнопку шага.
    private var focusViews: [UIView] {
        switch step {
        case .form:
            let active = [nameField, phoneField, emailField].first { $0.textField.isFirstResponder } ?? nameField
            return [active, signUp]
        case .code:
            return [codeField, codeStep.confirm]
        case .success:
            return []
        }
    }

    // MARK: - Форма

    private func edited(_ field: Field) {
        guard errors[field] != nil else { return }
        errors[field] = nil
        applyErrors()
    }

    @objc private func nameReturned() {
        phoneField.textField.becomeFirstResponder()
    }

    @objc private func phoneReturned() {
        emailField.textField.becomeFirstResponder()
    }

    @objc private func emailReturned() {
        emailField.textField.resignFirstResponder()
    }

    @objc private func signUpTapped() {
        sendCode()
    }

    private func backTapped() {
        if !goBack() { onBack?() }
    }

    /// Ошибки формы по полям; пусто — форма годна.
    func validate() -> [Field: String] {
        var found: [Field: String] = [:]
        if AuthScreenParts.trimmed(nameField.text).isEmpty {
            found[.name] = emptyNameText ?? Self.defaultEmptyNameText
        }
        let phone = AuthScreenParts.trimmed(phoneField.text)
        found[.phone] = AuthScreenParts.phoneError(phone, empty: emptyPhoneText ?? Self.defaultEmptyPhoneText, validate: validatePhone)
        let email = AuthScreenParts.trimmed(emailField.text)
        if !email.isEmpty, !AuthScreenParts.isEmail(email) {
            found[.email] = invalidEmailText ?? Self.defaultInvalidEmailText
        }
        return found
    }

    /// Форма из полей; e-mail пустой — `nil`.
    var enteredForm: PersonalizationRegistrationForm {
        let email = AuthScreenParts.trimmed(emailField.text)
        return PersonalizationRegistrationForm(
            name: AuthScreenParts.trimmed(nameField.text),
            phone: AuthScreenParts.trimmed(phoneField.text),
            email: email.isEmpty ? nil : email,
            newsletter: newsletterCheckbox.checkState == .checked
        )
    }

    /// «Sign up»: проверка формы, затем `sendCode`; без согласия и пока запрос идёт — ничего.
    func sendCode() {
        guard step == .form, !isSending, let source, consentCheckbox.checkState == .checked else { return }
        errors = validate()
        applyErrors()
        guard errors.isEmpty else { return }
        let form = enteredForm
        isSending = true
        render()
        let current = seq
        _Concurrency.Task { @MainActor [weak self] in
            let result = await source.sendCode(phone: form.phone, purpose: .registration)
            self?.sent(result, form: form, seq: current)
        }
    }

    private func sent(_ result: PersonalizationAuthResult, form: PersonalizationRegistrationForm, seq current: Int) {
        guard current == seq, isSending else { return }
        isSending = false
        switch result {
        case .ok:
            self.form = form
            step = .code
            body.show(codeStep)
            codeStep.start(phone: form.phone, shownPhone: formatPhone?(form.phone) ?? form.phone, purpose: .registration, form: form)
            render()
        case .wrongCode:
            // Отправке неверного кода не бывает: это ошибка без сообщения.
            render()
            failed(nil)
        case .error(let message):
            render()
            failed(message)
        }
    }

    // MARK: - Код и успех

    private func registered() {
        codeField.resignFirstResponder()
        handedOver = false
        step = .success
        body.show(successState, fills: true, note: false)
        render()
    }

    private func continueTapped() {
        continueRegistered()
    }

    /// «Continue»: форма хосту, один раз. `false` — не успех или некому отдать.
    @discardableResult
    private func continueRegistered() -> Bool {
        guard step == .success, let form, let onRegistered else { return false }
        guard !handedOver else { return true }
        handedOver = true
        onRegistered(form)
        return true
    }

    private func failed(_ message: String?) {
        let text = (message ?? "").isEmpty ? (errorText ?? Self.defaultErrorText) : (message ?? "")
        showToast(text)
        onError?(message)
    }

    // MARK: - Показ

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            // Ответ, что ещё в пути, — уже не для этого показа.
            seq += 1
            if isSending {
                isSending = false
                render()
            }
            reporter.left()
            return
        }
        reporter.entered { [weak self] in self?.shown() }
    }

    private func shown() {
        if source == nil {
            SdkLogger.area(.ui, .warning, "Registration screen: no source of codes, the button stays off", shopId: sdk?.shopId ?? shopId)
        }
        codeStep.screenShown()
    }
}
