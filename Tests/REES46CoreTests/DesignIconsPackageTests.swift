import XCTest
import REES46

/// The icons of the kit as a package host gets them: every one is in the bundle, is a template of
/// the box it is drawn in, and takes the tint when it is drawn at another size.
final class DesignIconsPackageTests: XCTestCase {

    /// The SVG icons of the Figma update and the side of the box each is drawn in.
    private let added: [(name: String, image: UIImage?, side: CGFloat)] = [
        ("angleLargeDown", PersonalizationIcons.angleLargeDown, 24),
        ("angleLargeLeft", PersonalizationIcons.angleLargeLeft, 24),
        ("angleLargeUp", PersonalizationIcons.angleLargeUp, 20),
        ("angleRight", PersonalizationIcons.angleRight, 32),
        ("arrowOutUpRight", PersonalizationIcons.arrowOutUpRight, 20),
        ("arrowRight", PersonalizationIcons.arrowRight, 24),
        ("arrowToTopBar", PersonalizationIcons.arrowToTopBar, 24),
        ("bags", PersonalizationIcons.bags, 32),
        ("checkCircle", PersonalizationIcons.checkCircle, 80),
        ("checkLarge", PersonalizationIcons.checkLarge, 20),
        ("checkRosette", PersonalizationIcons.checkRosette, 80),
        ("envelope", PersonalizationIcons.envelope, 32),
        ("exclamationCircle", PersonalizationIcons.exclamationCircle, 48),
        ("eyeSlash", PersonalizationIcons.eyeSlash, 32),
        ("heart", PersonalizationIcons.heart, 20),
        ("heartFill", PersonalizationIcons.heartFill, 24),
        ("logOut", PersonalizationIcons.logOut, 32),
        ("messageCenter", PersonalizationIcons.messageCenter, 32),
        ("messageLeftCheck", PersonalizationIcons.messageLeftCheck, 24),
        ("minusLarge", PersonalizationIcons.minusLarge, 24),
        ("penPaper", PersonalizationIcons.penPaper, 24),
        ("plusLarge", PersonalizationIcons.plusLarge, 24),
        ("shoppingCart", PersonalizationIcons.shoppingCart, 24),
        ("star", PersonalizationIcons.star, 20),
        ("trashCanAlt", PersonalizationIcons.trashCanAlt, 24),
        ("trashCanAltFill", PersonalizationIcons.trashCanAltFill, 16),
        ("userHexagon", PersonalizationIcons.userHexagon, 24)
    ]

    func test_every_added_icon_is_a_template_of_its_own_box() throws {
        XCTAssertEqual(added.count, 27)
        for icon in added {
            let image = try XCTUnwrap(icon.image, icon.name)
            XCTAssertEqual(image.size, CGSize(width: icon.side, height: icon.side), icon.name)
            XCTAssertEqual(image.renderingMode, .alwaysTemplate, icon.name)
        }
    }

    func test_every_added_icon_draws_in_the_tint_at_another_size() throws {
        for icon in added {
            let image = try XCTUnwrap(icon.image, icon.name)
            let (covered, foreign) = try pixels(of: image, side: 40)
            XCTAssertGreaterThan(covered, 40 * 40 / 100, "\(icon.name) draws something")
            XCTAssertLessThan(covered, 40 * 40 * 3 / 4, "\(icon.name) is a drawing, not a box")
            XCTAssertEqual(foreign, 0, "\(icon.name) has only the tint")
        }
    }

    /// Pixels the icon covers when an image view tinted red draws it, and those of any other colour.
    private func pixels(of image: UIImage, side: Int) throws -> (covered: Int, foreign: Int) {
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFit
        view.tintColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
        view.frame = CGRect(x: 0, y: 0, width: side, height: side)
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            view.layer.render(in: context)
            context.flush()
        }
        var covered = 0
        var foreign = 0
        for pixel in 0..<(side * side) {
            let (g, b, a) = (bytes[pixel * 4 + 1], bytes[pixel * 4 + 2], bytes[pixel * 4 + 3])
            if a > 127 { covered += 1 }
            if g > 8 || b > 8 { foreign += 1 }
        }
        return (covered, foreign)
    }
}
