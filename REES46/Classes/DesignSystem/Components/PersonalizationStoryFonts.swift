import UIKit

/// Шрифт проекта у текстового блока сторис (`font_family`, `fonts_palette.md`). SDK шрифты не
/// ставит: имя из ЛК ищется среди шрифтов приложения — как PostScript-имя (`UIFont(name:size:)`,
/// `Tele2Sans-Regular`) или как имя семейства (`UIFont.familyNames`, `Tele2 Sans`), регистр не
/// важен. Жирный и курсив — начертания этого же семейства; нет нужного — ближайшее (жирный без
/// курсива, затем обычное). Шрифта нет — `nil`, блок рисуется базовым семейством `font_type`,
/// а в лог уходит одно предупреждение на имя.
enum PersonalizationStoryFonts {

    /// Предупреждение «шрифта нет в приложении»; подменяется в тестах.
    static var logMissing: (String) -> Void = { name in
        SdkLogger.area(.storiesV3, .warning, "the font \"\(name)\" is not in the app: the text block uses its font_type")
    }

    /// Поиск начертания (`face(named:bold:italic:)`); подменяется в тестах.
    static var lookup: (String, Bool, Bool) -> String? = { name, bold, italic in face(named: name, bold: bold, italic: italic) }

    private static let lock = NSLock()
    /// Найденные начертания: ключ — имя, жирный, курсив; значение — PostScript-имя. Промах не
    /// запоминается: шрифт, который приложение зарегистрирует позже, находится при следующей отрисовке.
    private static var resolved: [String: String] = [:]
    private static var logged = Set<String>()

    /// Шрифт проекта кеглем `size` или `nil`, если в приложении его нет.
    static func font(named name: String, size: CGFloat, bold: Bool, italic: Bool) -> UIFont? {
        let key = "\(name.lowercased())|\(bold)|\(italic)"
        lock.lock()
        let cached = resolved[key]
        lock.unlock()
        let postScript: String?
        if let cached {
            postScript = cached
        } else {
            postScript = lookup(name, bold, italic)
            if let postScript {
                lock.lock()
                resolved[key] = postScript
                lock.unlock()
            }
        }
        guard let postScript, let font = UIFont(name: postScript, size: size) else {
            warnOnce(name)
            return nil
        }
        return font
    }

    /// PostScript-имя начертания: по PostScript-имени или имени семейства.
    static func face(named name: String, bold: Bool, italic: Bool) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Сначала семейство: «Tele2 Sans» — все его начертания; иначе PostScript-имя одного из них.
        if let family = UIFont.familyNames.first(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return pick(from: UIFont.fontNames(forFamilyName: family), named: nil, bold: bold, italic: italic)
        }
        guard let named = postScriptFont(trimmed) else { return nil }
        let faces = UIFont.fontNames(forFamilyName: named.familyName)
        return pick(from: faces.isEmpty ? [named.fontName] : faces, named: named.fontName, bold: bold, italic: italic)
    }

    /// Шрифт ровно с этим PostScript-именем: `UIFont(name:)` берёт и похожие, имя сверяется.
    private static func postScriptFont(_ name: String) -> UIFont? {
        if let font = UIFont(name: name, size: 12), font.fontName.caseInsensitiveCompare(name) == .orderedSame {
            return font
        }
        // PostScript-имена без пробелов: «Tele2Sans-Regular».
        for family in UIFont.familyNames {
            if let face = UIFont.fontNames(forFamilyName: family).first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                return UIFont(name: face, size: 12)
            }
        }
        return nil
    }

    /// Начертание семейства под жирность и курсив. Указанное PostScript-имя (`named`) берётся без
    /// жирного и курсива или если подходит к ним; иначе — точное совпадение, ближе к обычной (или жирной) толщине; затем без
    /// курсива; затем обычное начертание.
    static func pick(from faces: [String], named: String?, bold: Bool, italic: Bool) -> String? {
        let fonts = faces.compactMap { UIFont(name: $0, size: 12) }
        guard !fonts.isEmpty else { return nil }
        func traits(_ font: UIFont) -> (bold: Bool, italic: Bool) {
            let symbolic = font.fontDescriptor.symbolicTraits
            return (symbolic.contains(.traitBold), symbolic.contains(.traitItalic))
        }
        // PostScript-имя — это начертание как есть, без жирного и курсива или если оно им подходит.
        if let named, let font = fonts.first(where: { $0.fontName == named }), (!bold && !italic) || traits(font) == (bold, italic) {
            return font.fontName
        }
        let target = bold ? UIFont.Weight.bold.rawValue : UIFont.Weight.regular.rawValue
        func closest(_ candidates: [UIFont]) -> String? {
            candidates.min { abs(weight($0) - target) < abs(weight($1) - target) }?.fontName
        }
        let wanted: [(bold: Bool, italic: Bool)] = [(bold, italic), (bold, false), (false, false)]
        for want in wanted {
            if let found = closest(fonts.filter { traits($0) == want }) { return found }
        }
        return named ?? closest(fonts)
    }

    private static func weight(_ font: UIFont) -> CGFloat {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        return (traits?[.weight] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
    }

    private static func warnOnce(_ name: String) {
        lock.lock()
        let first = logged.insert(name).inserted
        lock.unlock()
        if first { logMissing(name) }
    }

    /// Для тестов: забыть найденные шрифты и предупреждения.
    static func reset() {
        lock.lock()
        resolved = [:]
        logged = []
        lock.unlock()
    }
}
