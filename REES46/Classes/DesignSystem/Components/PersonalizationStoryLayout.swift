import UIKit

// Свободная раскладка слайда сторис ленты v3 (`layout: 2`, dashboard `free_layout.md`,
// `stories-layout` веба): элементы с рамкой `frame` стоят на холсте 9:16 в порядке `elements`
// (первый снизу), поверх фона можно положить картинки (`image`). Холст сверстан в эталонном
// размере 400×711 и масштабируется целиком (`transform`), как в вебе: все px-размеры элементов —
// кегль, поля, скругления, рамки — растут с шириной холста, раскладка не плывёт на экранах других
// пропорций. Холст вписан в окно плеера и стоит по центру; фон, подложка и затемнение — на всё окно.

extension PersonalizationStorySlide {

    /// `layout` слайда свободной раскладки.
    static let freeLayout = 2

    /// Эталонный размер холста: 400×711 (не 711,11 — так считают ЛК и веб).
    static let canvasSize = CGSize(width: 400, height: 711)

    /// Слайд в свободной раскладке: `layout` — число 2, как `isFreeLayout` веба.
    static func isFreeLayout(_ json: [String: Any]) -> Bool {
        guard let number = json["layout"] as? NSNumber, !Frame.isBool(number) else { return false }
        return number.doubleValue == Double(freeLayout)
    }

    /// Место холста в окне `size`: прямоугольник 9:16, вписанный и выровненный по центру, и масштаб
    /// эталонного размера (`canvasRect` веба). Пустое окно — пустой прямоугольник и масштаб 0.
    static func canvasRect(in size: CGSize) -> (frame: CGRect, scale: CGFloat) {
        guard size.width > 0, size.height > 0 else { return (.zero, 0) }
        let scale = min(size.width / canvasSize.width, size.height / canvasSize.height)
        let width = canvasSize.width * scale, height = canvasSize.height * scale
        return (CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height), scale)
    }
}

extension PersonalizationStorySlide.Frame {

    /// Наименьшие ширина и высота рамки, % холста.
    static let minSize: CGFloat = 2

    /// Рамка элемента, как `frameOf` веба: `x`, `y`, `w` (и `h`, если высота не по содержимому) —
    /// конечные числа JSON, иначе рамки нет. Ширина и высота — 2…100 %, угол — так, чтобы рамка не
    /// выходила за холст (у элемента с высотой по содержимому `y` — до 98 %).
    init?(json: Any?, autoHeight: Bool) {
        guard let object = json as? [String: Any] else { return nil }
        func value(_ key: String) -> CGFloat? {
            guard let number = object[key] as? NSNumber, !Self.isBool(number), number.doubleValue.isFinite else { return nil }
            return CGFloat(number.doubleValue)
        }
        func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { min(max(value, low), high) }
        guard let x = value("x"), let y = value("y"), let w = value("w") else { return nil }
        let width = clamp(w, Self.minSize, 100)
        let left = clamp(x, 0, 100 - width)
        if autoHeight {
            self.init(x: left, y: clamp(y, 0, 100 - Self.minSize), w: width)
            return
        }
        guard let h = value("h") else { return nil }
        let height = clamp(h, Self.minSize, 100)
        self.init(x: left, y: clamp(y, 0, 100 - height), w: width, h: height)
    }

    /// `true` и `false` JSON — не числа.
    static func isBool(_ number: NSNumber) -> Bool {
        number === kCFBooleanTrue || number === kCFBooleanFalse
    }
}

extension PersonalizationStorySlide.Image {

    /// Наибольшее скругление картинки, px холста.
    static let maxCornerRadius: CGFloat = 200

    /// Элемент `image`, как `createImage` веба: без http(s)-ссылки `src` картинки нет; `fit` —
    /// `contain` или `cover` (прочее — `contain`); `border_radius` — целые px 0–200.
    init?(json: [String: Any], frame: PersonalizationStorySlide.Frame) {
        guard let src = json["src"] as? String, src.lowercased().hasPrefix("http://") || src.lowercased().hasPrefix("https://") else {
            return nil
        }
        var radius: CGFloat = 0
        if let number = json["border_radius"] as? NSNumber, !PersonalizationStorySlide.Frame.isBool(number), number.doubleValue.isFinite {
            radius = min(max(CGFloat(number.doubleValue.rounded()), 0), Self.maxCornerRadius)
        }
        self.init(
            id: StoriesJSON.string(json["uniqid"]) ?? "",
            src: src,
            fit: (json["fit"] as? String).flatMap(Fit.init(rawValue:)) ?? .contain,
            cornerRadius: radius,
            frame: frame
        )
        animation = PersonalizationStoryAnimation(json: json)
    }
}

/// Холст свободной раскладки: эталонные 400×711, внутри элементы по рамкам; слайд ставит его
/// масштабом в окно (`PersonalizationStorySlide.canvasRect`). Пустые места касаний не берут —
/// они достаются слайду (листание по третям, удержание). Порядок слоёв — порядок элементов слайда:
/// вью, вставленная позже (карточка опроса или виджета), встаёт на своё место (`insert(_:layer:)`).
final class PersonalizationStoryCanvasView: UIView {

    /// Слой каждой вью холста — место в `PersonalizationStorySlide.layers`.
    private var layerOf: [ObjectIdentifier: Int] = [:]

    override init(frame: CGRect) {
        super.init(frame: CGRect(origin: .zero, size: PersonalizationStorySlide.canvasSize))
        backgroundColor = .clear
        // Элементы могут выходить за холст: их обрезает окно слайда, как в вебе.
        clipsToBounds = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Масштаб холста к эталонному размеру.
    var scale: CGFloat { transform.a }

    /// Положить вью на холст слоем `layer`: над слоями ниже, под слоями выше.
    func insert(_ view: UIView, layer: Int) {
        layerOf[ObjectIdentifier(view)] = layer
        let above = subviews.first { (layerOf[ObjectIdentifier($0)] ?? .max) > layer }
        if let above {
            insertSubview(view, belowSubview: above)
        } else {
            addSubview(view)
        }
    }

    /// Вписать холст в окно размера `size` по центру.
    func fit(in size: CGSize) {
        let rect = PersonalizationStorySlide.canvasRect(in: size)
        bounds = CGRect(origin: .zero, size: PersonalizationStorySlide.canvasSize)
        center = CGPoint(x: rect.frame.midX, y: rect.frame.midY)
        transform = rect.scale > 0 ? CGAffineTransform(scaleX: rect.scale, y: rect.scale) : .identity
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

/// Картинка элемента `image`: вписана (`contain`) или заполняет рамку (`cover`), скругление — px
/// холста. Касаний не берёт: они проходят к слайду, как у фона.
final class PersonalizationStoryImageLayer: UIImageView {

    let model: PersonalizationStorySlide.Image

    init(image model: PersonalizationStorySlide.Image, loader: ((UIImageView, String) -> Void)?) {
        self.model = model
        super.init(frame: .zero)
        contentMode = model.fit == .cover ? .scaleAspectFill : .scaleAspectFit
        clipsToBounds = true
        layer.cornerRadius = model.cornerRadius
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        PersonalizationStoryImages.load(into: self, url: model.src, loader: loader)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
