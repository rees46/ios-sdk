import UIKit

/// Персональные данные покупателя: что дал хост (`PersonalizationProfileEditScreen.profile`) или что
/// сохраняет покупатель (`PersonalizationProfileSource.save(form:)`). Значения без пробелов по краям;
/// пустая строка — значения нет: фамилия, телефон и e-mail необязательны.
public struct PersonalizationProfileForm: Equatable, Sendable {
    public var firstName: String
    public var lastName: String
    public var phone: String
    public var email: String

    public init(firstName: String = "", lastName: String = "", phone: String = "", email: String = "") {
        self.firstName = firstName
        self.lastName = lastName
        self.phone = phone
        self.email = email
    }
}

/// Ответ хоста на сохранение профиля.
public enum PersonalizationProfileSaveResult: Equatable, Sendable {
    case ok
    /// Не вышло; сообщение для покупателя или `nil` — текст экрана по умолчанию.
    case error(String?)
}

/// Сохранение профиля у экрана персональных данных — сервер хоста.
///
/// Имя и телефон покупателя API без секрета магазина не отдаёт и не принимает: данные экрану даёт
/// хост, и сохраняет их тоже он (свой сервер, профиль SDK, запись на устройстве). Метод асинхронный;
/// ответ, пришедший после ухода с экрана, экран не берёт. Экран держит источник сильной ссылкой.
public protocol PersonalizationProfileSource {

    /// Сохранить форму. Неизменённый телефон приходит таким, каким его дал хост, — не в виде
    /// `formatPhone`.
    func save(form: PersonalizationProfileForm) async -> PersonalizationProfileSaveResult
}

