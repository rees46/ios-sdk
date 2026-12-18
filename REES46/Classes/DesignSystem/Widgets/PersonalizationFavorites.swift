import Foundation

/// Избранное покупателя — хранилище на устройстве, одно на магазин на весь процесс:
/// `PersonalizationFavorites.of(sdk)`.
///
/// Прямого метода «список избранного» в API нет, поэтому источник правды — устройство. Каждый
/// товар — снимок карточки (`PersonalizationProduct`, всё, что рисует карточка), время
/// добавления и происхождение: добавлен здесь (`local`) или пришёл с сервера (`server`) — из
/// блока рекомендаций с алгоритмом «Избранное», который зовёт `PersonalizationFavoritesScreen`.
/// Порядок: новые добавления сверху, товары с сервера — после всех имеющихся, в порядке ответа.
///
/// События: `add` — `tracking.addToFavorites` (`wish`), `remove` — `tracking.removeFromFavorites`
/// (`remove_wish`); повтор того же состояния ничего не шлёт. Полную синхронизацию (`full_wish`)
/// хранилище не шлёт никогда: она удалила бы на сервере товары, которых это устройство не знает
/// (добавлены на другом устройстве, закончились). Слияние с ответом сервера событий не шлёт.
///
/// Удалённый товар оставляет метку на 30 дней (не больше 500, старые вытесняются): сервер мог
/// ещё не обработать `remove_wish`, и слияние такой товар не возвращает. Повторное добавление
/// снимает метку.
///
/// Всё хранится в разделе магазина на устройстве, тем же механизмом, что остальное SDK; битые
/// данные выбрасываются со строкой в лог. `deleteUserCredentials()` стирает избранное магазина
/// вместе с метками удаления, как историю поиска кита: они принадлежали удалённому покупателю.
/// Подписчики (`observe`) узнают об изменениях на главной очереди и получают список, каким он стал
/// к моменту доставки: последний полученный — всегда текущий. Методы можно звать с любой очереди.
public final class PersonalizationFavorites {

    /// Откуда товар в избранном.
    public enum Origin: String {
        /// Добавлен на этом устройстве.
        case local
        /// Пришёл с сервера — из блока рекомендаций «Избранное».
        case server
    }

    /// Товар в избранном.
    public struct Item {
        public let id: String
        /// Снимок карточки товара; подписи кнопки в нём нет — её ставит экран.
        public let product: PersonalizationProduct
        /// Когда товар попал в избранное, мс с 1970 года.
        public let addedAt: Int64
        public let origin: Origin

        public init(id: String, product: PersonalizationProduct, addedAt: Int64, origin: Origin) {
            self.id = id
            self.product = product
            self.addedAt = addedAt
            self.origin = origin
        }
    }

    /// Сколько живёт метка удаления.
    static let removalLifetime: TimeInterval = 30 * 24 * 60 * 60
    /// Сколько меток удаления хранится; старые вытесняются.
    static let maxRemovals = 500
    /// Ключ в разделе магазина.
    static let storageKey = "personalization.ui.favorites"

    let shopId: String
    private let defaults: UserDefaults
    private let key: String
    private let now: () -> Date

    private let lock = NSLock()
    private var entries: [Item] = []
    /// Метки удаления: id → когда удалён, мс.
    private var removals: [String: Int64] = [:]
    private var listeners: [(token: Int, call: ([Item]) -> Void)] = []
    private var nextToken = 0
    /// Номер изменения списка и номер того, что уже доставлено подписчикам.
    private var version = 0
    private var deliveredVersion = 0
    /// Сколько раз хранилище стёрли (`deleteUserCredentials`).
    private var wipes = 0
    /// Инстанс SDK, через который уходят события: последний, с которым хранилище взяли.
    private weak var sdkObject: AnyObject?
    private var sdkValue: PersonalizationSDK?

