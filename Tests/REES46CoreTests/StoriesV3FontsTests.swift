//
//  StoriesV3FontsTests.swift
//  REES46CoreTests
//
//  DEV-4947: the font of the project in a text block (`font_family`) — by the PostScript name or the
//  family name of a font of the app, bold and italic as its faces, `font_type` without it (one
//  warning per name) — and any font size 8–96.
//

import XCTest
import UIKit
@testable import REES46

final class StoriesV3FontsTests: XCTestCase {

    private var savedLog: ((String) -> Void)!
    private var warnings: [String] = []

    override func setUp() {
        super.setUp()
        savedLog = PersonalizationStoryFonts.logMissing
        warnings = []
        PersonalizationStoryFonts.reset()
        PersonalizationStoryFonts.logMissing = { [unowned self] in self.warnings.append($0) }
    }

    override func tearDown() {
        PersonalizationStoryFonts.logMissing = savedLog
        PersonalizationStoryFonts.reset()
        super.tearDown()
    }

    private func block(_ fields: [String: Any], v3: Bool = true) -> PersonalizationStorySlide.TextBlock? {
        PersonalizationStorySlide.TextBlock(json: ["text_input": "Hello", "font_type": "sans-serif"].merging(fields) { $1 }, v3: v3)
    }

    private func font(_ name: String?, size: CGFloat = 17, bold: Bool = false, italic: Bool = false,
                      family: PersonalizationStoryTextBlock.FontFamily = .sansSerif) -> UIFont {
        PersonalizationStoryTextBlock.font(
            style: .init(size: size, lineHeight: size), family: family, bold: bold, italic: italic, name: name
        )
    }

    // MARK: - The feed

    func test_the_feed_gives_the_font_of_the_project_to_v3_blocks_only() {
        XCTAssertEqual(block(["font_family": "Tele2 Sans"])?.fontName, "Tele2 Sans")
        XCTAssertEqual(block(["font_family": "  Tele2 Sans "])?.fontName, "Tele2 Sans")
        XCTAssertNil(block([:])?.fontName, "no font chosen")
        XCTAssertNil(block(["font_family": ""])?.fontName)
        XCTAssertNil(block(["font_family": "Tele2 Sans"], v3: false)?.fontName, "the old feed is as before")
        XCTAssertEqual(block(["font_family": "Tele2 Sans", "font_type": "serif"])?.fontFamily, .serif, "font_type stays the fallback")
    }

    func test_any_font_size_from_8_to_96() {
        XCTAssertEqual(block(["font_size": "17"])?.style.size, 17)
        XCTAssertEqual(block(["font_size": "8"])?.style.size, 8)
        XCTAssertEqual(block(["font_size": "96"])?.style.size, 96)
        XCTAssertEqual(block(["font_size": 63])?.style.size, 63)
        XCTAssertEqual(block(["font_size": "4"])?.style.size, 8)
        XCTAssertEqual(block(["font_size": "120"])?.style.size, 96)
        XCTAssertEqual(block(["font_size": "17"])?.style.lineHeight, PersonalizationStoryTextBlock.Style.presetLineHeight(for: 17))
        XCTAssertEqual(block(["font_size": "120"], v3: false)?.style.size, 120, "the old feed is not clamped")
    }

    // MARK: - The font

    func test_the_family_name_finds_the_regular_face_and_its_bold_and_italic() {
        XCTAssertEqual(font("Georgia").fontName, "Georgia")
        XCTAssertEqual(font("georgia").fontName, "Georgia", "the case does not matter")
        XCTAssertEqual(font("Georgia", bold: true).fontName, "Georgia-Bold")
        XCTAssertEqual(font("Georgia", italic: true).fontName, "Georgia-Italic")
        XCTAssertEqual(font("Georgia", bold: true, italic: true).fontName, "Georgia-BoldItalic")
        XCTAssertEqual(font("Georgia", size: 33).pointSize, 33)
        XCTAssertTrue(warnings.isEmpty)
    }

    func test_the_postscript_name_finds_its_face_and_the_faces_of_its_family() {
        XCTAssertEqual(font("Georgia-Italic").fontName, "Georgia-Italic", "a face as it is")
        XCTAssertEqual(font("Georgia-Bold").fontName, "Georgia-Bold")
        XCTAssertEqual(font("Georgia", bold: true).familyName, "Georgia")
        XCTAssertEqual(font("Georgia-Italic", bold: true).fontName, "Georgia-Bold", "bold is the bold face of the family")
        XCTAssertEqual(font("AvenirNext-Regular", bold: true).fontName, "AvenirNext-Bold", "the bold face, not heavy or demi")
        XCTAssertEqual(font("Avenir Next").fontName, "AvenirNext-Regular")
    }

    func test_a_family_without_the_face_keeps_its_regular_one() {
        // Papyrus has neither bold nor italic faces.
        XCTAssertEqual(font("Papyrus", bold: true).familyName, "Papyrus")
        XCTAssertEqual(font("Papyrus", italic: true).familyName, "Papyrus")
        XCTAssertTrue(warnings.isEmpty, "the font is there")
    }

    func test_without_the_font_the_base_family_of_the_same_size_and_one_warning_per_name() {
        let missing = font("Tele2 Sans", size: 22)
        XCTAssertEqual(missing, font(nil, size: 22), "font_type sans-serif")
        XCTAssertEqual(missing.pointSize, 22)
        XCTAssertEqual(font("Tele2 Sans", size: 22, family: .serif), font(nil, size: 22, family: .serif))
        XCTAssertEqual(font("Tele2 Sans", bold: true, family: .monospaced), font(nil, bold: true, family: .monospaced))
        _ = font("Tele2 Sans", italic: true)
        _ = font("Other Font")
        _ = font("Other Font")
        XCTAssertEqual(warnings, ["Tele2 Sans", "Other Font"])
    }

    func test_a_font_the_app_registers_later_is_found_on_the_next_draw() {
        let saved = PersonalizationStoryFonts.lookup
        defer { PersonalizationStoryFonts.lookup = saved }
        var registered = false
        var lookups = 0
        PersonalizationStoryFonts.lookup = { name, bold, italic in
            lookups += 1
            return registered ? PersonalizationStoryFonts.face(named: "Georgia", bold: bold, italic: italic) : nil
        }
        XCTAssertEqual(font("Brand Sans", size: 20), font(nil, size: 20), "not yet in the app: font_type")
        XCTAssertEqual(font("Brand Sans", size: 20), font(nil, size: 20))
        registered = true
        XCTAssertEqual(font("Brand Sans", size: 20).fontName, "Georgia", "the miss is not remembered")
        XCTAssertEqual(font("Brand Sans", size: 30).fontName, "Georgia")
        XCTAssertEqual(lookups, 3, "a found face is remembered")
        XCTAssertEqual(warnings, ["Brand Sans"], "one warning per name")
    }

    func test_the_text_block_draws_the_font_of_the_project() throws {
        let view = PersonalizationStoryTextBlock()
        view.apply(try XCTUnwrap(block(["font_family": "Georgia", "font_size": "40", "bold": true])))
        view.layoutIfNeeded()
        let label = try XCTUnwrap(view.subviews.compactMap { $0 as? UILabel }.first)
        let drawn = try XCTUnwrap(label.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        XCTAssertEqual(drawn.fontName, "Georgia-Bold")
        XCTAssertEqual(drawn.pointSize, 40)
        view.fontName = "Tele2 Sans"
        let fallback = try XCTUnwrap(label.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        XCTAssertEqual(fallback, font(nil, size: 40, bold: true))
    }
}
