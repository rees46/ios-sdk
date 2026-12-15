import XCTest
import REES46

/// The design tokens of the kit: light and dark values, the alpha ramps, and the compatibility of
/// a colour set a host built before the tokens of the Figma update existed.
final class DesignTokensPackageTests: XCTestCase {

    private let light = UITraitCollection(userInterfaceStyle: .light)
    private let dark = UITraitCollection(userInterfaceStyle: .dark)

    /// `#RRGGBBAA`.
    private func hex(_ color: UIColor, _ traits: UITraitCollection) -> String {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()), Int((a * 255).rounded()))
    }

    private func assert(_ color: UIColor, _ lightHex: String, _ darkHex: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(hex(color, light), lightHex, "\(name), light", file: file, line: line)
        XCTAssertEqual(hex(color, dark), darkHex, "\(name), dark", file: file, line: line)
    }

    func test_the_semantic_colours_have_a_heavy_and_a_subtle_step() {
        assert(PersonalizationColor.semanticSuccess, "#16AE13FF", "#16AE13FF", "success")
        assert(PersonalizationColor.semanticSuccessHeavy, "#0A770AFF", "#71FF6AFF", "success heavy")
        assert(PersonalizationColor.semanticSuccessSubtle, "#71FF6AFF", "#0A770AFF", "success subtle")
        assert(PersonalizationColor.semanticInfoHeavy, "#0068B2FF", "#32B9FFFF", "info heavy")
        assert(PersonalizationColor.semanticInfoSubtle, "#32B9FFFF", "#0068B2FF", "info subtle")
        assert(PersonalizationColor.semanticWarningHeavy, "#AF4A09FF", "#FFAE5CFF", "warning heavy")
        assert(PersonalizationColor.semanticWarningSubtle, "#FFAE5CFF", "#AF4A09FF", "warning subtle")
        assert(PersonalizationColor.semanticDangerHeavy, "#9A0000FF", "#FF8C8CFF", "danger heavy")
        assert(PersonalizationColor.semanticDangerSubtle, "#FF8C8CFF", "#9A0000FF", "danger subtle")
        assert(PersonalizationColor.semanticNeutral, "#737373FF", "#737373FF", "neutral")
        assert(PersonalizationColor.semanticNeutralHeavy, "#262626FF", "#CCCCCCFF", "neutral heavy")
    }

    func test_the_brand_colours() {
        assert(PersonalizationColor.brandPrimaryHeavy, "#004BC0FF", "#32AFFFFF", "primary heavy")
        assert(PersonalizationColor.brandPrimarySubtle, "#007DF2A6", "#007DF2A6", "primary subtle")
        assert(PersonalizationColor.brandSecondary, "#737373FF", "#737373FF", "secondary")
        assert(PersonalizationColor.brandSecondaryHeavy, "#262626FF", "#CCCCCCFF", "secondary heavy")
        assert(PersonalizationColor.brandSecondarySubtle, "#737373A6", "#737373A6", "secondary subtle")
        assert(PersonalizationColor.brandWhite, "#FFFFFFFF", "#FFFFFFFF", "white")
        assert(PersonalizationColor.brandBlack, "#000000FF", "#000000FF", "black")
        assert(PersonalizationColor.brandBackground, "#F2F2F2FF", "#0D0D0DFF", "background")
    }

    func test_the_neutral_ramp_is_black_on_light_and_white_on_dark_from_20_to_90_percent() {
        let ramp: [(UIColor, String)] = [
            (PersonalizationColor.neutral200, "33"), (PersonalizationColor.neutral300, "4D"),
            (PersonalizationColor.neutral400, "66"), (PersonalizationColor.neutral500, "80"),
            (PersonalizationColor.neutral600, "99"), (PersonalizationColor.neutral700, "B3"),
            (PersonalizationColor.neutral800, "CC"), (PersonalizationColor.neutral900, "E6")
        ]
        for (color, alpha) in ramp {
            assert(color, "#000000\(alpha)", "#FFFFFF\(alpha)", "neutral \(alpha)")
        }
    }

    func test_the_solid_neutral_ramp_is_mirrored_in_the_dark_theme() {
        let ramp: [(UIColor, String, String)] = [
            (PersonalizationColor.neutral50Solid, "F2F2F2", "0D0D0D"),
            (PersonalizationColor.neutral100Solid, "E5E5E5", "1A1A1A"),
            (PersonalizationColor.neutral200Solid, "CCCCCC", "262626"),
            (PersonalizationColor.neutral300Solid, "B2B2B2", "333333"),
            (PersonalizationColor.neutral400Solid, "8C8C8C", "4D4D4D"),
            (PersonalizationColor.neutral500Solid, "737373", "737373"),
            (PersonalizationColor.neutral600Solid, "4D4D4D", "8C8C8C"),
            (PersonalizationColor.neutral700Solid, "333333", "B2B2B2"),
            (PersonalizationColor.neutral800Solid, "262626", "CCCCCC"),
            (PersonalizationColor.neutral900Solid, "0D0D0D", "F2F2F2")
        ]
        for (color, lightHex, darkHex) in ramp {
            assert(color, "#\(lightHex)FF", "#\(darkHex)FF", "solid \(lightHex)")
        }
    }

    func test_the_two_changed_values_and_the_survey_background() {
        assert(PersonalizationColor.neutralSubtle, "#CCCCCCFF", "#333333FF", "neutral subtle")
        assert(PersonalizationColor.backgroundInput, "#FFFFFFFF", "#0D0D0DFF", "background input")
        assert(PersonalizationColor.backgroundSurvey, "#FFFFFF80", "#00000080", "background survey")
    }

    func test_the_disabled_opacity() {
        XCTAssertEqual(PersonalizationOpacity.disabled, 0.55)
    }

    /// A host that names only the old colours keeps compiling, and the new ones take the defaults.
    func test_a_host_colour_set_keeps_working_and_replaces_one_colour() {
        let theme = PersonalizationTheme.current
        defer { PersonalizationTheme.current = theme }

        PersonalizationTheme.current.colors = PersonalizationColorSet(
            brandPrimary: .red, neutralSubtle: .green, semanticWarning: .blue, backgroundInput: .yellow, shadowHeavy: .clear
        )

        XCTAssertEqual(PersonalizationColor.brandPrimary, .red)
        XCTAssertEqual(PersonalizationColor.neutralSubtle, .green)
        assert(PersonalizationColor.semanticSuccess, "#16AE13FF", "#16AE13FF", "success")
        assert(PersonalizationColor.brandPrimaryHeavy, "#004BC0FF", "#32AFFFFF", "primary heavy")

        PersonalizationTheme.current.colors.semanticSuccess = .purple
        XCTAssertEqual(PersonalizationColor.semanticSuccess, .purple)
    }
}
