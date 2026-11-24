import UIKit


/// Тема дизайн-системы: то, что хост может подменить под свой бренд.
///
/// Задаётся один раз на старте:
///
/// ```swift
/// PersonalizationTheme.current.colors.brandPrimary = .systemPurple
/// PersonalizationTheme.current.font = { size, weight in
///     UIFont(name: weight == .semibold ? "Inter-SemiBold" : "Inter-Regular", size: size)
///         ?? .systemFont(ofSize: size, weight: weight)
/// }
/// ```
///
/// Компоненты читают тему через `PersonalizationColor` и `PersonalizationRadius`,
/// поэтому подмена доходит и до уже созданных вью при следующей перерисовке.
///
/// Темизуются цвета, радиусы и шрифт — поверхность брендирования. Отступы, тени
/// и кегли остаются константами: это шкала макета, менять её не предполагается.
///
/// В отличие от Android, Flutter и React Native тема здесь только глобальная:
/// в UIKit нет дерева контекста, через которое её можно передать на поддерево.
/// Если разным магазинам понадобится разный брендинг в одном приложении,
/// тему придётся протаскивать в компоненты явным свойством.
public struct PersonalizationTheme {

    public var colors: PersonalizationColorSet
    public var radius: PersonalizationRadiusScale

    /// Шрифт по кеглю и начертанию. Inter в SDK не поставляется, по умолчанию системный.
    public var font: (CGFloat, UIFont.Weight) -> UIFont

    public init(
        colors: PersonalizationColorSet = PersonalizationColorSet(),
        radius: PersonalizationRadiusScale = PersonalizationRadiusScale(),
        font: @escaping (CGFloat, UIFont.Weight) -> UIFont = { size, weight in
            UIFont.systemFont(ofSize: size, weight: weight)
        }
    ) {
        self.colors = colors
        self.radius = radius
        self.font = font
    }

    /// Действующая тема. По умолчанию — значения из макета.
    public static var current = PersonalizationTheme()
}

/// Цвета темы. Значения по умолчанию — коллекция переменных Color, режимы Light и Dark
/// (сверено 2026-11-24).
public struct PersonalizationColorSet {

    public var brandPrimary: UIColor
    public var brandPrimaryHeavy: UIColor
    public var brandPrimarySubtle: UIColor
    /// Brand/Secondary: нейтральный серый, пока бренд не задал свой.
    public var brandSecondary: UIColor
    public var brandSecondaryHeavy: UIColor
    public var brandSecondarySubtle: UIColor
    public var brandWhite: UIColor
    public var brandBlack: UIColor
    /// Brand/Background: фон бренда, по умолчанию как Background/Generic.
    public var brandBackground: UIColor
    /// Neutral 50: полупрозрачная ступень, одинаково заметна на любом фоне — заглушки картинок.
    public var neutral50: UIColor
    /// Neutral 100: вдвое плотнее Neutral 50 — подложка таймера сторис.
    public var neutral100: UIColor
    /// Neutral 200 … 900: полупрозрачные ступени от 20 до 90%, чёрные в светлой теме и белые в тёмной.
    public var neutral200: UIColor
    public var neutral300: UIColor
    public var neutral400: UIColor
    public var neutral500: UIColor
    public var neutral600: UIColor
    public var neutral700: UIColor
    public var neutral800: UIColor
    public var neutral900: UIColor
    /// Neutral Solid 50 … 900: те же ступени непрозрачными, в тёмной шкала перевёрнута.
    public var neutral50Solid: UIColor
    public var neutral100Solid: UIColor
    public var neutral200Solid: UIColor
    public var neutral300Solid: UIColor
    public var neutral400Solid: UIColor
    public var neutral500Solid: UIColor
    public var neutral600Solid: UIColor
    public var neutral700Solid: UIColor
    public var neutral800Solid: UIColor
    public var neutral900Solid: UIColor
    /// Semantic/Neutral Subtle: кольцо просмотренной сторис, выключенный переключатель, пустая звезда.
    public var neutralSubtle: UIColor
    public var semanticWarning: UIColor
    /// Heavy — гуще основного цвета, Subtle — мягче; в тёмной теме они меняются местами.
    public var semanticWarningHeavy: UIColor
    public var semanticWarningSubtle: UIColor
    public var semanticDanger: UIColor
    public var semanticDangerHeavy: UIColor
    public var semanticDangerSubtle: UIColor
    /// Semantic/Info: заливка текстового блока сторис в пресетах кита.
    public var semanticInfo: UIColor
    public var semanticInfoHeavy: UIColor
    public var semanticInfoSubtle: UIColor
    /// Semantic/Success: статусы и бейджи «успешно».
    public var semanticSuccess: UIColor
    public var semanticSuccessHeavy: UIColor
    public var semanticSuccessSubtle: UIColor
    /// Semantic/Neutral: серый без оттенка состояния.
    public var semanticNeutral: UIColor
    public var semanticNeutralHeavy: UIColor
    public var backgroundGeneric: UIColor
    public var backgroundCard: UIColor
    public var backgroundFloat: UIColor
    public var backgroundModal: UIColor
    public var backgroundInput: UIColor
    public var backgroundTransparent: UIColor
    public var backgroundInputDisabled: UIColor
    /// Background/Survey: полупрозрачная подложка опроса.
    public var backgroundSurvey: UIColor
    public var buttonPrimary: UIColor
    public var buttonPrimaryFocus: UIColor
    public var buttonSecondary: UIColor
    public var buttonSecondaryOnDark: UIColor
    public var buttonSecondaryFocus: UIColor
    public var buttonPrimaryDisabled: UIColor
    public var buttonSecondaryDisabled: UIColor
    public var buttonGhost: UIColor
    public var lineBrand: UIColor
    public var lineGeneric: UIColor
    public var lineGenericSubtle: UIColor
    public var lineInput: UIColor
    public var lineInputFocus: UIColor
    public var textPrimary: UIColor
    public var textSecondary: UIColor
    public var textHint: UIColor
    public var textDarkPrimary: UIColor
    public var textDarkSecondary: UIColor
    public var textDarkHint: UIColor
    public var textLightPrimary: UIColor
    public var textLightSecondary: UIColor
    public var textLightHint: UIColor
    public var textInvertedPrimary: UIColor
    public var textInvertedSecondary: UIColor
    public var textInvertedHint: UIColor
    public var textBrand: UIColor
    public var textLink: UIColor
    public var textLinkVisited: UIColor
    /// Shadow/Heavy: цвет тени вместе с её прозрачностью — 8% в светлой, 50% в тёмной.
    public var shadowHeavy: UIColor

