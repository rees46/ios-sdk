import UIKit

/// Вход по телефону и коду из SMS — подключаемый экран кита, сосед экранов кабинета. Паролей нет, как в
/// приложении лояльности: телефон, код, вход.
///
/// Макет: страница PersonalAccount, фреймы «Login / Form» (651:8250), «Login / Form fill» и шаг кода
/// «Registration» (678:20330), «Submit code», «Code error», «Code fill». Поля пароля и «Забыли пароль?»
/// из макета нет: вход только по коду. Заголовок страницы — первая строка прокрутки.
///
/// Шаги:
/// - **телефон** — заголовок `titleText` («Log in»), поле `phoneField` (LG, подпись `phoneLabelText`,
///   телефонная клавиатура), кнопка `getCodeText` («Get code») и ссылка `registerText` («Create an
///   account») — только с `onRegister`. Пустой телефон — Danger
///   «Enter your phone number»; непустой проверяет `validatePhone` хоста, если он есть (текст ошибки или
///   `nil`). Затем `source.sendCode(phone, .login)`; пока запрос идёт, кнопка в загрузке, поле и ссылка
///   на регистрацию выключены: ответ перевёл бы на шаг кода вход, накрытый регистрацией. «Done»
///   телефона (iPad, внешняя клавиатура) только убирает клавиатуру, код не шлёт;
/// - **код** — `check-rosette`, «We sent an SMS with a confirmation code to {phone}» (номер — как его
///   вернул `formatPhone` хоста, без него — как введён), поле кода `codeField`, «Confirm» и повтор через
///   30 с. Набран весь код — проверка сразу (`source.checkCode(phone, code, .login, nil)`). `ok` —
///   `onSignedIn(phone)`, один раз: шаг кода дальше заперт, экрана успеха у входа нет; `wrongCode` — ошибка поля; `error` — тост с
///   сообщением хоста (или `errorText`), `onError` и пустое поле. `wrongCode` в ответ на `sendCode` —
///   ошибка без сообщения.
///
/// Под шагом — подпись хоста `noteText` мелким текстом по центру (условия, подсказка); `nil` — без неё.
///
/// Стрелка «назад» на шаге кода возвращает к телефону; на шаге телефона она есть только с `onBack`.
/// Системный свайп «назад» — навигация хоста: кит его не перехватывает; вернуть шаг вместо закрытия
/// экрана хост может через `goBack()`. Жест «назад» VoiceOver (Z двумя пальцами) — тот же `goBack()`:
/// на шаге кода он возвращает к телефону, на шаге телефона уходит хосту.
///
/// Коды — только от хоста (`source`, `PersonalizationAuthSource`; готовый — `PersonalizationLoyaltyAuthSource`):
/// экран не держит секрет магазина и сам сервер не зовёт, вход и профиль не хранит. Без источника экран показывает поля, кнопка выключена,
/// а на каждый показ в лог уходит предупреждение. Ответ источника, пришедший после ухода с экрана или
/// с шага, не берётся.
///
/// Клавиатура не закрывает поле и кнопку шага: прокрутка отступает на её высоту. Фокус в поле кода (и
/// клавиатура) — только у показанного экрана; ответ, пришедший посреди перехода, ставит его по концу.
/// Ответ, пришедший после ухода из окна, экран не берёт вовсе.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)` (по умолчанию
/// `login`); `nil` — не сообщает. Инстанс — `shopId` или единственный зарегистрированный, явный — через
/// `attach(_:)`; без инстанса экран работает и ничего не сообщает. Показ посреди перехода — по его
/// завершении, отменённый свайп «назад» показом не считается.
public final class PersonalizationLoginScreen: UIView {

    /// Шаг экрана.
    public enum Step {
        case phone, code
    }

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "login"

    public static let defaultTitleText = "Log in"
    public static let defaultPhoneLabelText = AuthScreenParts.defaultPhoneLabelText
    public static let defaultGetCodeText = "Get code"
    public static let defaultRegisterText = "Create an account"
    public static let defaultEmptyPhoneText = AuthScreenParts.defaultEmptyPhoneText
    public static let defaultConfirmText = AuthScreenParts.defaultConfirmText
    public static let defaultResendText = AuthScreenParts.defaultResendText
    public static let defaultWrongCodeText = AuthScreenParts.defaultWrongCodeText
    public static let defaultErrorText = AuthScreenParts.defaultErrorText