    /// - Parameters:
    ///   - defaults: раздел магазина.
    ///   - keyScope: чем помечены ключи магазина в разделе, общем для нескольких магазинов.
    ///   - now: часы; тесты подставляют свои.
    init(shopId: String, defaults: UserDefaults, keyScope: String? = nil, now: @escaping () -> Date = Date.init) {
        self.shopId = shopId
        self.defaults = defaults
        self.key = StoragePartition.scoped(Self.storageKey, keyScope)
        self.now = now
        load()
    }

    // MARK: - Чтение

    /// Товары по порядку: новые добавления сверху, пришедшие с сервера — в конце.
    public var items: [Item] {
        lock.lock(); defer { lock.unlock() }
        return entries
    }

    public var ids: Set<String> {
        lock.lock(); defer { lock.unlock() }
        return Set(entries.map(\.id))
    }

    public func contains(_ id: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return entries.contains { $0.id == id }
    }

    /// Метки удаления: id → когда удалён, мс.
    var removedIds: [String: Int64] {
        lock.lock(); defer { lock.unlock() }
        return removals
    }

    // MARK: - Изменения

    /// Добавить товар наверх списка и отправить `wish`. Товар уже в избранном — обновляется его
    /// снимок, место и события остаются. Товар без id не добавляется.
    public func add(_ product: PersonalizationProduct) {
        let id = product.id
        guard !id.isEmpty else { return }
        let snapshot = product.with(actionText: nil)
        lock.lock()
        let added: Bool
        let changed: Bool
        if let index = entries.firstIndex(where: { $0.id == id }) {
            let old = entries[index]
            added = false
            changed = !Self.sameSnapshot(old.product, snapshot)
            if changed {
                entries[index] = Item(id: id, product: snapshot, addedAt: old.addedAt, origin: old.origin)
            }
        } else {
            added = true
            changed = true
            entries.insert(Item(id: id, product: snapshot, addedAt: nowMillis, origin: .local), at: 0)
            removals[id] = nil
        }
        let notifies = finishChange(changed)
        lock.unlock()
        if notifies { notify() }
        if added { track { $0.addToFavorites(itemId: id) } }
    }

    /// Убрать товар, оставить метку удаления и отправить `remove_wish`. Товара нет — ничего.
    public func remove(_ id: String) {
        lock.lock()
        guard let index = entries.firstIndex(where: { $0.id == id }) else {
            lock.unlock()
            return
        }
        entries.remove(at: index)
        removals[id] = nowMillis
        let notifies = finishChange(true)
        lock.unlock()
        if notifies { notify() }
        track { $0.removeFromFavorites(itemId: id) }
    }

    /// Сердце карточки: `true` — `add`, `false` — `remove`.
    public func set(_ product: PersonalizationProduct, favorite: Bool) {
        if favorite { add(product) } else { remove(product.id) }
    }

    /// Подписка на изменения: `listener` получает список на главной очереди — каким он стал к
    /// доставке. Несколько изменений подряд с других очередей могут прийти одним вызовом; последний
    /// вызов — всегда текущий список. Отписка — `cancel()` результата.
    @discardableResult
    public func observe(_ listener: @escaping ([Item]) -> Void) -> Cancellable {
        lock.lock()
        nextToken += 1
        let token = nextToken
        listeners.append((token, listener))
        lock.unlock()
        return Cancellable { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.listeners.removeAll { $0.token == token }
            self.lock.unlock()
        }
    }

    // MARK: - Слияние с сервером

    /// Слить с избранным товары с сервера — ответ блока «Избранное» (его зовёт
    /// `PersonalizationFavoritesScreen`) или своё серверное избранное хоста.
    ///
    /// Каждый товар по порядку:
    /// 1. есть метка удаления — пропускается: сервер мог ещё не обработать `remove_wish`;
    /// 2. уже в избранном — получает свежий снимок (цена, старая цена и скидка — из ответа;
    ///    название, картинка, бренд, рейтинг и ссылки — из ответа, если они там есть) и остаётся
    ///    на своём месте;
    /// 3. иначе — встаёт в конец списка с происхождением `server`.
    ///
    /// Товары без id пропускаются. Локальные товары, которых в ответе нет, остаются: блок отдаёт
    /// только то, что в наличии, без корзины и купленного, не больше 100, — он дополняет список, но
    /// не урезает его. Событий слияние не шлёт: ни `wish`, ни `full_wish`.
    public func merge(_ products: [PersonalizationProduct]) {
        merge(products, unlessWipedSince: nil)
    }

