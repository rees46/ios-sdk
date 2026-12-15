import UIKit

/// Цвета дизайн-системы.
///
/// Figma Mobile SDK UI Kit (SSwS49L1fG1psWA7xbakV6), коллекция переменных Color,
/// режимы Light и Dark. Сверено 2026-11-24.
///
/// Читает действующую тему, поэтому хост может подменить любой цвет через
/// `PersonalizationTheme.current.colors` — и подмена дойдёт до уже созданных вью.
/// Значения по умолчанию и разбор `userInterfaceStyle` живут в
/// `PersonalizationColorSet`.
public enum PersonalizationColor {



    // MARK: brand

    public static var brandPrimary: UIColor { PersonalizationTheme.current.colors.brandPrimary }
    public static var brandPrimaryHeavy: UIColor { PersonalizationTheme.current.colors.brandPrimaryHeavy }
    public static var brandPrimarySubtle: UIColor { PersonalizationTheme.current.colors.brandPrimarySubtle }
    public static var brandSecondary: UIColor { PersonalizationTheme.current.colors.brandSecondary }
    public static var brandSecondaryHeavy: UIColor { PersonalizationTheme.current.colors.brandSecondaryHeavy }
    public static var brandSecondarySubtle: UIColor { PersonalizationTheme.current.colors.brandSecondarySubtle }
    public static var brandWhite: UIColor { PersonalizationTheme.current.colors.brandWhite }
    public static var brandBlack: UIColor { PersonalizationTheme.current.colors.brandBlack }
    public static var brandBackground: UIColor { PersonalizationTheme.current.colors.brandBackground }

    // MARK: neutral

    /// Neutral 50 — полупрозрачная ступень, заглушки картинок.
    public static var neutral50: UIColor { PersonalizationTheme.current.colors.neutral50 }

    /// Neutral 100 — подложка таймера сторис.
    public static var neutral100: UIColor { PersonalizationTheme.current.colors.neutral100 }

    /// Neutral 200 … 900 — полупрозрачные ступени от 20 до 90%.
    public static var neutral200: UIColor { PersonalizationTheme.current.colors.neutral200 }
    public static var neutral300: UIColor { PersonalizationTheme.current.colors.neutral300 }
    public static var neutral400: UIColor { PersonalizationTheme.current.colors.neutral400 }
    public static var neutral500: UIColor { PersonalizationTheme.current.colors.neutral500 }
    public static var neutral600: UIColor { PersonalizationTheme.current.colors.neutral600 }
    public static var neutral700: UIColor { PersonalizationTheme.current.colors.neutral700 }
    public static var neutral800: UIColor { PersonalizationTheme.current.colors.neutral800 }
    public static var neutral900: UIColor { PersonalizationTheme.current.colors.neutral900 }

    /// Neutral Solid 50 … 900 — непрозрачные ступени.
    public static var neutral50Solid: UIColor { PersonalizationTheme.current.colors.neutral50Solid }
    public static var neutral100Solid: UIColor { PersonalizationTheme.current.colors.neutral100Solid }
    public static var neutral200Solid: UIColor { PersonalizationTheme.current.colors.neutral200Solid }
    public static var neutral300Solid: UIColor { PersonalizationTheme.current.colors.neutral300Solid }
    public static var neutral400Solid: UIColor { PersonalizationTheme.current.colors.neutral400Solid }
    public static var neutral500Solid: UIColor { PersonalizationTheme.current.colors.neutral500Solid }
    public static var neutral600Solid: UIColor { PersonalizationTheme.current.colors.neutral600Solid }
    public static var neutral700Solid: UIColor { PersonalizationTheme.current.colors.neutral700Solid }
    public static var neutral800Solid: UIColor { PersonalizationTheme.current.colors.neutral800Solid }
    public static var neutral900Solid: UIColor { PersonalizationTheme.current.colors.neutral900Solid }

    /// Semantic/Neutral Subtle — кольцо просмотренной сторис, выключенный переключатель, пустая звезда.
    public static var neutralSubtle: UIColor { PersonalizationTheme.current.colors.neutralSubtle }

    // MARK: semantic

    // Heavy — гуще основного цвета, Subtle — мягче; в тёмной теме они меняются местами.