    /// «Resend code in 29 s».
    public static func defaultResendTimerText(_ seconds: Int) -> String {
        AuthScreenParts.resendTimerText(seconds)
    }

    /// «We sent an SMS with a confirmation code to +7 …».
    public static func defaultCodeSentText(_ phone: String) -> String {
        AuthScreenParts.codeSentText(phone)
    }

    /// Заголовок страницы; стрелка — на шаге кода всегда, на шаге телефона — с `onBack`.
    public var title: PersonalizationPageTitle { body.title }

    /// Поле телефона. Подпись, сообщение и Danger ставит экран; плейсхолдер и прочее — хост.
    /// `onTextChange` поля занят экраном.
    public let phoneField = PersonalizationInputField(size: .lg, type: .input)

    /// Поле кода; длину (по умолчанию 6) и подпись VoiceOver задаёт хост. Его `onChange` и
    /// `onComplete` — хосту: экран слушает поле сам. Код, поставленный хостом (`code`), — то же, что
    /// ввод; код из SMS лучше подать через `fillCode(_:)`.
    public let codeField = PersonalizationCodeField()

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

    public var titleText: String? = PersonalizationLoginScreen.defaultTitleText {
        didSet { titleText = OrderScreenParts.text(titleText, or: Self.defaultTitleText); applyTexts() }
    }

    public var phoneLabelText: String? = PersonalizationLoginScreen.defaultPhoneLabelText {
        didSet { phoneLabelText = OrderScreenParts.text(phoneLabelText, or: Self.defaultPhoneLabelText); applyTexts() }
    }

    /// Подпись хоста мелким текстом по центру под шагом телефона и под шагом кода (условия,
    /// подсказка); `nil` и пустая — без неё.
    public var noteText: String? {
        didSet { body.noteText = noteText }
    }

    public var getCodeText: String? = PersonalizationLoginScreen.defaultGetCodeText {
        didSet { getCodeText = OrderScreenParts.text(getCodeText, or: Self.defaultGetCodeText); applyTexts() }
    }

    /// Ссылка на регистрацию; есть, только когда задан `onRegister`.
    public var registerText: String? = PersonalizationLoginScreen.defaultRegisterText {
        didSet { registerText = OrderScreenParts.text(registerText, or: Self.defaultRegisterText); applyTexts() }
    }

    /// Ошибка пустого телефона.
    public var emptyPhoneText: String? = PersonalizationLoginScreen.defaultEmptyPhoneText {
        didSet { emptyPhoneText = OrderScreenParts.text(emptyPhoneText, or: Self.defaultEmptyPhoneText) }
    }

    public var confirmText: String? = PersonalizationLoginScreen.defaultConfirmText {
        didSet { confirmText = OrderScreenParts.text(confirmText, or: Self.defaultConfirmText); applyTexts() }
    }

    /// Кнопка повтора, когда отсчёт кончился.
    public var resendText: String? = PersonalizationLoginScreen.defaultResendText {
        didSet { resendText = OrderScreenParts.text(resendText, or: Self.defaultResendText); applyTexts() }
    }

    /// Ошибка неверного кода под полем кода.
    public var wrongCodeText: String? = PersonalizationLoginScreen.defaultWrongCodeText {
        didSet { wrongCodeText = OrderScreenParts.text(wrongCodeText, or: Self.defaultWrongCodeText); applyTexts() }
    }

