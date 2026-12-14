import Foundation

// Предзагрузка картинок попапов v3 (DEV-4875, ТЗ 2.2.2), как `preload.ts` веба: картинки дизайна
// (`imageUrl` картинок и крестика, фоны строк) грузятся заранее, сразу после списка, у попапов,
// которые могут показаться (прошли частоту и лимиты), — с низким приоритетом, чтобы не мешать
// содержимому приложения. Показ ждёт свои картинки (обычный приоритет) не дольше 3 с, потом
// показывает как есть; ошибка загрузки считается загрузкой. Картинки остаются в кеше картинок
// SDK (память и диск): вью попапа берёт их оттуда сразу.

/// Загрузчик картинок попапов; в тестах — подмена.
protocol PopupsV3ImageLoading: AnyObject {
    /// Картинка уже в памяти: показ её не ждёт.
    func isLoaded(_ url: String) -> Bool
    /// Загрузить; `completion` — на главном потоке, и при ошибке.
    func load(_ url: String, lowPriority: Bool, completion: @escaping () -> Void)
}

/// Кеш картинок SDK (`PersonalizationStoryImages`): тот же, из которого рисуют вью попапа.
final class PopupsV3Images: PopupsV3ImageLoading {
    static let shared = PopupsV3Images()

    func isLoaded(_ url: String) -> Bool {
        PersonalizationStoryImages.shared.cached(url) != nil
    }

    func load(_ url: String, lowPriority: Bool, completion: @escaping () -> Void) {
        MainThread.run {
            PersonalizationStoryImages.shared.load(url, lowPriority: lowPriority) { _ in completion() }
        }
    }
}

enum PopupsV3Preload {

    /// Сколько показ ждёт картинки, с.
    static let timeout: TimeInterval = 3
    /// Картинок на попап, остальные грузятся как обычно.
    static let limit = 20

    /// Картинки дизайна: фон строк, картинки (кроме скрытых) и крестик картинкой. Адреса с
    /// неподставленной переменной (`{{…}}`) не грузятся — их значение известно только при показе.
    static func imageUrls(_ design: PopupV3Design) -> [String] {
        var urls: [String] = []
        func add(_ url: String?) {
            guard let url, !url.contains("{{"), urls.count < limit, !urls.contains(url) else { return }
            urls.append(url)
        }
        let texts = PopupV3Texts.current
        for row in design.rows {
            add(row.backgroundImage)
            for element in row.cells.flatMap(\.elements) {
                switch element.type {
                case "image":
                    let spec = PopupV3ImageSpec(element, texts: texts)
                    if !spec.hidden { add(spec.url) }
                case "close":
                    let spec = PopupV3CloseSpec(element, texts: texts)
                    if spec.mode == .image { add(spec.imageUrl) }
                case "slide":
                    PopupV3SlideSpec(element).slides.forEach { add($0.imageUrl) }
                default:
                    continue
                }
            }
        }
        return urls
    }

    /// Загрузка заранее, с низким приоритетом, без ожидания.
    static func ahead(_ urls: [String], images: PopupsV3ImageLoading) {
        for url in urls where !images.isLoaded(url) {
            images.load(url, lowPriority: true) {}
        }
    }

    /// Ждать картинок показа: `completion` — один раз, когда загрузились все (ошибка — тоже) или
    /// через `timeout`. Все уже в памяти (или картинок нет) — сразу, синхронно.
    static func wait(
        _ urls: [String],
        images: PopupsV3ImageLoading,
        clock: PopupsV3Clock,
        timeout: TimeInterval = PopupsV3Preload.timeout,
        completion: @escaping () -> Void
    ) {
        let pending = urls.filter { !images.isLoaded($0) }
        guard !pending.isEmpty else { return completion() }
        var finished = false
        var remaining = pending.count
        var timer: PopupsV3Timer?
        let finish = {
            guard !finished else { return }
            finished = true
            timer?.cancel()
            completion()
        }
        timer = clock.schedule(after: timeout) { finish() }
        for url in pending {
            images.load(url, lowPriority: false) {
                remaining -= 1
                if remaining == 0 { finish() }
            }
        }
    }
}
