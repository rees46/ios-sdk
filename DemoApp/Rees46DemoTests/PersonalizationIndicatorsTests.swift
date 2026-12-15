import XCTest
@testable import REES46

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
            XCTAssertEqual(KitTest.label("5", in: badge)?.frame.minX ?? 0, padding, accuracy: 0.01, "\(size)")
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

    func testTheFullRatingFillsRoundedStarsAndEmptiesThemWithoutReviews() {
        let rating = PersonalizationRatingFull()
        rating.set(value: "4,7", rating: 4.7, reviews: 257)
        XCTAssertEqual(KitTest.fit(rating).height, 24)
        let stars = KitTest.views(PersonalizationReviewStars.self, in: rating)[0]
        XCTAssertEqual(stars.size, .md)
        XCTAssertEqual(stars.filledStars, 5)
        assertText(KitTest.label("4,7", in: rating), 20, 24, .semibold, PersonalizationColor.textSecondary)
        assertText(KitTest.label("(257)", in: rating), 18, 20, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(rating.accessibilityLabel, "4,7 (257)")
        let numbers = KitTest.frame(KitTest.label("4,7", in: rating) ?? UIView(), in: rating)
        XCTAssertEqual(numbers.minX, 128 + 8, accuracy: 0.5)

        rating.set(value: "0", rating: 4, reviews: 0)
        XCTAssertEqual(stars.filledStars, 0)
    }

    // MARK: - Review stars

    private func tints(_ stars: PersonalizationReviewStars) -> [String] {
        KitTest.views(UIImageView.self, in: stars).map { KitTest.hex($0.tintColor, KitTest.light) }
    }

    func testTheStarsRoundToAWholeOneAndHaveThreeSizes() {
        let filled = KitTest.hex(PersonalizationColor.semanticWarningSubtle, KitTest.light)
        let empty = KitTest.hex(PersonalizationColor.neutralSubtle, KitTest.light)
        let sizes: [(PersonalizationReviewStars.Size, CGSize)] = [
            (.lg, CGSize(width: 168, height: 32)), (.md, CGSize(width: 128, height: 24)), (.sm, CGSize(width: 108, height: 20))
        ]
        for (size, expected) in sizes {
            XCTAssertEqual(KitTest.fit(PersonalizationReviewStars(rating: 3, size: size)), expected, "\(size)")
        }
        let cases: [(Double, Int)] = [(-1, 0), (0, 0), (0.4, 0), (0.5, 1), (3.4, 3), (4.7, 5), (9, 5), (.nan, 0), (.infinity, 0)]
        for (rating, count) in cases {
            let stars = PersonalizationReviewStars(rating: rating)
            XCTAssertEqual(stars.filledStars, count, "\(rating)")
            XCTAssertEqual(tints(stars), Array(repeating: filled, count: count) + Array(repeating: empty, count: 5 - count))
        }
    }

    func testOnlyEditableStarsTakeTouches() {
        let stars = PersonalizationReviewStars(rating: 2, size: .sm)
        KitTest.fit(stars)
        XCTAssertFalse(stars.point(inside: CGPoint(x: 10, y: 10), with: nil))
        XCTAssertEqual(stars.accessibilityTraits, .staticText)
        XCTAssertEqual(stars.accessibilityValue, "2/5")

        stars.onChange = { _ in }
        XCTAssertTrue(stars.point(inside: CGPoint(x: 10, y: -11), with: nil), "44 high around the 20 of a star")
        XCTAssertFalse(stars.point(inside: CGPoint(x: 10, y: -13), with: nil))
        XCTAssertEqual(stars.accessibilityTraits, .adjustable)
    }

    func testATapAndADragChooseAStar() {
        var chosen: [Int] = []
        let stars = PersonalizationReviewStars(rating: 0, size: .md, onChange: { chosen.append($0) })
        KitTest.fit(stars)
        let touch = StarTouch()

        touch.x = 60  // the third star: 24 + 2 each
        XCTAssertTrue(stars.beginTracking(touch, with: nil))
        touch.x = 61
        XCTAssertTrue(stars.continueTracking(touch, with: nil))
        touch.x = 500
        XCTAssertTrue(stars.continueTracking(touch, with: nil))
        stars.endTracking(touch, with: nil)
        XCTAssertEqual(chosen, [3, 5], "one report a value, the last star past the edge")

        touch.x = -40
        XCTAssertTrue(stars.beginTracking(touch, with: nil))
        XCTAssertEqual(stars.filledStars, 1, "a touch cannot choose zero")
        stars.cancelTracking(with: nil)
        XCTAssertEqual(chosen, [3, 5, 1, 5], "a scroll that takes the touch gives the rating back")
        XCTAssertEqual(stars.rating, 5)
    }

    func testVoiceOverAdjustsEditableStars() {
        var chosen: [Int] = []
        let stars = PersonalizationReviewStars(rating: 4, onChange: { chosen.append($0) })
        stars.accessibilityIncrement()
        stars.accessibilityIncrement()
        stars.accessibilityDecrement()
        XCTAssertEqual(chosen, [5, 4])

        let fixed = PersonalizationReviewStars(rating: 4)
        fixed.accessibilityDecrement()
        XCTAssertEqual(fixed.rating, 4)
    }

    // MARK: - Heart

    func testTheHeartHasABorderUntilItIsChecked() {
        let heart = PersonalizationHeartBadge()
        XCTAssertEqual(KitTest.fit(heart), CGSize(width: 24, height: 24))
        assertColor(heart.fillColor, PersonalizationColor.backgroundGeneric)
        assertColor(heart.borderColor, PersonalizationColor.lineGeneric)
        heart.checked = true
        assertColor(heart.fillColor, PersonalizationColor.semanticDanger)
        XCTAssertNil(heart.borderColor)
    }

    func testTheHeartIsAButtonOnlyWithACallback() {
        let heart = PersonalizationHeartBadge()
        KitTest.fit(heart)
        XCTAssertFalse(heart.point(inside: CGPoint(x: 12, y: 12), with: nil))
        heart.sendActions(for: .touchUpInside)
        XCTAssertFalse(heart.checked)
        XCTAssertEqual(heart.accessibilityTraits, .image)

        var reports: [Bool] = []
        heart.onChange = { reports.append($0) }
        XCTAssertTrue(heart.point(inside: CGPoint(x: 43, y: 43), with: nil), "44 from the corner the heart is in")
        XCTAssertFalse(heart.point(inside: CGPoint(x: -1, y: 10), with: nil), "a touch does not reach past the parent")
        XCTAssertEqual(heart.accessibilityTraits, .button)
        heart.sendActions(for: .touchUpInside)
        heart.sendActions(for: .touchUpInside)
        XCTAssertEqual(reports, [true, false])
    }

    func testTheLargeHeartIs32WithTheSameColoursAndTouchArea() {
        let heart = PersonalizationHeartBadge(size: .lg, onChange: { _ in })
        XCTAssertEqual(KitTest.fit(heart), CGSize(width: 32, height: 32))
        assertColor(heart.fillColor, PersonalizationColor.backgroundGeneric)
        assertColor(heart.borderColor, PersonalizationColor.lineGeneric)
        XCTAssertTrue(heart.point(inside: CGPoint(x: 43, y: 43), with: nil))
        XCTAssertFalse(heart.point(inside: CGPoint(x: 45, y: 10), with: nil))
        heart.size = .md
        XCTAssertEqual(heart.intrinsicContentSize, CGSize(width: 24, height: 24))
    }

    func testTheTouchAreaOfAHeartInTheMiddleIsAroundIt() {
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let heart = PersonalizationHeartBadge(onChange: { _ in })
        heart.frame = CGRect(x: 100, y: 100, width: 24, height: 24)
        parent.addSubview(heart)
        XCTAssertTrue(heart.point(inside: CGPoint(x: -9, y: 33), with: nil))
        XCTAssertFalse(heart.point(inside: CGPoint(x: -11, y: 12), with: nil))
    }

    func testTheHeartDrawsItsShape() throws {
        let heart = PersonalizationHeartBadge(checked: true)
        let image = UIGraphicsImageRenderer(bounds: heart.bounds).image { context in heart.layer.render(in: context.cgContext) }
        XCTAssertNotNil(image.cgImage)
        // The centre is inside the heart, the corners are not.
        let hit = try XCTUnwrap(heart.snapshotPixel(at: CGPoint(x: 12, y: 12)))
        let corner = try XCTUnwrap(heart.snapshotPixel(at: CGPoint(x: 1, y: 23)))
        XCTAssertGreaterThan(hit.alpha, 0.9)
        XCTAssertLessThan(corner.alpha, 0.1)
    }

    // MARK: - Status

    func testTheStatusHasFiveDotsAndThreeSizes() {
        let statuses: [(PersonalizationStatus.Status, UIColor)] = [
            (.success, PersonalizationColor.semanticSuccess), (.danger, PersonalizationColor.semanticDanger),
            (.warning, PersonalizationColor.semanticWarning), (.info, PersonalizationColor.semanticInfo),
            (.disabled, PersonalizationColor.neutralSubtle)
        ]
        for (status, color) in statuses {
            let view = PersonalizationStatus(text: "Label", status: status)
            assertColor(dot(view).backgroundColor, color, "\(status)")
        }
        let sizes: [(PersonalizationStatus.Size, dot: CGFloat, font: CGFloat, line: CGFloat)] = [(.lg, 12, 16, 24), (.md, 10, 14, 20), (.sm, 8, 12, 16)]
        for size in sizes {
            let view = PersonalizationStatus(text: "Label", size: size.0)
            XCTAssertEqual(KitTest.fit(view).height, size.line, "\(size.0)")
            XCTAssertEqual(dot(view).bounds.size, CGSize(width: size.dot, height: size.dot))
            XCTAssertEqual(dot(view).layer.cornerRadius, size.dot / 2)
            assertText(KitTest.label("Label", in: view), size.font, size.line, .regular, PersonalizationColor.textSecondary)
            XCTAssertEqual(KitTest.frame(KitTest.views(UILabel.self, in: view)[0], in: view).minX, size.dot + 4, accuracy: 0.01)
        }
    }

    func testTheStatusWithoutALabelIsADotVoiceOverStillNames() {
        let view = PersonalizationStatus(text: "Online", size: .md, showLabel: false)
        XCTAssertEqual(KitTest.fit(view), CGSize(width: 10, height: 10))
        XCTAssertEqual(KitTest.texts(in: view), [])
        XCTAssertEqual(view.accessibilityLabel, "Online")
        view.showLabel = true
        XCTAssertEqual(KitTest.texts(in: view), ["Online"])
    }

    private func dot(_ status: PersonalizationStatus) -> UIView {
        KitTest.views(UIStackView.self, in: status)[0].arrangedSubviews[0]
    }

    // MARK: - Avatar

    func testTheAvatarSizes() {
        let sizes: [(PersonalizationAvatar.Size, side: CGFloat, radius: CGFloat, font: CGFloat, line: CGFloat)] = [
            (.lg, 80, 12, 30, 40), (.md, 60, 10, 24, 36), (.sm, 40, 8, 18, 28)
        ]
        for size in sizes {
            let avatar = PersonalizationAvatar(initials: "AV", size: size.0)
            XCTAssertEqual(KitTest.fit(avatar), CGSize(width: size.side, height: size.side))
            XCTAssertEqual(avatar.layer.cornerRadius, size.radius)
            XCTAssertTrue(avatar.clipsToBounds)
            assertColor(avatar.backgroundColor, PersonalizationColor.neutralSubtle)
            assertText(KitTest.label("AV", in: avatar), size.font, size.line, .semibold, PersonalizationColor.textSecondary)
        }
    }

    func testTheAvatarHasFiveBackgroundsAndOneColourOfInitials() {
        let views: [(PersonalizationAvatar.View, UIColor)] = [
            (.neutral, PersonalizationColor.neutralSubtle), (.info, PersonalizationColor.semanticInfoSubtle),
            (.success, PersonalizationColor.semanticSuccessSubtle), (.warning, PersonalizationColor.semanticWarningSubtle),
            (.danger, PersonalizationColor.semanticDangerSubtle)
        ]
        for (view, color) in views {
            let avatar = PersonalizationAvatar(initials: "AV", size: .sm, view: view)
            assertColor(avatar.backgroundColor, color, "\(view)")
            assertText(KitTest.label("AV", in: avatar), 18, 28, .semibold, PersonalizationColor.textSecondary)
        }
        let avatar = PersonalizationAvatar(initials: "AV")
        XCTAssertEqual(avatar.view, .neutral)
        avatar.view = .success
        assertColor(avatar.backgroundColor, PersonalizationColor.semanticSuccessSubtle)
    }

    func testTheInitialsGiveWayToTheImageAndComeBack() {
        let avatar = PersonalizationAvatar(initials: "AV")
        avatar.image = UIImage()
        XCTAssertEqual(KitTest.texts(in: avatar), [])
        XCTAssertEqual(KitTest.views(UIImageView.self, in: avatar)[0].contentMode, .scaleAspectFill)
        avatar.image = nil
        XCTAssertEqual(KitTest.texts(in: avatar), ["AV"])

        var loaded: UIImageView?
        avatar.imageLoader = { loaded = $0 }
        XCTAssertEqual(KitTest.texts(in: avatar), ["AV"], "until the image comes")
        loaded?.image = UIImage()
        XCTAssertEqual(KitTest.texts(in: avatar), [])
        XCTAssertEqual(avatar.accessibilityLabel, "AV")
    }

    // MARK: - Dots

    func testTheDotsOnDarkAreLightAndTheOthersStayAsTheyWere() {
        let dots = PersonalizationDots(count: 3, selectedIndex: 1, view: .round)
        func colors() -> [UIColor?] { KitTest.views(UIStackView.self, in: dots)[0].arrangedSubviews.map(\.backgroundColor) }
        assertColor(colors()[0], PersonalizationColor.lineGeneric)
        assertColor(colors()[1], PersonalizationColor.brandPrimary)
        dots.onDark = true
        assertColor(colors()[0], PersonalizationColor.textLightHint)
        assertColor(colors()[1], PersonalizationColor.brandPrimary)
        dots.selectedIndex = 0
        assertColor(colors()[0], PersonalizationColor.brandPrimary)
        assertColor(colors()[1], PersonalizationColor.textLightHint)
    }

    private func marks(_ dots: PersonalizationDots) -> [UIView] {
        KitTest.views(UIStackView.self, in: dots)[0].arrangedSubviews
    }

    func testTheDotsAreBarsUnlessTheHostAsksForRound() {
        XCTAssertEqual(PersonalizationDots().view, .bar)
        XCTAssertEqual(PersonalizationDots(count: 5).view, .bar)
        let dots = PersonalizationDots(count: 5, selectedIndex: 1, view: .round)
        XCTAssertEqual(dots.view, .round)
        XCTAssertEqual(KitTest.fit(dots, width: 370).height, 32)
        XCTAssertEqual(marks(dots).map(\.bounds.size), Array(repeating: CGSize(width: 16, height: 16), count: 5))
        XCTAssertEqual(marks(dots).map(\.layer.cornerRadius), Array(repeating: 8, count: 5))
        XCTAssertEqual(KitTest.frame(marks(dots)[1], in: dots).minX - KitTest.frame(marks(dots)[0], in: dots).maxX, 12, accuracy: 0.5)
    }

    func testTheBars() {
        let dots = PersonalizationDots(count: 5, selectedIndex: 1, view: .bar)
        XCTAssertEqual(KitTest.fit(dots, width: 370).height, 20, "paddings of 8")
        XCTAssertEqual(marks(dots).map { KitTest.frame($0, in: dots) }, [117, 145, 173, 201, 229].map { CGRect(x: $0, y: 8, width: 24, height: 4) }, "in the middle, the gap is 4")
        XCTAssertEqual(marks(dots).map(\.layer.cornerRadius), Array(repeating: 2, count: 5))
        assertColor(marks(dots)[0].backgroundColor, PersonalizationColor.neutralSubtle)
        assertColor(marks(dots)[1].backgroundColor, PersonalizationColor.brandPrimary)
        dots.onDark = true
        assertColor(marks(dots)[0].backgroundColor, PersonalizationColor.textLightHint)
        assertColor(marks(dots)[1].backgroundColor, PersonalizationColor.brandPrimary)
        dots.selectedIndex = 4
        assertColor(marks(dots)[4].backgroundColor, PersonalizationColor.brandPrimary)
        dots.count = 2
        XCTAssertEqual(marks(dots).count, 2)

        dots.view = .round
        XCTAssertEqual(KitTest.fit(dots, width: 370).height, 32)
        XCTAssertEqual(marks(dots).map(\.bounds.size), Array(repeating: CGSize(width: 16, height: 16), count: 2))
        assertColor(marks(dots)[0].backgroundColor, PersonalizationColor.brandPrimary)
        assertColor(marks(dots)[1].backgroundColor, PersonalizationColor.textLightHint)
        dots.onDark = false
        assertColor(marks(dots)[1].backgroundColor, PersonalizationColor.lineGeneric)
    }

    // MARK: - Progress bar

    func testTheProgressBarIsAPillFilledByTheValue() {
        let bar = PersonalizationProgressBar(value: 0.5)
        XCTAssertEqual(KitTest.fit(bar, width: 200).height, 8)
        XCTAssertEqual(bar.layer.cornerRadius, 4)
        assertColor(bar.backgroundColor, PersonalizationColor.lineGenericSubtle)
        assertColor(bar.subviews[0].backgroundColor, PersonalizationColor.semanticInfo)
        XCTAssertEqual(bar.subviews[0].frame.width, 100)
        XCTAssertEqual(bar.accessibilityValue, "50%")

        let cases: [(CGFloat, CGFloat, String)] = [(0, 0, "0%"), (1, 200, "100%"), (2, 200, "100%"), (-1, 0, "0%"), (.nan, 0, "0%"), (0.333, 66.6, "33%")]
        for (value, width, text) in cases {
            bar.value = value
            bar.layoutIfNeeded()
            XCTAssertEqual(bar.subviews[0].frame.width, width, accuracy: 0.5, "\(value)")
            XCTAssertEqual(bar.accessibilityValue, text)
        }
    }
}

/// A touch at a set point of the stars.
private final class StarTouch: UITouch {
    var x: CGFloat = 0
    override func location(in view: UIView?) -> CGPoint { CGPoint(x: x, y: 12) }
}

private extension UIView {

    /// The colour the view draws at the point.
    func snapshotPixel(at point: CGPoint) -> (red: CGFloat, alpha: CGFloat)? {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            // Core Graphics counts from the bottom: one pixel of the layer drawn top down.
            context.translateBy(x: -point.x, y: point.y + 1)
            context.scaleBy(x: 1, y: -1)
            layer.setNeedsDisplay()
            layer.displayIfNeeded()
            layer.render(in: context)
            context.flush()
        }
        return (CGFloat(pixel[0]) / 255, CGFloat(pixel[3]) / 255)
    }
}
