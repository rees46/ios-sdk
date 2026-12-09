import AVFoundation
import UIKit

/// Видео-превью кампании в ленте (`avatar_video`, `avatar_video.md`; `stories-avatar` веба): mp4
/// без звука, по кругу, внутри круга обложки. Лежит поверх картинки `avatar`, которая служит
/// постером: до первого кадра, при ошибке и когда видео играть нельзя слой скрыт.
///
/// Играет, только пока `isOnScreen` (это решает лента) и можно: не включено «Уменьшение движения»
/// (Reduce Motion), сеть не медленная — Low Data Mode, 2G или 3G (`PersonalizationStoryNetwork`).
/// Вне экрана плеер освобождается: плееров не больше, чем видимых превью. Ролик качается в
/// дисковый кэш роликов сторис (`PersonalizationStoryVideos`): вернувшееся превью играет из кэша.
///
/// Аудиосессию не трогает: плеер без звука, звуковые дорожки ролика выключаются до старта.
/// Ролик, который не сыграл, до перезапуска приложения показывается постером.
final class PersonalizationStoryAvatarVideo: UIView {

    /// Включено «Уменьшение движения»; подменяется в тестах.
    static var reducesMotion: () -> Bool = { UIAccessibility.isReduceMotionEnabled }
    /// Сеть медленная для видео-превью; подменяется в тестах.
    static var isSlowNetwork: () -> Bool = { PersonalizationStoryNetwork.isSlowForPreview() }
    /// Ассет ролика и то, что надо держать, пока он жив (загрузчик); подменяется в тестах.
    static var makeAsset: (String) -> (asset: AVURLAsset, keeper: AnyObject?)? = { url in
        PersonalizationStoryVideos.shared.asset(for: url).map { ($0.asset, $0.loader) }
    }

    /// Ролики, которые не сыграли (адрес не тот, формат, сеть): дальше — постер.
    private(set) static var failed = Set<String>()

    /// Можно ли играть видео-превью сейчас: не просят меньше движения и сеть не медленная.
    static var isAllowed: Bool {
        !reducesMotion() && !isSlowNetwork()
    }

    override class var layerClass: AnyClass { AVPlayerLayer.self }

    private var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }

    /// Ссылка на mp4; `nil` — превью без видео.
    var url: String? {
        didSet {
            guard url != oldValue else { return }
            stop()
            update()
        }
    }

    /// Превью на экране (ленту видно, приложение не в фоне).
    var isOnScreen = false {
        didSet {
            guard isOnScreen != oldValue else { return }
            update()
        }
    }

    /// Плеер есть, пока превью на экране и видео можно играть.
    private(set) var player: AVPlayer?
    private var keeper: AnyObject?
    private var statusObservation: NSKeyValueObservation?
    private var readyObservation: NSKeyValueObservation?
    private var tokens: [NSObjectProtocol] = []

    /// Первый кадр на слое: постер закрыт видео.
    var isShowingVideo: Bool { !isHidden }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        tokens.forEach(NotificationCenter.default.removeObserver)
    }

    private func setup() {
        isHidden = true
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        playerLayer?.videoGravity = .resizeAspectFill
        readyObservation = playerLayer?.observe(\.isReadyForDisplay, options: [.new]) { [weak self] layer, _ in
            let ready = layer.isReadyForDisplay
            DispatchQueue.main.async { self?.showVideo(ready) }
        }
    }

    /// Проверить заново, играть ли: экран, Reduce Motion, сеть.
    func update() {
        let play = isOnScreen && url.map { !Self.failed.contains($0) } == true && Self.isAllowed
        if play {
            start()
        } else {
            stop()
        }
    }

    private func start() {
        guard player == nil, let url else { return }
        guard let made = Self.makeAsset(url) else {
            fail(url)
            return
        }
        keeper = made.keeper
        let item = AVPlayerItem(asset: made.asset)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.actionAtItemEnd = .none
        self.player = player
        playerLayer?.player = player

        // Играть — когда ролик готов и звуковые дорожки выключены: так плеер не трогает чужой звук.
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            DispatchQueue.main.async { self?.itemStatusChanged(item, url: url) }
        }
        let center = NotificationCenter.default
        tokens = [
            center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak player] _ in
                player?.seek(to: .zero)
                player?.play()
            },
            center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                self?.fail(url)
            }
        ]
    }

    private func itemStatusChanged(_ item: AVPlayerItem, url: String) {
        guard let player, player.currentItem === item else { return }
        switch item.status {
        case .readyToPlay:
            for track in item.tracks where track.assetTrack?.mediaType == .audio {
                track.isEnabled = false
            }
            if player.rate == 0 { player.play() }
        case .failed:
            fail(url)
        default:
            break
        }
    }

    private func showVideo(_ ready: Bool) {
        isHidden = !(ready && player != nil)
    }

    private func fail(_ url: String) {
        Self.failed.insert(url)
        stop()
    }

    /// Плеер освобождается, виден постер.
    func stop() {
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens = []
        statusObservation = nil
        player?.pause()
        playerLayer?.player = nil
        player = nil
        keeper = nil
        isHidden = true
    }

    /// Для тестов: забыть ролики, которые не сыграли.
    static func resetFailed() {
        failed = []
    }
}