    public init(
        brandPrimary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 1),
            dark: PersonalizationColorSet.rgba(0x007DF2, 1)
        ),
        brandPrimaryHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x004BC0, 1),
            dark: PersonalizationColorSet.rgba(0x32AFFF, 1)
        ),
        brandPrimarySubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 0.65),
            dark: PersonalizationColorSet.rgba(0x007DF2, 0.65)
        ),
        brandSecondary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x737373, 1),
            dark: PersonalizationColorSet.rgba(0x737373, 1)
        ),
        brandSecondaryHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x262626, 1),
            dark: PersonalizationColorSet.rgba(0xCCCCCC, 1)
        ),
        brandSecondarySubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x737373, 0.65),
            dark: PersonalizationColorSet.rgba(0x737373, 0.65)
        ),
        brandWhite: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 1),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 1)
        ),
        brandBlack: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 1),
            dark: PersonalizationColorSet.rgba(0x000000, 1)
        ),
        brandBackground: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xF2F2F2, 1),
            dark: PersonalizationColorSet.rgba(0x0D0D0D, 1)
        ),
        neutral50: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.05),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.05)
        ),
        neutral100: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.1),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.1)
        ),
        neutral200: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.2),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.2)
        ),
        neutral300: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.3),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.3)
        ),
        neutral400: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.4),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.4)
        ),
        neutral500: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.5),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.5)
        ),
        neutral600: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.6),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.6)
        ),
        neutral700: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.7),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.7)
        ),
        neutral800: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.8),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.8)
        ),
        neutral900: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.9),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.9)
        ),
        neutral50Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xF2F2F2, 1),
            dark: PersonalizationColorSet.rgba(0x0D0D0D, 1)
        ),
        neutral100Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xE5E5E5, 1),
            dark: PersonalizationColorSet.rgba(0x1A1A1A, 1)
        ),
        neutral200Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xCCCCCC, 1),
            dark: PersonalizationColorSet.rgba(0x262626, 1)
        ),
        neutral300Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xB2B2B2, 1),
            dark: PersonalizationColorSet.rgba(0x333333, 1)
        ),
        neutral400Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x8C8C8C, 1),
            dark: PersonalizationColorSet.rgba(0x4D4D4D, 1)
        ),
        neutral500Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x737373, 1),
            dark: PersonalizationColorSet.rgba(0x737373, 1)
        ),
        neutral600Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x4D4D4D, 1),
            dark: PersonalizationColorSet.rgba(0x8C8C8C, 1)
        ),
        neutral700Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x333333, 1),
            dark: PersonalizationColorSet.rgba(0xB2B2B2, 1)
        ),
        neutral800Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x262626, 1),
            dark: PersonalizationColorSet.rgba(0xCCCCCC, 1)
        ),
        neutral900Solid: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x0D0D0D, 1),
            dark: PersonalizationColorSet.rgba(0xF2F2F2, 1)
        ),
        neutralSubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xCCCCCC, 1),
            dark: PersonalizationColorSet.rgba(0x333333, 1)
        ),
        semanticWarning: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xF37A17, 1),
            dark: PersonalizationColorSet.rgba(0xF37A17, 1)
        ),
        semanticWarningHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xAF4A09, 1),
            dark: PersonalizationColorSet.rgba(0xFFAE5C, 1)
        ),
        semanticWarningSubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFAE5C, 1),
            dark: PersonalizationColorSet.rgba(0xAF4A09, 1)
        ),
        semanticDanger: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xE51919, 1),
            dark: PersonalizationColorSet.rgba(0xE51919, 1)
        ),
        semanticDangerHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x9A0000, 1),
            dark: PersonalizationColorSet.rgba(0xFF8C8C, 1)
        ),
        semanticDangerSubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFF8C8C, 1),
            dark: PersonalizationColorSet.rgba(0x9A0000, 1)
        ),
        semanticInfo: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x0087E8, 1),
            dark: PersonalizationColorSet.rgba(0x0087E8, 1)
        ),
        semanticInfoHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x0068B2, 1),
            dark: PersonalizationColorSet.rgba(0x32B9FF, 1)
        ),
        semanticInfoSubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x32B9FF, 1),
            dark: PersonalizationColorSet.rgba(0x0068B2, 1)
        ),
        semanticSuccess: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x16AE13, 1),
            dark: PersonalizationColorSet.rgba(0x16AE13, 1)
        ),
        semanticSuccessHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x0A770A, 1),
            dark: PersonalizationColorSet.rgba(0x71FF6A, 1)
        ),
        semanticSuccessSubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x71FF6A, 1),
            dark: PersonalizationColorSet.rgba(0x0A770A, 1)
        ),
        semanticNeutral: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x737373, 1),
            dark: PersonalizationColorSet.rgba(0x737373, 1)
        ),
        semanticNeutralHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x262626, 1),
            dark: PersonalizationColorSet.rgba(0xCCCCCC, 1)
        ),
        backgroundGeneric: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xF2F2F2, 1),
            dark: PersonalizationColorSet.rgba(0x0D0D0D, 1)
        ),
        backgroundCard: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 1),
            dark: PersonalizationColorSet.rgba(0x1A1A1A, 1)
        ),
        // Поверхности поверх карточки. В светлой все белые, различаются только в тёмной.
        backgroundFloat: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 1),
            dark: PersonalizationColorSet.rgba(0x262626, 1)
        ),
        backgroundModal: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 1),
            dark: PersonalizationColorSet.rgba(0x333333, 1)
        ),
        backgroundInput: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 1),
            dark: PersonalizationColorSet.rgba(0x0D0D0D, 1)
        ),
        backgroundTransparent: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0)
        ),
        backgroundInputDisabled: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.05),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.05)
        ),
        backgroundSurvey: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0.5),
            dark: PersonalizationColorSet.rgba(0x000000, 0.5)
        ),
        buttonPrimary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 1),
            dark: PersonalizationColorSet.rgba(0x007DF2, 1)
        ),
        buttonPrimaryFocus: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x004BC0, 1),
            dark: PersonalizationColorSet.rgba(0x32AFFF, 1)
        ),
        buttonSecondary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.05),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.05)
        ),
        // Secondary поверх тёмного (картинки-фона): белая 5%, как в тёмном режиме файла.
        buttonSecondaryOnDark: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0.05),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.05)
        ),
        buttonSecondaryFocus: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.1),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.1)
        ),
        // Brand/Primary с прозрачностью 65%.
        buttonPrimaryDisabled: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 0.65),
            dark: PersonalizationColorSet.rgba(0x007DF2, 0.65)
        ),
        buttonSecondaryDisabled: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.05),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.05)
        ),
        buttonGhost: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0)
        ),
        lineBrand: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 1),
            dark: PersonalizationColorSet.rgba(0x007DF2, 1)
        ),
        lineGeneric: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.2),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.2)
        ),
        lineGenericSubtle: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.05),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.05)
        ),
        lineInput: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.2),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.2)
        ),
        lineInputFocus: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 1),
            dark: PersonalizationColorSet.rgba(0x007DF2, 1)
        ),
        textPrimary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 1),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 1)
        ),
        textSecondary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.7),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.8)
        ),
        textHint: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.4),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.5)
        ),
        textDarkPrimary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 1),
            dark: PersonalizationColorSet.rgba(0x000000, 1)
        ),
        textDarkSecondary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.7),
            dark: PersonalizationColorSet.rgba(0x000000, 0.7)
        ),
        textDarkHint: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.4),
            dark: PersonalizationColorSet.rgba(0x000000, 0.4)
        ),
        textLightPrimary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 1),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 1)
        ),
        textLightSecondary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0.8),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.8)
        ),
        textLightHint: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0.5),
            dark: PersonalizationColorSet.rgba(0xFFFFFF, 0.5)
        ),
        textInvertedPrimary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 1),
            dark: PersonalizationColorSet.rgba(0x000000, 1)
        ),
        textInvertedSecondary: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0.8),
            dark: PersonalizationColorSet.rgba(0x000000, 0.7)
        ),
        textInvertedHint: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0xFFFFFF, 0.5),
            dark: PersonalizationColorSet.rgba(0x000000, 0.4)
        ),
        textBrand: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 1),
            dark: PersonalizationColorSet.rgba(0x007DF2, 1)
        ),
        textLink: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x007DF2, 1),
            dark: PersonalizationColorSet.rgba(0x007DF2, 1)
        ),
        textLinkVisited: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x4D00F2, 1),
            dark: PersonalizationColorSet.rgba(0x4D00F2, 1)
        ),
        shadowHeavy: UIColor = PersonalizationColorSet.dynamic(
            light: PersonalizationColorSet.rgba(0x000000, 0.08),
            dark: PersonalizationColorSet.rgba(0x000000, 0.5)
        )
    ) {
        self.brandPrimary = brandPrimary
        self.brandPrimaryHeavy = brandPrimaryHeavy
        self.brandPrimarySubtle = brandPrimarySubtle
        self.brandSecondary = brandSecondary
        self.brandSecondaryHeavy = brandSecondaryHeavy
        self.brandSecondarySubtle = brandSecondarySubtle
        self.brandWhite = brandWhite
        self.brandBlack = brandBlack
        self.brandBackground = brandBackground
        self.neutral50 = neutral50
        self.neutral100 = neutral100
        self.neutral200 = neutral200
        self.neutral300 = neutral300
        self.neutral400 = neutral400
        self.neutral500 = neutral500
        self.neutral600 = neutral600
        self.neutral700 = neutral700
        self.neutral800 = neutral800
        self.neutral900 = neutral900
        self.neutral50Solid = neutral50Solid
        self.neutral100Solid = neutral100Solid
        self.neutral200Solid = neutral200Solid
        self.neutral300Solid = neutral300Solid
        self.neutral400Solid = neutral400Solid
        self.neutral500Solid = neutral500Solid
        self.neutral600Solid = neutral600Solid
        self.neutral700Solid = neutral700Solid
        self.neutral800Solid = neutral800Solid
        self.neutral900Solid = neutral900Solid
        self.neutralSubtle = neutralSubtle
        self.semanticWarning = semanticWarning
        self.semanticWarningHeavy = semanticWarningHeavy
        self.semanticWarningSubtle = semanticWarningSubtle
        self.semanticDanger = semanticDanger
        self.semanticDangerHeavy = semanticDangerHeavy
        self.semanticDangerSubtle = semanticDangerSubtle
        self.semanticInfo = semanticInfo
        self.semanticInfoHeavy = semanticInfoHeavy
        self.semanticInfoSubtle = semanticInfoSubtle
        self.semanticSuccess = semanticSuccess
        self.semanticSuccessHeavy = semanticSuccessHeavy
        self.semanticSuccessSubtle = semanticSuccessSubtle
        self.semanticNeutral = semanticNeutral
        self.semanticNeutralHeavy = semanticNeutralHeavy
        self.backgroundGeneric = backgroundGeneric
        self.backgroundCard = backgroundCard
        self.backgroundFloat = backgroundFloat
        self.backgroundModal = backgroundModal
        self.backgroundInput = backgroundInput
        self.backgroundTransparent = backgroundTransparent
        self.backgroundInputDisabled = backgroundInputDisabled
        self.backgroundSurvey = backgroundSurvey
        self.buttonPrimary = buttonPrimary
        self.buttonPrimaryFocus = buttonPrimaryFocus
        self.buttonSecondary = buttonSecondary
        self.buttonSecondaryOnDark = buttonSecondaryOnDark
        self.buttonSecondaryFocus = buttonSecondaryFocus
        self.buttonPrimaryDisabled = buttonPrimaryDisabled
        self.buttonSecondaryDisabled = buttonSecondaryDisabled
        self.buttonGhost = buttonGhost
        self.lineBrand = lineBrand
        self.lineGeneric = lineGeneric
        self.lineGenericSubtle = lineGenericSubtle
        self.lineInput = lineInput
        self.lineInputFocus = lineInputFocus
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.textHint = textHint
        self.textDarkPrimary = textDarkPrimary
        self.textDarkSecondary = textDarkSecondary
        self.textDarkHint = textDarkHint
        self.textLightPrimary = textLightPrimary
        self.textLightSecondary = textLightSecondary
        self.textLightHint = textLightHint
        self.textInvertedPrimary = textInvertedPrimary
        self.textInvertedSecondary = textInvertedSecondary
        self.textInvertedHint = textInvertedHint
        self.textBrand = textBrand
        self.textLink = textLink
        self.textLinkVisited = textLinkVisited
        self.shadowHeavy = shadowHeavy
    }

    /// Цвет из hex и прозрачности. Публичный: используется в значениях по умолчанию
    /// и пригодится хосту, который собирает свой набор.
    public static func rgba(_ hex: UInt32, _ alpha: CGFloat) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// Динамический цвет: светлое значение в светлой теме, тёмное — в тёмной.
    public static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }
}