    /// Поколение хранилища: меняется с каждым стиранием (`deleteUserCredentials`). Экран запоминает
    /// его перед запросом блока «Избранное»: ответ пришёл после стирания — он про удалённого
    /// покупателя и не сливается.
    var generation: Int {
        lock.lock(); defer { lock.unlock() }
        return wipes
    }

    /// `merge`, если с `generation` хранилище не стирали; стёрли — ничего и `false`. Проверка и
    /// слияние — под одним замком: стирание между ними не вклинится.
    @discardableResult
    func merge(_ products: [PersonalizationProduct], unlessWipedSince generation: Int?) -> Bool {
        lock.lock()
        if let generation, generation != wipes {
            lock.unlock()
            return false
        }
        pruneRemovals()
        var changed = false
        for product in products where !product.id.isEmpty {
            let id = product.id
            if removals[id] != nil { continue }
            if let index = entries.firstIndex(where: { $0.id == id }) {
                let old = entries[index]
                let fresh = Self.refreshed(old.product, with: product)
                if !Self.sameSnapshot(fresh, old.product) {
                    entries[index] = Item(id: id, product: fresh, addedAt: old.addedAt, origin: old.origin)
                    changed = true
                }
            } else {
                entries.append(Item(id: id, product: product.with(actionText: nil), addedAt: nowMillis, origin: .server))
                changed = true
            }
        }
        let notifies = finishChange(changed)
        lock.unlock()
        if notifies { notify() }
        return true
    }

    /// Снимок, обновлённый ответом сервера: цена, старая цена и скидка — как в ответе (нет старой
    /// цены — скидка кончилась); название, картинка, бренд, рейтинг и ссылки — из ответа, если они
    /// там есть, иначе прежние.
    static func refreshed(_ old: PersonalizationProduct, with server: PersonalizationProduct) -> PersonalizationProduct {
        PersonalizationProduct(
            id: old.id,
            name: server.name.isEmpty ? old.name : server.name,
            price: server.price.isEmpty ? old.price : server.price,
            imageUrl: server.imageUrl ?? old.imageUrl,
            brand: server.brand ?? old.brand,
            ratingValue: server.ratingValue ?? old.ratingValue,
            reviews: server.ratingValue == nil ? old.reviews : server.reviews,
            oldPrice: server.oldPrice,
            discount: server.discount,
            actionText: nil,
            url: server.url ?? old.url,
            deeplink: server.deeplink ?? old.deeplink
        )
    }

    // MARK: - Стирание

    /// `deleteUserCredentials`: избранное и метки удаления принадлежали удалённому покупателю.
    /// Список пустеет без событий, подписчики слышат пустой список, ключ уходит с устройства,
    /// `generation` меняется — даже у пустого хранилища.
    func wipe() {
        lock.lock()
        let changed = !entries.isEmpty
        entries.removeAll()
        removals.removeAll()
        defaults.removeObject(forKey: key)
        wipes += 1
        if changed { version += 1 }
        lock.unlock()
        if changed { notify() }
    }

    /// Одинаковы ли снимки двух товаров (подпись кнопки не в счёт).
    static func sameSnapshot(_ lhs: PersonalizationProduct, _ rhs: PersonalizationProduct) -> Bool {
        StoredProduct(lhs) == StoredProduct(rhs)
    }

    // MARK: - Внутреннее

    private var nowMillis: Int64 {
        Int64((now().timeIntervalSince1970 * 1000).rounded())
    }

    /// Под замком: изменение записывается на устройство и получает номер; `false` — ничего не
    /// поменялось, подписчикам сказать нечего.
    private func finishChange(_ changed: Bool) -> Bool {
        guard changed else { return false }
        pruneRemovals()
        save()
        version += 1
        return true
    }