    public static var semanticWarning: UIColor { PersonalizationTheme.current.colors.semanticWarning }
    public static var semanticWarningHeavy: UIColor { PersonalizationTheme.current.colors.semanticWarningHeavy }
    public static var semanticWarningSubtle: UIColor { PersonalizationTheme.current.colors.semanticWarningSubtle }
    public static var semanticDanger: UIColor { PersonalizationTheme.current.colors.semanticDanger }
    public static var semanticDangerHeavy: UIColor { PersonalizationTheme.current.colors.semanticDangerHeavy }
    public static var semanticDangerSubtle: UIColor { PersonalizationTheme.current.colors.semanticDangerSubtle }
    public static var semanticInfo: UIColor { PersonalizationTheme.current.colors.semanticInfo }
    public static var semanticInfoHeavy: UIColor { PersonalizationTheme.current.colors.semanticInfoHeavy }
    public static var semanticInfoSubtle: UIColor { PersonalizationTheme.current.colors.semanticInfoSubtle }
    public static var semanticSuccess: UIColor { PersonalizationTheme.current.colors.semanticSuccess }
    public static var semanticSuccessHeavy: UIColor { PersonalizationTheme.current.colors.semanticSuccessHeavy }
    public static var semanticSuccessSubtle: UIColor { PersonalizationTheme.current.colors.semanticSuccessSubtle }
    public static var semanticNeutral: UIColor { PersonalizationTheme.current.colors.semanticNeutral }
    public static var semanticNeutralHeavy: UIColor { PersonalizationTheme.current.colors.semanticNeutralHeavy }

    // MARK: background

    public static var backgroundGeneric: UIColor { PersonalizationTheme.current.colors.backgroundGeneric }

    public static var backgroundCard: UIColor { PersonalizationTheme.current.colors.backgroundCard }

    public static var backgroundFloat: UIColor { PersonalizationTheme.current.colors.backgroundFloat }

    public static var backgroundModal: UIColor { PersonalizationTheme.current.colors.backgroundModal }

    public static var backgroundInput: UIColor { PersonalizationTheme.current.colors.backgroundInput }

    public static var backgroundTransparent: UIColor { PersonalizationTheme.current.colors.backgroundTransparent }

    public static var backgroundInputDisabled: UIColor { PersonalizationTheme.current.colors.backgroundInputDisabled }

    /// Background/Survey — полупрозрачная подложка опроса.
    public static var backgroundSurvey: UIColor { PersonalizationTheme.current.colors.backgroundSurvey }

    // MARK: button

    public static var buttonPrimary: UIColor { PersonalizationTheme.current.colors.buttonPrimary }

    public static var buttonPrimaryFocus: UIColor { PersonalizationTheme.current.colors.buttonPrimaryFocus }

    public static var buttonSecondary: UIColor { PersonalizationTheme.current.colors.buttonSecondary }

    public static var buttonSecondaryOnDark: UIColor { PersonalizationTheme.current.colors.buttonSecondaryOnDark }

    public static var buttonSecondaryFocus: UIColor { PersonalizationTheme.current.colors.buttonSecondaryFocus }

    public static var buttonPrimaryDisabled: UIColor { PersonalizationTheme.current.colors.buttonPrimaryDisabled }

    public static var buttonSecondaryDisabled: UIColor { PersonalizationTheme.current.colors.buttonSecondaryDisabled }

    public static var buttonGhost: UIColor { PersonalizationTheme.current.colors.buttonGhost }

    // MARK: line

    public static var lineBrand: UIColor { PersonalizationTheme.current.colors.lineBrand }

    public static var lineGeneric: UIColor { PersonalizationTheme.current.colors.lineGeneric }

    public static var lineGenericSubtle: UIColor { PersonalizationTheme.current.colors.lineGenericSubtle }

    public static var lineInput: UIColor { PersonalizationTheme.current.colors.lineInput }

    public static var lineInputFocus: UIColor { PersonalizationTheme.current.colors.lineInputFocus }

    // MARK: text

    public static var textPrimary: UIColor { PersonalizationTheme.current.colors.textPrimary }

    public static var textSecondary: UIColor { PersonalizationTheme.current.colors.textSecondary }

    public static var textHint: UIColor { PersonalizationTheme.current.colors.textHint }

    public static var textDarkPrimary: UIColor { PersonalizationTheme.current.colors.textDarkPrimary }

    public static var textDarkSecondary: UIColor { PersonalizationTheme.current.colors.textDarkSecondary }

    public static var textDarkHint: UIColor { PersonalizationTheme.current.colors.textDarkHint }

    public static var textLightPrimary: UIColor { PersonalizationTheme.current.colors.textLightPrimary }

    public static var textLightSecondary: UIColor { PersonalizationTheme.current.colors.textLightSecondary }

    public static var textLightHint: UIColor { PersonalizationTheme.current.colors.textLightHint }

    public static var textInvertedPrimary: UIColor { PersonalizationTheme.current.colors.textInvertedPrimary }

    public static var textInvertedSecondary: UIColor { PersonalizationTheme.current.colors.textInvertedSecondary }

    public static var textInvertedHint: UIColor { PersonalizationTheme.current.colors.textInvertedHint }

    public static var textBrand: UIColor { PersonalizationTheme.current.colors.textBrand }

    public static var textLink: UIColor { PersonalizationTheme.current.colors.textLink }

    public static var textLinkVisited: UIColor { PersonalizationTheme.current.colors.textLinkVisited }

    // MARK: shadow

    /// Shadow/Heavy — цвет тени вместе с прозрачностью.
    public static var shadowHeavy: UIColor { PersonalizationTheme.current.colors.shadowHeavy }

}
