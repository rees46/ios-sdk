import UIKit

/// Иконки дизайн-системы.
///
/// Источник: Figma Mobile SDK UI Kit (SSwS49L1fG1psWA7xbakV6),
/// страница Icons, секция 157:5185. `rosette` и `checkRosetteFill` — штампы
/// карты лояльности, набор Wallet/Stamps (570:10384). `speaker` и `speakerOff` —
/// кнопка звука видео-слайда сторис, страница Stories (1:32): волны у `speaker`,
/// крестик двумя штрихами 2pt со скруглёнными концами у `speakerOff`. `share` —
/// кнопка «Поделиться» сторис, глиф из веба (viewBox 24) по центру коробки 32, как у `cross`.
///
/// Ассеты векторные (PDF или SVG с сохранённым вектором) и помечены как
/// шаблонные, поэтому красятся через `tintColor` у `UIImageView`. Собственный размер
/// у PDF — 32, у SVG — коробка из макета (16, 20, 24, 32, 48 или 80): нужный задаёт компонент.
public enum PersonalizationIcons {

    /// Нужен только чтобы найти бандл фреймворка через `Bundle(for:)`.
    private final class BundleMarker {}

    private static var bundle: Bundle {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle(for: BundleMarker.self)
        #endif
    }

    private static func image(_ name: String) -> UIImage? {
        UIImage(named: name, in: bundle, compatibleWith: nil)?
            .withRenderingMode(.alwaysTemplate)
    }

    public static var angleDown: UIImage? { image("personalization_angle_down") }
    public static var angleLargeDown: UIImage? { image("personalization_angle_large_down") }
    public static var angleLargeLeft: UIImage? { image("personalization_angle_large_left") }
    public static var angleLargeRight: UIImage? { image("personalization_angle_large_right") }
    public static var angleLargeUp: UIImage? { image("personalization_angle_large_up") }
    public static var angleRight: UIImage? { image("personalization_angle_right") }
    public static var angleUp: UIImage? { image("personalization_angle_up") }
    public static var arrowLeft: UIImage? { image("personalization_arrow_left") }
    public static var arrowOutUpRight: UIImage? { image("personalization_arrow_out_up_right") }
    public static var arrowRight: UIImage? { image("personalization_arrow_right") }
    public static var arrowRotateCw: UIImage? { image("personalization_arrow_rotate_cw") }
    public static var arrowToTopBar: UIImage? { image("personalization_arrow_to_top_bar") }
    public static var arrowsUpDown: UIImage? { image("personalization_arrows_up_down") }
    public static var bags: UIImage? { image("personalization_bags") }
    public static var checkCircle: UIImage? { image("personalization_check_circle") }
    public static var checkLarge: UIImage? { image("personalization_check_large") }
    public static var checkRosette: UIImage? { image("personalization_check_rosette") }
    public static var checkRosetteFill: UIImage? { image("personalization_check_rosette_fill") }
    public static var checkShield: UIImage? { image("personalization_check_shield") }
    public static var copy: UIImage? { image("personalization_copy") }
    public static var cross: UIImage? { image("personalization_cross") }
    public static var crossLarge: UIImage? { image("personalization_cross_large") }
    public static var envelope: UIImage? { image("personalization_envelope") }
    public static var equalizerHorizontal: UIImage? { image("personalization_equalizer_horizontal") }
    public static var exclamationCircle: UIImage? { image("personalization_exclamation_circle") }
    public static var eyeSlash: UIImage? { image("personalization_eye_slash") }
    public static var grid2x2: UIImage? { image("personalization_grid_2x2") }
    public static var grid2x2Fill: UIImage? { image("personalization_grid_2x2_fill") }
    public static var heart: UIImage? { image("personalization_heart") }
    public static var heartFill: UIImage? { image("personalization_heart_fill") }
    public static var list: UIImage? { image("personalization_list") }
    public static var listFill: UIImage? { image("personalization_list_fill") }
    public static var logOut: UIImage? { image("personalization_log_out") }
    public static var magnifier: UIImage? { image("personalization_magnifier") }
    public static var messageCenter: UIImage? { image("personalization_message_center") }
    public static var messageLeftCheck: UIImage? { image("personalization_message_left_check") }
    public static var minusLarge: UIImage? { image("personalization_minus_large") }
    public static var penPaper: UIImage? { image("personalization_pen_paper") }
    public static var plusLarge: UIImage? { image("personalization_plus_large") }
    public static var rosette: UIImage? { image("personalization_rosette") }
    public static var share: UIImage? { image("personalization_share") }
    public static var shoppingCart: UIImage? { image("personalization_shopping_cart") }
    public static var spacingMd: UIImage? { image("personalization_spacing_md") }
    public static var speaker: UIImage? { image("personalization_speaker") }
    public static var speakerOff: UIImage? { image("personalization_speaker_off") }
    public static var star: UIImage? { image("personalization_star") }
    public static var starFill: UIImage? { image("personalization_star_fill") }
    public static var trashCanAlt: UIImage? { image("personalization_trash_can_alt") }
    public static var trashCanAltFill: UIImage? { image("personalization_trash_can_alt_fill") }
    public static var userHexagon: UIImage? { image("personalization_user_hexagon") }
}