    /// Под замком: метки старше 30 дней уходят, из оставшихся — не больше 500 самых новых.
    private func pruneRemovals() {
        let oldest = nowMillis - Int64(Self.removalLifetime * 1000)
        removals = removals.filter { $0.value >= oldest }
        guard removals.count > Self.maxRemovals else { return }
        let kept = removals.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(Self.maxRemovals)
        removals = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
    }

    /// Подписчикам — на главной очереди и список, каким он стал к доставке, а не каким был при
    /// изменении: доставка с фоновой очереди приходит позже, и захваченный список мог бы оказаться
    /// старше уже доставленного.
    private func notify() {
        MainThread.run { self.deliver() }
    }

    /// На главной очереди: текущий список тем, кто подписан сейчас, если его ещё не доставляли.
    private func deliver() {
        lock.lock()
        guard version > deliveredVersion else {
            lock.unlock()
            return
        }
        let current = version
        deliveredVersion = current
        let items = entries
        let calls = listeners.map(\.call)
        lock.unlock()
        for call in calls {
            call(items)
            // Подписчик поменял список: новый уже доставлен всем, этот дальше не идёт.
            lock.lock()
            let stale = version != current
            lock.unlock()
            if stale { return }
        }
    }

    private func track(_ send: @escaping (TrackingAPI) -> Void) {
        lock.lock()
        let sdk = (sdkObject as? PersonalizationSDK) ?? sdkValue
        lock.unlock()
        guard let sdk else {
            SdkLogger.area(.ui, .warning, "favorites: no SDK instance to send the event with", shopId: shopId)
            return
        }
        send(sdk.tracking)
    }

    /// Инстанс, через который уходят события.
    func bind(_ sdk: PersonalizationSDK) {
        lock.lock(); defer { lock.unlock() }
        if type(of: sdk) is AnyClass {
            sdkObject = sdk as AnyObject
            sdkValue = nil
        } else {
            sdkObject = nil
            sdkValue = sdk
        }
    }
}

// MARK: - Одно на магазин

extension PersonalizationFavorites {

    private static let storesLock = NSLock()
    private static var stores: [String: PersonalizationFavorites] = [:]

    /// Избранное магазина `sdk`: одно на магазин на весь процесс. События уходят через `sdk` —
    /// последний инстанс, с которым хранилище взяли.
    public static func of(_ sdk: PersonalizationSDK) -> PersonalizationFavorites {
        storesLock.lock()
        let store: PersonalizationFavorites
        if let existing = stores[sdk.shopId] {
            store = existing
        } else {
            store = make(for: sdk)
            stores[sdk.shopId] = store
        }
        storesLock.unlock()
        store.bind(sdk)
        return store
    }

    /// Хранилище в разделе магазина: том же, где SDK держит свои данные.
    private static func make(for sdk: PersonalizationSDK) -> PersonalizationFavorites {
        if let simple = sdk as? SimplePersonalizationSDK {
            return PersonalizationFavorites(shopId: sdk.shopId, defaults: simple.storage.partition, keyScope: simple.storage.keyScope)
        }
        let storageKey = StoragePartition.storageKey(ofShop: sdk.shopId)
        return PersonalizationFavorites(
            shopId: sdk.shopId,
            defaults: StoragePartition.store(ofShop: sdk.shopId),
            keyScope: StoragePartition.keyScope(shopId: sdk.shopId, storageKey: storageKey)
        )
    }

    /// `deleteUserCredentials` магазина: избранное его покупателя стирается вместе с метками
    /// удаления — и у хранилища, которое уже взяли (живой экран показывает пустое состояние), и на
    /// устройстве, если его ещё не брали. Событий нет.
    static func forget(shopId: String, defaults: UserDefaults, keyScope: String?) {
        storesLock.lock()
        let store = stores[shopId]
        storesLock.unlock()
        store?.wipe()
        defaults.removeObject(forKey: StoragePartition.scoped(storageKey, keyScope))
    }

