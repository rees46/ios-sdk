import XCTest
import REES46

/// What shows a value and takes no input: the badge in its six themes and three sizes, the ratings,
/// the heart, the status, the avatar and the progress bar.
final class PersonalizationIndicatorsTests: XCTestCase {

    // MARK: - Badge

    func testTheBadgeHasSixThemes() {
        let themes: [(PersonalizationBadge.View, UIColor, UIColor)] = [
            (.warning, PersonalizationColor.semanticWarning, PersonalizationColor.textLightPrimary),
            (.danger, PersonalizationColor.semanticDanger, PersonalizationColor.textLightPrimary),
            (.primary, PersonalizationColor.brandPrimary, PersonalizationColor.textLightPrimary),
            (.secondary, PersonalizationColor.neutralSubtle, PersonalizationColor.textPrimary),
            (.success, PersonalizationColor.semanticSuccess, PersonalizationColor.textLightPrimary),
            (.info, PersonalizationColor.semanticInfo, PersonalizationColor.textLightPrimary)
        ]
        for (view, background, foreground) in themes {
            let badge = PersonalizationBadge(text: "5", size: .md, view: view)
            assertColor(badge.backgroundColor, background, "\(view)")
            assertText(KitTest.label("5", in: badge), 16, 20, .semibold, foreground)
        }
        XCTAssertEqual(PersonalizationBadge(text: "5").view, .warning, "the default theme stays")
    }

    func testABadgeSwitchedToAnotherThemeIsRepainted() {
        let badge = PersonalizationBadge(text: "5")
        badge.view = .success
        assertColor(badge.backgroundColor, PersonalizationColor.semanticSuccess)
        badge.view = .secondary
        assertColor(badge.backgroundColor, PersonalizationColor.neutralSubtle)
        assertText(KitTest.label("5", in: badge), 20, 24, .semibold, PersonalizationColor.textPrimary)
    }

    func testTheBadgeSizes() {
        let sizes: [(PersonalizationBadge.Size, CGFloat, CGFloat, CGFloat)] = [
            (.lg, 40, 12, 12), (.md, 28, 10, 8), (.sm, 20, 8, 4)
        ]
        for (size, height, radius, padding) in sizes {
            let badge = PersonalizationBadge(text: "5", size: size)
            XCTAssertEqual(KitTest.fit(badge).height, height, "\(size)")
            XCTAssertEqual(badge.layer.cornerRadius, radius, "\(size)")
            XCTAssertEqual(KitTest.label("5", in: badge)?.frame.minX, padding, "\(size)")
        }
    }

    // MARK: - Rating

    func testTheShortRatingIsWarningSubtleWithReviewsAndNeutralSubtleWithout() throws {
        let rating = PersonalizationRating()
        let star = try XCTUnwrap(KitTest.views(UIImageView.self, in: rating).first)
        assertColor(star.tintColor, PersonalizationColor.neutralSubtle)

        rating.set(value: "4,7", reviews: 257)
        assertColor(star.tintColor, PersonalizationColor.semanticWarningSubtle)
        assertText(KitTest.label("4,7", in: rating), 16, 20, .semibold, PersonalizationColor.textSecondary)
        assertText(KitTest.label("(257)", in: rating), 16, 20, .regular, PersonalizationColor.textHint)

        rating.set(value: "0", reviews: 0)
        assertColor(star.tintColor, PersonalizationColor.neutralSubtle)
    }

    func testTheShortRatingTakesTheFontOfTheTheme() {
        let theme = PersonalizationTheme.current
        defer { PersonalizationTheme.current = theme }
        PersonalizationTheme.current.font = { size, weight in
            weight == .semibold ? UIFont(name: "Courier-Bold", size: size) ?? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
        }
        let rating = PersonalizationRating()
        rating.set(value: "4,7", reviews: 1)

        let font = KitTest.label("4,7", in: rating)?.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        XCTAssertEqual(font?.fontName, "Courier-Bold")
    }
}