    /// Тост, когда хост не смог отправить или проверить код и не дал своего сообщения.
    public var errorText: String? = PersonalizationLoginScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText) }
    }

    /// Отсчёт до повтора: секунды → текст.
    public var resendTimerText: (Int) -> String = PersonalizationLoginScreen.defaultResendTimerText {
        didSet { codeStep.resendTimerText = resendTimerText }
    }

    /// Текст над полем кода: телефон (после `formatPhone`) → текст.
    public var codeSentText: (String) -> String = PersonalizationLoginScreen.defaultCodeSentText {
        didSet { codeStep.codeSentText = codeSentText }
    }

    // MARK: - Колбэки

    /// Стрелка на шаге телефона; `nil` — без стрелки там.
    public var onBack: (() -> Void)? {
        didSet { render() }
    }

    /// «Create an account»; `nil` — без ссылки.
    public var onRegister: (() -> Void)? {
        didSet { render() }
    }

    /// Код принят: телефон, как его ввёл покупатель.
    public var onSignedIn: ((String) -> Void)?

    /// Хост не смог отправить или проверить код: его сообщение или `nil`. Экран уже показал тост.
    public var onError: ((String?) -> Void)?

    // MARK: - Состояние

    public private(set) var step: Step = .phone

    /// Телефон, на который ушёл код; `nil` — ещё не уходил.
    public var phone: String? { codeStep.phone }

    /// Идёт ли отправка кода с шага телефона.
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

    /// Шаг назад: с кода — к телефону (`true`). На шаге телефона — `false`: экран закрывает хост.
    @discardableResult
    public func goBack() -> Bool {
        guard step == .code else { return false }
        codeStep.stop()
        codeField.resignFirstResponder()
        step = .phone
        body.show(phoneStep)
        render()
        return true
    }

    /// Код из SMS, который прочитал хост, — как ввод покупателя: цифры текста по ячейкам, полный код
    /// уходит на проверку. Только на шаге кода и пока поле включено; текст SMS годится — берутся цифры.
    public func fillCode(_ code: String) {
        guard step == .code else { return }
        codeStep.fill(code)
    }

    /// Жест «назад» VoiceOver: шаг назад, как `goBack()`; на шаге телефона — `false`, решает хост.
    public override func accessibilityPerformEscape() -> Bool {
        goBack()
    }

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана.
    public func attach(_ sdk: PersonalizationSDK) {
        reporter.attach(sdk)
    }

    // MARK: - Внутреннее; тесты подставляют своё

    let body = AuthScreenBody()
    lazy var codeStep = AuthCodeStep(codeField: codeField)
    let phoneStep = UIStackView()
    let getCode = AuthSubmitButton()
    let registerLink = PersonalizationLink()
    let registerRow = UIView()

    lazy var reporter = AuthScreenReporter(view: self, logName: "Login screen", screenName: Self.defaultScreenName, shopId: nil)

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void {
        get { reporter.reportScreen }
        set { reporter.reportScreen = newValue }
    }

    /// Тост экрана — у верхнего края.
    lazy var showToast: (String) -> Void = { [weak self] text in self?.body.showToast(text) }

    var shows: KitScreenShows { reporter.shows }

    private var seq = 0
    private var phoneError: String?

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

        phoneField.textField.keyboardType = .phonePad
        phoneField.textField.textContentType = .telephoneNumber
        phoneField.textField.returnKeyType = .done
        phoneField.textField.addTarget(self, action: #selector(phoneReturned), for: .editingDidEndOnExit)
        phoneField.onTextChange = { [weak self] _ in self?.phoneEdited() }

        getCode.button.addTarget(self, action: #selector(getCodeTapped), for: .touchUpInside)
        registerLink.addTarget(self, action: #selector(registerTapped), for: .touchUpInside)
        registerLink.translatesAutoresizingMaskIntoConstraints = false
        registerRow.addSubview(registerLink)
        NSLayoutConstraint.activate([
            registerLink.topAnchor.constraint(equalTo: registerRow.topAnchor),
            registerLink.bottomAnchor.constraint(equalTo: registerRow.bottomAnchor),
            registerLink.centerXAnchor.constraint(equalTo: registerRow.centerXAnchor),
            registerLink.leadingAnchor.constraint(greaterThanOrEqualTo: registerRow.leadingAnchor),
            registerLink.trailingAnchor.constraint(lessThanOrEqualTo: registerRow.trailingAnchor)
        ])

        // Поле — в поле 16; кнопка и ссылка — ниже ещё через 16 + 16, как в макете.
        phoneStep.axis = .vertical
        phoneStep.alignment = .fill
        phoneStep.spacing = padding
        phoneStep.isLayoutMarginsRelativeArrangement = true
        phoneStep.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        [phoneField, getCode, registerRow].forEach(phoneStep.addArrangedSubview)
        phoneStep.setCustomSpacing(2 * padding, after: phoneField)

        codeStep.isScreenShown = { [weak self] in self?.reporter.isShowing ?? false }
        codeStep.onChecked = { [weak self] in self?.signedIn() }
        codeStep.onFailure = { [weak self] message in self?.failed(message) }

        body.title.onBack = { [weak self] in self?.backTapped() }
        body.focusViews = { [weak self] in self?.focusViews ?? [] }
        body.setSteps([phoneStep, codeStep])
        body.translatesAutoresizingMaskIntoConstraints = false
        addSubview(body)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: topAnchor),
            body.bottomAnchor.constraint(equalTo: bottomAnchor),
            body.leadingAnchor.constraint(equalTo: leadingAnchor),
            body.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        applyTexts()
        applyPhoneMessage()
        body.show(phoneStep)
        render()
    }

    private func applyTexts() {
        body.title.text = titleText
        phoneField.label = phoneLabelText
        getCode.text = getCodeText
        registerLink.text = registerText
        codeStep.confirmText = confirmText ?? Self.defaultConfirmText
        codeStep.resendText = resendText ?? Self.defaultResendText
        codeField.errorText = wrongCodeText
    }

    private func applyPhoneMessage() {
        AuthScreenParts.show(phoneError, in: phoneField)
    }

    private func render() {
        body.title.showBack = step == .code || onBack != nil
        getCode.isLoading = isSending
        getCode.isActive = source != nil
        phoneField.isEnabled = !isSending
        registerRow.isHidden = onRegister == nil
        registerLink.isEnabled = !isSending
        registerLink.alpha = isSending ? PersonalizationOpacity.disabled : 1
        codeStep.render()
    }

    /// Что держать над клавиатурой: поле шага и его кнопку.
    private var focusViews: [UIView] {
        step == .phone ? [phoneField, getCode] : [codeField, codeStep.confirm]
    }

    // MARK: - Шаг телефона

    private func phoneEdited() {
        guard phoneError != nil else { return }
        phoneError = nil
        applyPhoneMessage()
    }

    @objc private func getCodeTapped() {
        sendCode()
    }

    @objc private func phoneReturned() {
        phoneField.textField.resignFirstResponder()
    }

    @objc private func registerTapped() {
        guard !isSending else { return }
        onRegister?()
    }

    private func backTapped() {
        if !goBack() { onBack?() }
    }

    /// «Get code»: проверка телефона, затем `sendCode`; пока запрос идёт, второго нет.
    func sendCode() {
        guard step == .phone, !isSending, let source else { return }
        let phone = AuthScreenParts.trimmed(phoneField.text)
        phoneError = AuthScreenParts.phoneError(phone, empty: emptyPhoneText ?? Self.defaultEmptyPhoneText, validate: validatePhone)
        applyPhoneMessage()
        guard phoneError == nil else { return }
        isSending = true
        render()
        let current = seq
        _Concurrency.Task { @MainActor [weak self] in
            let result = await source.sendCode(phone: phone, purpose: .login)
            self?.sent(result, phone: phone, seq: current)
        }
    }

    private func sent(_ result: PersonalizationAuthResult, phone: String, seq current: Int) {
        guard current == seq, isSending else { return }
        isSending = false
        switch result {
        case .ok:
            step = .code
            body.show(codeStep)
            codeStep.start(phone: phone, shownPhone: formatPhone?(phone) ?? phone, purpose: .login)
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

    // MARK: - Шаг кода

    private func signedIn() {
        guard let phone = codeStep.phone else { return }
        onSignedIn?(phone)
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
            SdkLogger.area(.ui, .warning, "Login screen: no source of codes, the button stays off", shopId: sdk?.shopId ?? shopId)
        }
        codeStep.screenShown()
    }
}
