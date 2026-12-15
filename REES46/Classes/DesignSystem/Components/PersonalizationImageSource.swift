import UIKit

/// Картинка компонента: готовая или адрес.
///
/// Сеть — не дело кита: адрес хост грузит сам в `imageLoader` компонента. Пока картинки нет или
/// она не загрузилась, на её месте заглушка кита.
public enum PersonalizationImageSource: Equatable {
    case image(UIImage)
    case url(String)

    /// Ставит картинку в `imageView`; адрес отдаёт загрузчику хоста.
    func show(in imageView: UIImageView, loader: ((UIImageView, String) -> Void)?) {
        switch self {
        case let .image(image):
            imageView.image = image
        case let .url(url):
            // Вью переиспользуется: прошлая картинка не должна в ней мелькнуть.
            imageView.image = nil
            loader?(imageView, url)
        }
    }
}