/// Персональные данные — подключаемый экран кита, сосед главной кабинета: её карандаш открывает его.
///
/// Макет: страница PersonalAccount, фрейм «PersonalAccount / Profile edit» (670:19919). Заголовок
/// страницы `titleText` («Personal info») со стрелкой — первая строка прокрутки; под ним поля 16 по бокам,
/// сверху и снизу, шаг 16: аватар LG 80 по центру, поля MD с подписью (68) — `firstNameField`
/// «First name», `lastNameField` «Last name», `phoneField` «Phone», `emailField` «E-mail» — и под
/// e-mail кнопка `confirmEmailButton` «Confirm e-mail» (secondary MD 40 во всю ширину). Внизу —
/// закреплённая панель 80 с «Save» (primary LG 48, поля 16). Поля пароля и «Изменить пароль» макета
/// нет: вход в ките — только по коду из SMS.
///
/// Данные — от хоста: `profile` (`PersonalizationProfileForm`) и признаки `phoneVerified`,
/// `emailVerified`. Новый `profile` — явное действие хоста: поля заменяются, правки покупателя и
/// ошибки сбрасываются. Телефон в поле — после
/// `formatPhone`. Инициалы аватара — по имени и фамилии в полях тем же правилом, что у карточки главной
/// (`PersonalizationAccountScreen.initials(of:)`); картинку хост кладёт в `avatar`.
///
/// Розетка `check-rosette-fill` Semantic/Success (галочка — вырез, сквозь него виден фон поля) в конце
/// телефона — когда `phoneVerified` и телефон не изменён; у e-mail — так же по `emailVerified`.
/// «Confirm e-mail» — только с `onConfirmEmail`, у непустого правильного e-mail, если он не подтверждён
/// или изменён: API подтверждения e-mail у REES46 нет, это действие хоста.
///
/// «Save» активна, когда что-то изменено и есть `source`. Нажатие — проверка: пустое имя — «Enter your
/// name»; непустой телефон — `validatePhone` хоста с тем телефоном, что уйдёт в `save` (неизменённый —
/// каким его дал хост, не после `formatPhone`; пустой допустим); непустой e-mail — вида `x@y.z`, иначе
/// «Enter a valid e-mail». Ошибки — под полями, правка поля снимает его ошибку; с ошибками ничего не
/// уходит, фокус — в первое поле с ошибкой, прокрутка доводит его до видимой части. Затем
/// `source.save(form:)`: пока идёт, кнопка в загрузке, поля и «Confirm e-mail» выключены и правок не
/// берут — и того, что клавиатура вписала, уходя с поля после нажатия (автоисправление), — второго
/// вызова нет. Тот же телефон в другом виде (после нормализации хоста равный исходному) — изменение:
/// проверяется и уходит как введён; сравнивает ли хост номера, решает хост. `ok` — тост `savedText`
/// («Changes saved»), сохранённое становится исходным (`profile`): «Save» снова выключена, признак
/// подтверждения остаётся у неизменённого значения и снимается у изменённого; затем `onSaved(form)`.
/// `error` — тост с сообщением хоста или `errorText`, поля — как ввёл покупатель, затем `onError`.
/// Ответ, пришедший после ухода с экрана, не берётся.
///
/// `phoneVerified` и `emailVerified` — только признаки: их смена меняет розетку и «Confirm e-mail», но
/// не поля, не правки покупателя, не ошибки и не исходное. Новый `profile` во время сохранения берётся
/// сразу: поля, исходное, розетки и ошибки — по нему; загрузка и выключенные поля — до ответа, второго
/// `save` нет. Ответ не теряется: `ok` — тост `savedText` и `onSaved(отправленная форма)`; исходным
/// становится отправленная форма, а если во время сохранения пришёл новый `profile` — он (хост обычно
/// обновляет своё хранилище до `ok`); признак, который хост задал во время сохранения, остаётся его:
/// экран его после `ok` не правит. `error` — тост ошибки и `onError`.
///
/// Клавиша «Next» ведёт First name → Last name → Phone → E-mail, «Done» у e-mail только убирает
/// клавиатуру (у телефонной клавиатуры iPhone своей клавиши нет — «Next» телефона есть на iPad и у
/// внешней клавиатуры). Клавиатура не закрывает ни активное поле, ни «Save»: панель встаёт над ней,
/// прокрутка доводит поле до видимой части — и когда оно растёт (ошибка под ним) или под e-mail
/// появляется «Confirm e-mail»; не помещаются — поле с ошибкой, иначе только строка ввода. Плавающая
/// клавиатура (iPad) и пустая рамка клавиатуры экран не сдвигают. Если над клавиатурой не остаётся
/// места на панель и одно поле, панель с «Save» прокручивается вместе с полями. У имени и фамилии
/// автоисправление выключено. Обработчики хоста — те, что заданы к ответу, не к нажатию. Тосты — у
/// верхнего края.
///
/// «Назад» — стрелка заголовка, только с `onBack`; о несохранённых правках экран не спрашивает (есть ли
/// они — `hasChanges`). Попапы v3: на каждый показ — `sdk.popups.screenOpened(screenName)`, по
/// умолчанию `profile`; инстанс и показы — как у экранов входа и регистрации.
public final class PersonalizationProfileEditScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "profile"

    public static let defaultTitleText = "Personal info"
    public static let defaultFirstNameLabelText = "First name"
    public static let defaultLastNameLabelText = "Last name"
    public static let defaultPhoneLabelText = AuthScreenParts.defaultPhoneLabelText
    public static let defaultEmailLabelText = PersonalizationRegistrationScreen.defaultEmailLabelText
    public static let defaultConfirmEmailText = "Confirm e-mail"
    public static let defaultSaveText = "Save"
    public static let defaultEmptyFirstNameText = PersonalizationRegistrationScreen.defaultEmptyNameText
    public static let defaultInvalidEmailText = PersonalizationRegistrationScreen.defaultInvalidEmailText
    public static let defaultSavedText = "Changes saved"
    public static let defaultErrorText = "Could not save the changes. Try again."
    /// Подпись розетки «подтверждено» для VoiceOver.
    public static let defaultVerifiedLabel = "Verified"

    /// Заголовок страницы; стрелка — только с `onBack`.
    public let title = PersonalizationPageTitle()

    /// Аватар LG с инициалами имени и фамилии; картинку хост кладёт сюда (`image`, `imageLoader`).
    public let avatar = PersonalizationAvatar(size: .lg)

    /// Поля. Подпись, сообщение, Danger, розетку и выключение ставит экран; плейсхолдеры и прочее —
    /// хост. `onTextChange` полей занят экраном.
    public let firstNameField = PersonalizationInputField(size: .md, type: .input)
    public let lastNameField = PersonalizationInputField(size: .md, type: .input)
    public let phoneField = PersonalizationInputField(size: .md, type: .input)
    public let emailField = PersonalizationInputField(size: .md, type: .input)

    /// «Confirm e-mail» под e-mail; видимость и выключение ставит экран.
    public let confirmEmailButton = PersonalizationButton(size: .md, view: .secondary)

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

    // MARK: - Данные хоста

    /// Исходные данные. Новые заменяют поля и сбрасывают правки покупателя и ошибки; во время сохранения
    /// ответ всё равно придёт (тост, `onSaved`/`onError`), но исходными останутся эти данные. После `ok`
    /// без них — сохранённая форма. Значения хранятся без пробелов по краям.
    public var profile: PersonalizationProfileForm {
        get { initial }
        set { reset(to: newValue) }
    }

    /// Телефон из `profile` подтверждён: розетка — пока он не изменён. После сохранения изменённого
    /// телефона экран снимает признак сам.
    public var phoneVerified = false {
        didSet {
            if isSaving { phoneFlagSetDuringSave = true }
            render()
        }
    }

    /// E-mail из `profile` подтверждён: розетка — пока он не изменён, «Confirm e-mail» не нужна. После
    /// сохранения изменённого e-mail экран снимает признак сам.
    public var emailVerified = false {
        didSet {
            if isSaving { emailFlagSetDuringSave = true }
            render()
        }
    }

    /// Сохранение; `nil` — «Save» выключена.
    public var source: PersonalizationProfileSource? {
        didSet { render() }
    }

    /// Проверка непустого телефона: текст ошибки или `nil`. Пустой телефон допустим.
    public var validatePhone: ((String) -> String?)?

    /// Телефон `profile` для поля; `nil` — как дал хост. Неизменённый телефон уходит в форме таким,
    /// каким его дал хост.
    public var formatPhone: ((String) -> String)? {
        didSet {
            // Поле, которое покупатель не трогал, показывает исходный телефон в новом виде.
            let shownBefore = Self.shown(initial.phone, oldValue)
            let typed = AuthScreenParts.trimmed(phoneField.text)
            if typed == shownBefore || typed == initial.phone {
                phoneField.text = shownInitialPhone
                if isSaving { savingTexts[.phone] = phoneField.text ?? "" }
                render()
            }
        }
    }

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    public var titleText: String? = PersonalizationProfileEditScreen.defaultTitleText {
        didSet { titleText = OrderScreenParts.text(titleText, or: Self.defaultTitleText); applyTexts() }
    }

    public var firstNameLabelText: String? = PersonalizationProfileEditScreen.defaultFirstNameLabelText {
        didSet { firstNameLabelText = OrderScreenParts.text(firstNameLabelText, or: Self.defaultFirstNameLabelText); applyTexts() }
    }

    public var lastNameLabelText: String? = PersonalizationProfileEditScreen.defaultLastNameLabelText {
        didSet { lastNameLabelText = OrderScreenParts.text(lastNameLabelText, or: Self.defaultLastNameLabelText); applyTexts() }
    }

    public var phoneLabelText: String? = PersonalizationProfileEditScreen.defaultPhoneLabelText {
        didSet { phoneLabelText = OrderScreenParts.text(phoneLabelText, or: Self.defaultPhoneLabelText); applyTexts() }
    }

    public var emailLabelText: String? = PersonalizationProfileEditScreen.defaultEmailLabelText {
        didSet { emailLabelText = OrderScreenParts.text(emailLabelText, or: Self.defaultEmailLabelText); applyTexts() }
    }

    public var confirmEmailText: String? = PersonalizationProfileEditScreen.defaultConfirmEmailText {
        didSet { confirmEmailText = OrderScreenParts.text(confirmEmailText, or: Self.defaultConfirmEmailText); applyTexts() }
    }

    public var saveText: String? = PersonalizationProfileEditScreen.defaultSaveText {
        didSet { saveText = OrderScreenParts.text(saveText, or: Self.defaultSaveText); applyTexts() }
    }

    public var emptyFirstNameText: String? = PersonalizationProfileEditScreen.defaultEmptyFirstNameText {
        didSet { emptyFirstNameText = OrderScreenParts.text(emptyFirstNameText, or: Self.defaultEmptyFirstNameText) }
    }

    public var invalidEmailText: String? = PersonalizationProfileEditScreen.defaultInvalidEmailText {
        didSet { invalidEmailText = OrderScreenParts.text(invalidEmailText, or: Self.defaultInvalidEmailText) }
    }

    /// Тост после `ok`.
    public var savedText: String? = PersonalizationProfileEditScreen.defaultSavedText {
        didSet { savedText = OrderScreenParts.text(savedText, or: Self.defaultSavedText) }
    }

    /// Тост, когда хост не сохранил и не дал своего сообщения.
    public var errorText: String? = PersonalizationProfileEditScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText) }
    }

    /// Подпись розетки для VoiceOver.
    public var verifiedLabel: String? = PersonalizationProfileEditScreen.defaultVerifiedLabel {
        didSet { verifiedLabel = OrderScreenParts.text(verifiedLabel, or: Self.defaultVerifiedLabel); applyTexts() }
    }

    // MARK: - Колбэки

    /// Стрелка заголовка; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { render() }
    }

    /// «Confirm e-mail» с e-mail из поля (без пробелов по краям); `nil` — без кнопки.
    public var onConfirmEmail: ((String) -> Void)? {
        didSet { render() }
    }

    /// Сохранено: форма, которая ушла хосту. Экран уже показал тост.
    public var onSaved: ((PersonalizationProfileForm) -> Void)?

    /// Хост не сохранил: его сообщение или `nil`. Экран уже показал тост.
    public var onError: ((String?) -> Void)?

    // MARK: - Состояние

    /// Идёт ли сохранение.
    public private(set) var isSaving = false

    /// Изменено ли что-то относительно `profile`.
    public var hasChanges: Bool {
        Field.allCases.contains(where: isChanged)
    }

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота по
    /// содержимому и панели, клавиатуру и безопасную зону обслуживает внешняя.
    public var isScrollEnabled: Bool = true {
        didSet { applyScrolling() }
    }

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана.
    public func attach(_ sdk: PersonalizationSDK) {
        reporter.attach(sdk)
    }

    // MARK: - Внутреннее; тесты подставляют своё

    /// Поле формы.
    enum Field: CaseIterable {
        case firstName, lastName, phone, email
    }

    let scroll = UIScrollView()
    /// Аватар, поля и «Confirm e-mail»: поля 16, шаг 16.
    let content = UIStackView()
    /// Закреплённая снизу панель с «Save».
    let panel = UIView()
    let save = AuthSubmitButton()
    let toastHost = UIView()

    lazy var reporter = AuthScreenReporter(view: self, logName: "Profile screen", screenName: Self.defaultScreenName, shopId: nil)

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void {
        get { reporter.reportScreen }
        set { reporter.reportScreen = newValue }
    }

    /// Тост экрана — у верхнего края.
    lazy var showToast: (String) -> Void = { [weak self] text in
        guard let self else { return }
        _ = PersonalizationToast.show(text, in: self.toastHost, position: .top)
    }

    var shows: KitScreenShows { reporter.shows }

    /// Ошибки полей на экране.
    private(set) var errors: [Field: String] = [:]

    /// Насколько клавиатура закрывает экран снизу.
    private(set) var keyboardOverlap: CGFloat = 0

    private var initial = PersonalizationProfileForm()
    private var seq = 0
    /// Хост дал новый `profile`, пока шло сохранение: после `ok` исходное — он, не отправленная форма.
    private var profileChangedDuringSave = false
    /// Хост задал признак подтверждения, пока шло сохранение: после `ok` он остаётся как есть.
    private var phoneFlagSetDuringSave = false
    private var emailFlagSetDuringSave = false
    /// Тексты полей, пока идёт сохранение: правки в это время (и автоисправление при уходе с поля)
    /// откатываются к ним.
    private var savingTexts: [Field: String] = [:]
    private let avatarRow = UIView()
    /// Заголовок и содержимое; без места над клавиатурой — и панель последней.
    private let page = UIStackView()
    /// Панель закреплена внизу: прокрутка кончается над ней.
    private var pinnedPanel: [NSLayoutConstraint] = []
    /// Панель в прокрутке: прокрутка до низа экрана.
    private var scrollToBottom: NSLayoutConstraint?
    private var fitsContent: NSLayoutConstraint?
    /// Своя прокрутка: «Save» над безопасной зоной и над клавиатурой, и как можно ниже.
    private var ownScrolling: [NSLayoutConstraint] = []
    private var saveAboveKeyboard: NSLayoutConstraint?
    /// Во вложенном экране: «Save» — у низа панели.
    private var saveToBottom: NSLayoutConstraint?

    public init(shopId: String? = nil) {
        super.init(frame: .zero)
        reporter.shopId = shopId
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Раскладка

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        firstNameField.textField.textContentType = .givenName
        firstNameField.textField.autocapitalizationType = .words
        firstNameField.textField.autocorrectionType = .no
        firstNameField.textField.spellCheckingType = .no
        firstNameField.textField.returnKeyType = .next
        lastNameField.textField.textContentType = .familyName
        lastNameField.textField.autocapitalizationType = .words
        lastNameField.textField.autocorrectionType = .no
        lastNameField.textField.spellCheckingType = .no
        lastNameField.textField.returnKeyType = .next
        phoneField.textField.keyboardType = .phonePad
        phoneField.textField.textContentType = .telephoneNumber
        phoneField.textField.returnKeyType = .next
        emailField.textField.keyboardType = .emailAddress
        emailField.textField.textContentType = .emailAddress
        emailField.textField.autocapitalizationType = .none
        emailField.textField.autocorrectionType = .no
        emailField.textField.returnKeyType = .done
        firstNameField.textField.addTarget(self, action: #selector(firstNameReturned), for: .editingDidEndOnExit)
        lastNameField.textField.addTarget(self, action: #selector(lastNameReturned), for: .editingDidEndOnExit)
        phoneField.textField.addTarget(self, action: #selector(phoneReturned), for: .editingDidEndOnExit)
        emailField.textField.addTarget(self, action: #selector(emailReturned), for: .editingDidEndOnExit)
        for field in Field.allCases {
            view(of: field).onTextChange = { [weak self] _ in self?.edited(field) }
            view(of: field).iconEndColor = PersonalizationColor.semanticSuccess
        }
        confirmEmailButton.addTarget(self, action: #selector(confirmEmailTapped), for: .touchUpInside)
        save.button.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }

        avatar.translatesAutoresizingMaskIntoConstraints = false
        avatarRow.addSubview(avatar)
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = padding
        content.isLayoutMarginsRelativeArrangement = true
        content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        [avatarRow, firstNameField, lastNameField, phoneField, emailField, confirmEmailButton].forEach(content.addArrangedSubview)

        let titleRow = UIView()
        title.translatesAutoresizingMaskIntoConstraints = false
        titleRow.addSubview(title)
        page.addArrangedSubview(titleRow)
        page.addArrangedSubview(content)
        page.axis = .vertical
        page.alignment = .fill
        page.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(page)
        scroll.keyboardDismissMode = .interactive
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        panel.backgroundColor = PersonalizationColor.backgroundGeneric
        save.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(save)
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)
        toastHost.isUserInteractionEnabled = false
        toastHost.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toastHost)

        fitsContent = scroll.frameLayoutGuide.heightAnchor.constraint(equalTo: scroll.contentLayoutGuide.heightAnchor)
        let saveAboveKeyboard = save.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -padding)
        self.saveAboveKeyboard = saveAboveKeyboard
        // Как можно ниже — над безопасной зоной и над клавиатурой; заливка панели уходит под них до края.
        let saveDown = save.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -padding)
        saveDown.priority = .defaultHigh
        ownScrolling = [
            save.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -padding),
            saveAboveKeyboard,
            saveDown
        ]
        saveToBottom = save.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -padding)
        pinnedPanel = [
            scroll.bottomAnchor.constraint(equalTo: panel.topAnchor),
            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor)
        ]
        scrollToBottom = scroll.bottomAnchor.constraint(equalTo: bottomAnchor)
        NSLayoutConstraint.activate(pinnedPanel)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            page.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            page.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            // Прокрутка только вертикальная: страница во всю ширину экрана.
            page.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            title.topAnchor.constraint(equalTo: titleRow.topAnchor),
            title.bottomAnchor.constraint(equalTo: titleRow.bottomAnchor),
            title.leadingAnchor.constraint(equalTo: titleRow.leadingAnchor, constant: padding),
            title.trailingAnchor.constraint(equalTo: titleRow.trailingAnchor, constant: -padding),
            avatar.topAnchor.constraint(equalTo: avatarRow.topAnchor),
            avatar.bottomAnchor.constraint(equalTo: avatarRow.bottomAnchor),
            avatar.centerXAnchor.constraint(equalTo: avatarRow.centerXAnchor),

            panel.topAnchor.constraint(equalTo: save.topAnchor, constant: -padding),
            save.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: padding),
            save.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -padding),

            toastHost.topAnchor.constraint(equalTo: scroll.topAnchor),
            toastHost.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            toastHost.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            toastHost.trailingAnchor.constraint(equalTo: scroll.trailingAnchor)
        ])

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        center.addObserver(self, selector: #selector(editingBegan(_:)), name: UITextField.textDidBeginEditingNotification, object: nil)
        applyScrolling()
        applyTexts()
        reset(to: initial)
    }

    private func applyScrolling() {
        scroll.isScrollEnabled = isScrollEnabled
        scroll.alwaysBounceVertical = isScrollEnabled
        scroll.scrollsToTop = isScrollEnabled
        // Во вложенном экране безопасную зону обслуживает внешняя прокрутка.
        scroll.contentInsetAdjustmentBehavior = isScrollEnabled ? .automatic : .never
        fitsContent?.isActive = !isScrollEnabled
        if !isScrollEnabled { setKeyboardOverlap(0) }
        // Панель в прокрутке держится своими связями (`applyPanelPlacement`).
        guard isPanelPinned else { return }
        saveToBottom?.isActive = false
        NSLayoutConstraint.deactivate(ownScrolling)
        if isScrollEnabled {
            NSLayoutConstraint.activate(ownScrolling)
        } else {
            saveToBottom?.isActive = true
        }
    }

    private func applyTexts() {
        title.text = titleText
        firstNameField.label = firstNameLabelText
        lastNameField.label = lastNameLabelText
        phoneField.label = phoneLabelText
        emailField.label = emailLabelText
        confirmEmailButton.text = confirmEmailText
        save.text = saveText
        phoneField.iconEndLabel = verifiedLabel
        emailField.iconEndLabel = verifiedLabel
    }

    private func applyErrors() {
        for field in Field.allCases {
            AuthScreenParts.show(errors[field], in: view(of: field))
        }
    }

    private func render() {
        title.showBack = onBack != nil
        save.isLoading = isSaving
        save.isActive = source != nil && hasChanges
        for field in Field.allCases { view(of: field).isEnabled = !isSaving }
        phoneField.iconEnd = phoneVerified && !isChanged(.phone) && !typed(.phone).isEmpty ? PersonalizationIcons.checkRosetteFill : nil
        emailField.iconEnd = showsEmailVerified ? PersonalizationIcons.checkRosetteFill : nil
        let email = typed(.email)
        let confirmHidden = onConfirmEmail == nil || email.isEmpty || !AuthScreenParts.isEmail(email) || showsEmailVerified
        if confirmEmailButton.isHidden != confirmHidden {
            confirmEmailButton.isHidden = confirmHidden
            // Кнопка под e-mail появилась при клавиатуре — и её в видимую часть.
            if !confirmHidden { revealFocus(animated: true) }
        }
        confirmEmailButton.isEnabled = !isSaving
        avatar.initials = PersonalizationAccountScreen.initials(of: typed(.firstName) + " " + typed(.lastName))
    }

    private var showsEmailVerified: Bool {
        emailVerified && !isChanged(.email) && !typed(.email).isEmpty
    }

    // MARK: - Поля

    func view(of field: Field) -> PersonalizationInputField {
        switch field {
        case .firstName: return firstNameField
        case .lastName: return lastNameField
        case .phone: return phoneField
        case .email: return emailField
        }
    }

    /// Поле без пробелов по краям.
    private func typed(_ field: Field) -> String {
        AuthScreenParts.trimmed(view(of: field).text)
    }

    /// Поле отличается от `profile`; телефон — и от исходного, и от его вида после `formatPhone`.
    private func isChanged(_ field: Field) -> Bool {
        let value = typed(field)
        switch field {
        case .firstName: return value != initial.firstName
        case .lastName: return value != initial.lastName
        case .phone: return value != initial.phone && value != shownInitialPhone
        case .email: return value != initial.email
        }
    }

    /// Исходный телефон в поле.
    private var shownInitialPhone: String {
        Self.shown(initial.phone, formatPhone)
    }

    private static func shown(_ phone: String, _ format: ((String) -> String)?) -> String {
        guard !phone.isEmpty, let format else { return phone }
        return AuthScreenParts.trimmed(format(phone))
    }

    /// Форма из полей; неизменённый телефон — каким его дал хост.
    var enteredForm: PersonalizationProfileForm {
        PersonalizationProfileForm(
            firstName: typed(.firstName),
            lastName: typed(.lastName),
            phone: isChanged(.phone) ? typed(.phone) : initial.phone,
            email: typed(.email)
        )
    }

    /// Ошибки полей; пусто — форма годна.
    func validate() -> [Field: String] {
        var found: [Field: String] = [:]
        if typed(.firstName).isEmpty {
            found[.firstName] = emptyFirstNameText ?? Self.defaultEmptyFirstNameText
        }
        // Тот телефон, что уйдёт в `save`: неизменённый — каким его дал хост.
        let phone = isChanged(.phone) ? typed(.phone) : initial.phone
        if !phone.isEmpty, let error = validatePhone?(phone), !error.isEmpty {
            found[.phone] = error
        }
        let email = typed(.email)
        if !email.isEmpty, !AuthScreenParts.isEmail(email) {
            found[.email] = invalidEmailText ?? Self.defaultInvalidEmailText
        }
        return found
    }

    /// Новые исходные данные: поля и ошибки — заново. Сохранение в пути идёт до ответа.
    private func reset(to form: PersonalizationProfileForm) {
        initial = PersonalizationProfileForm(
            firstName: AuthScreenParts.trimmed(form.firstName),
            lastName: AuthScreenParts.trimmed(form.lastName),
            phone: AuthScreenParts.trimmed(form.phone),
            email: AuthScreenParts.trimmed(form.email)
        )
        if isSaving { profileChangedDuringSave = true }
        errors = [:]
        firstNameField.text = initial.firstName
        lastNameField.text = initial.lastName
        phoneField.text = shownInitialPhone
        emailField.text = initial.email
        if isSaving { savingTexts = currentTexts }
        applyErrors()
        render()
    }

    private var currentTexts: [Field: String] {
        Dictionary(uniqueKeysWithValues: Field.allCases.map { ($0, view(of: $0).text ?? "") })
    }

    private func edited(_ field: Field) {
        if isSaving {
            // Поля выключены; что всё же пришло (автоисправление при уходе с поля) — назад.
            if let text = savingTexts[field], view(of: field).text != text { view(of: field).text = text }
            return
        }
        if errors[field] != nil {
            errors[field] = nil
            applyErrors()
        }
        render()
    }

    @objc private func firstNameReturned() {
        lastNameField.textField.becomeFirstResponder()
    }

    @objc private func lastNameReturned() {
        phoneField.textField.becomeFirstResponder()
    }

    @objc private func phoneReturned() {
        emailField.textField.becomeFirstResponder()
    }

    @objc private func emailReturned() {
        emailField.textField.resignFirstResponder()
    }

    @objc private func confirmEmailTapped() {
        let email = typed(.email)
        guard !isSaving, !email.isEmpty else { return }
        onConfirmEmail?(email)
    }

    @objc private func saveTapped() {
        saveForm()
    }

    // MARK: - Сохранение

    /// «Save»: проверка полей, затем `source.save(form:)`; без изменений, без источника и пока идёт
    /// сохранение — ничего.
    func saveForm() {
        guard !isSaving, let source, hasChanges else { return }
        errors = validate()
        applyErrors()
        if let first = Field.allCases.first(where: { errors[$0] != nil }) {
            let field = view(of: first)
            if !field.textField.isFirstResponder { field.textField.becomeFirstResponder() }
            reveal(field, animated: true)
            return
        }
        let form = enteredForm
        savingTexts = currentTexts
        isSaving = true
        profileChangedDuringSave = false
        phoneFlagSetDuringSave = false
        emailFlagSetDuringSave = false
        endEditing(true)
        // Что клавиатура вписала, уходя с поля, — не берётся.
        for (field, text) in savingTexts where view(of: field).text != text { view(of: field).text = text }
        render()
        let current = seq
        _Concurrency.Task { @MainActor [weak self] in
            let result = await source.save(form: form)
            self?.saved(result, form: form, seq: current)
        }
    }

    private func saved(_ result: PersonalizationProfileSaveResult, form: PersonalizationProfileForm, seq current: Int) {
        guard current == seq, isSaving else { return }
        isSaving = false
        let profileChanged = profileChangedDuringSave
        let phoneFlagSet = phoneFlagSetDuringSave
        let emailFlagSet = emailFlagSetDuringSave
        profileChangedDuringSave = false
        phoneFlagSetDuringSave = false
        emailFlagSetDuringSave = false
        switch result {
        case .ok:
            if !profileChanged {
                // Признак остаётся только у неизменённого значения — если хост не задал его сам.
                let wasPhoneVerified = phoneVerified && form.phone == initial.phone
                let wasEmailVerified = emailVerified && form.email == initial.email
                initial = form
                if !phoneFlagSet { phoneVerified = wasPhoneVerified }
                if !emailFlagSet { emailVerified = wasEmailVerified }
            }
            render()
            showToast(savedText ?? Self.defaultSavedText)
            onSaved?(form)
        case .error(let message):
            render()
            let text = (message ?? "").isEmpty ? (errorText ?? Self.defaultErrorText) : (message ?? "")
            showToast(text)
            onError?(message)
        }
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
        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0
        UIView.animate(withDuration: duration) { self.layoutIfNeeded() }
        revealFocus(animated: true)
    }

    @objc private func editingBegan(_ note: Notification) {
        guard isScrollEnabled, let field = note.object as? UIView, field.isDescendant(of: self) else { return }
        revealFocus(animated: true)
    }

    /// Панель с «Save» встаёт над клавиатурой; прокрутка кончается над панелью. Панель в прокрутке —
    /// клавиатура лишь добавляет прокрутке отступ снизу.
    private func setKeyboardOverlap(_ overlap: CGFloat) {
        keyboardOverlap = overlap
        saveAboveKeyboard?.constant = -(PersonalizationSpacing.xl + overlap)
        applyPanelPlacement()
        let extra = isPanelPinned ? 0 : max(0, overlap - safeAreaInsets.bottom)
        scroll.contentInset.bottom = extra
        scroll.verticalScrollIndicatorInsets.bottom = extra
    }

    /// Панель и одно поле: меньше над клавиатурой и безопасными зонами — панель прокручивается с полями.
    static let minimumPinnedHeight: CGFloat = 80 + 68

    /// Закреплена ли панель с «Save» внизу; `false` — она последняя в прокрутке.
    private(set) var isPanelPinned = true

    public override func layoutSubviews() {
        applyPanelPlacement()
        super.layoutSubviews()
    }

    public override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    private func applyPanelPlacement() {
        let room = bounds.height - safeAreaInsets.top - max(keyboardOverlap, safeAreaInsets.bottom)
        // Вложенный экран и ещё не размеченный — с закреплённой панелью, как раньше.
        let pinned = !isScrollEnabled || bounds.height == 0 || room >= Self.minimumPinnedHeight
        guard pinned != isPanelPinned else { return }
        isPanelPinned = pinned
        NSLayoutConstraint.deactivate(pinnedPanel + ownScrolling + [scrollToBottom].compactMap { $0 })
        saveToBottom?.isActive = false
        panel.removeFromSuperview()
        if pinned {
            insertSubview(panel, belowSubview: toastHost)
            NSLayoutConstraint.activate(pinnedPanel)
            if isScrollEnabled { NSLayoutConstraint.activate(ownScrolling) } else { saveToBottom?.isActive = true }
            scroll.contentInset.bottom = 0
            scroll.verticalScrollIndicatorInsets.bottom = 0
        } else {
            page.addArrangedSubview(panel)
            saveToBottom?.isActive = true
            scrollToBottom?.isActive = true
            let extra = max(0, keyboardOverlap - safeAreaInsets.bottom)
            scroll.contentInset.bottom = extra
            scroll.verticalScrollIndicatorInsets.bottom = extra
        }
    }

    /// Активное поле при клавиатуре — в видимой части прокрутки, с полем 16.
    func revealFocus(animated: Bool) {
        guard isScrollEnabled, keyboardOverlap > 0 else { return }
        guard let active = Field.allCases.map(view(of:)).first(where: { $0.textField.isFirstResponder }) else { return }
        reveal(active, animated: animated)
    }

    /// Поле в видимой части прокрутки, с полем 16, по правилу экрана входа: у e-mail — с «Confirm e-mail»
    /// под ним, если она видна; не помещается — поле с подписью и ошибкой; и это не помещается — только
    /// строка ввода.
    private func reveal(_ field: PersonalizationInputField, animated: Bool) {
        guard isScrollEnabled else { return }
        layoutIfNeeded()
        let whole = field.convert(field.bounds, to: scroll)
        var targets = [whole]
        if field === emailField, !confirmEmailButton.isHidden {
            targets.insert(whole.union(confirmEmailButton.convert(confirmEmailButton.bounds, to: scroll)), at: 0)
        }
        let input = field.textField.convert(field.textField.bounds, to: scroll)
        let insetTop = scroll.adjustedContentInset.top
        let insetBottom = scroll.adjustedContentInset.bottom
        let visible = scroll.bounds.height - insetTop - insetBottom
        let gap = PersonalizationSpacing.xl  // 16
        let target = targets.first { $0.height + 2 * gap <= visible } ?? input
        var offset = scroll.contentOffset.y
        if target.maxY + gap > offset + insetTop + visible { offset = target.maxY + gap - insetTop - visible }
        if target.minY - gap < offset + insetTop { offset = target.minY - gap - insetTop }
        let lowest = max(-insetTop, scroll.contentSize.height + insetBottom - scroll.bounds.height)
        offset = min(max(offset, -insetTop), lowest)
        guard offset != scroll.contentOffset.y else { return }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: offset), animated: animated)
    }

    // MARK: - Показ

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            // Ответ, что ещё в пути, — уже не для этого показа.
            seq += 1
            if isSaving {
                isSaving = false
                profileChangedDuringSave = false
                phoneFlagSetDuringSave = false
                emailFlagSetDuringSave = false
                render()
            }
            reporter.left()
            return
        }
        reporter.entered { [weak self] in self?.shown() }
    }

    private func shown() {
        if source == nil {
            SdkLogger.area(.ui, .warning, "Profile screen: no source to save to, Save stays off", shopId: sdk?.shopId ?? shopId)
        }
    }
}