    /// Тесты: своё хранилище магазина вместо раздела на устройстве; `nil` — забыть.
    static func use(_ store: PersonalizationFavorites?, forShop shopId: String) {
        storesLock.lock(); defer { storesLock.unlock() }
        stores[shopId] = store
    }
}

// MARK: - Хранение

private extension PersonalizationFavorites {

    /// Снимок карточки в JSON. Подписи кнопки нет: её ставит экран.
    struct StoredProduct: Codable, Equatable {
        var id: String
        var name: String
        var price: String
        var imageUrl: String?
        var brand: String?
        var ratingValue: String?
        var reviews: Int
        var oldPrice: String?
        var discount: String?
        var url: String?
        var deeplink: String?

        init(_ product: PersonalizationProduct) {
            id = product.id
            name = product.name
            price = product.price
            imageUrl = product.imageUrl
            brand = product.brand
            ratingValue = product.ratingValue
            reviews = product.reviews
            oldPrice = product.oldPrice
            discount = product.discount
            url = product.url
            deeplink = product.deeplink
        }

        var product: PersonalizationProduct {
            PersonalizationProduct(
                id: id, name: name, price: price, imageUrl: imageUrl, brand: brand,
                ratingValue: ratingValue, reviews: reviews, oldPrice: oldPrice, discount: discount,
                url: url, deeplink: deeplink
            )
        }
    }

    struct StoredItem: Codable {
        var id: String
        var product: StoredProduct
        var addedAt: Int64
        var origin: String
    }

    struct StoredRemoval: Codable {
        var id: String
        var removedAt: Int64
    }

    struct Stored: Encodable {
        var items: [StoredItem]
        var removed: [StoredRemoval]
    }

    /// Под замком: список и метки — одной JSON-строкой.
    func save() {
        let stored = Stored(
            items: entries.map {
                StoredItem(id: $0.id, product: StoredProduct($0.product), addedAt: $0.addedAt, origin: $0.origin.rawValue)
            },
            removed: removals.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
                .map { StoredRemoval(id: $0.key, removedAt: $0.value) }
        )
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        guard let data = try? encoder.encode(stored), let text = String(data: data, encoding: .utf8) else {
            SdkLogger.area(.ui, .warning, "favorites: the list could not be written", shopId: shopId)
            return
        }
        defaults.set(text, forKey: key)
    }

    /// Список и метки с устройства. Нечитаемое целиком — выброшено; битый товар или метка —
    /// только он. Повтор id — первый.
    func load() {
        guard let value = defaults.object(forKey: key) else { return }
        let data = (value as? String)?.data(using: .utf8) ?? (value as? Data)
        guard let data, let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            SdkLogger.area(.ui, .warning, "favorites: the stored list does not read, it is dropped", shopId: shopId)
            defaults.removeObject(forKey: key)
            return
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        var dropped = 0
        var seen = Set<String>()
        for raw in root["items"] as? [Any] ?? [] {
            guard let item: StoredItem = Self.decode(raw, decoder),
                  !item.id.isEmpty, item.product.id == item.id,
                  let origin = Origin(rawValue: item.origin) else {
                dropped += 1
                continue
            }
            guard seen.insert(item.id).inserted else { continue }
            entries.append(Item(id: item.id, product: item.product.product, addedAt: item.addedAt, origin: origin))
        }
        for raw in root["removed"] as? [Any] ?? [] {
            guard let removal: StoredRemoval = Self.decode(raw, decoder), !removal.id.isEmpty else {
                dropped += 1
                continue
            }
            removals[removal.id] = max(removals[removal.id] ?? 0, removal.removedAt)
        }
        // Товар и метка одного id не бывают вместе: товар главнее.
        for item in entries { removals[item.id] = nil }
        pruneRemovals()
        if dropped > 0 {
            SdkLogger.area(.ui, .warning, "favorites: \(dropped) stored entries do not read, they are dropped", shopId: shopId)
            save()
        }
    }

    static func decode<T: Decodable>(_ raw: Any, _ decoder: JSONDecoder) -> T? {
        guard JSONSerialization.isValidJSONObject(raw),
              let data = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }
}