/// Радиусы темы. `rounded` — pill: значение заведомо больше любой стороны.
public struct PersonalizationRadiusScale {

    public var xs: CGFloat
    public var sm: CGFloat
    public var md: CGFloat
    public var lg: CGFloat
    public var xl: CGFloat
    public var xl2: CGFloat
    public var xl3: CGFloat
    public var xl4: CGFloat
    public var xl5: CGFloat
    public var xl6: CGFloat
    public var xl7: CGFloat
    public var rounded: CGFloat

    /// Семантические радиусы из коллекции Radius. К Button LG/MD/SM привязаны Button,
    /// Input, Badge, Tag, к Segmented Button — Button Group, к Modal — попап.
    /// Дизайнер меняет их отдельно от шкалы, поэтому и здесь они отдельно.
    public var buttonLg: CGFloat
    public var buttonMd: CGFloat
    public var buttonSm: CGFloat
    public var segmentedLg: CGFloat
    public var segmentedMd: CGFloat
    public var segmentedSm: CGFloat
    public var card: CGFloat
    public var toast: CGFloat
    public var modal: CGFloat

    public init(
        xs: CGFloat = 2,
        sm: CGFloat = 4,
        md: CGFloat = 6,
        lg: CGFloat = 8,
        xl: CGFloat = 10,
        xl2: CGFloat = 12,
        xl3: CGFloat = 14,
        xl4: CGFloat = 16,
        xl5: CGFloat = 20,
        xl6: CGFloat = 24,
        xl7: CGFloat = 32,
        rounded: CGFloat = 999,
        buttonLg: CGFloat = 12,
        buttonMd: CGFloat = 10,
        buttonSm: CGFloat = 8,
        segmentedLg: CGFloat = 10,
        segmentedMd: CGFloat = 8,
        segmentedSm: CGFloat = 6,
        card: CGFloat = 16,
        toast: CGFloat = 999,
        modal: CGFloat = 24
    ) {
        self.xs = xs
        self.sm = sm
        self.md = md
        self.lg = lg
        self.xl = xl
        self.xl2 = xl2
        self.xl3 = xl3
        self.xl4 = xl4
        self.xl5 = xl5
        self.xl6 = xl6
        self.xl7 = xl7
        self.rounded = rounded
        self.buttonLg = buttonLg
        self.buttonMd = buttonMd
        self.buttonSm = buttonSm
        self.segmentedLg = segmentedLg
        self.segmentedMd = segmentedMd
        self.segmentedSm = segmentedSm
        self.card = card
        self.toast = toast
        self.modal = modal
    }
}
