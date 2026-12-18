import UIKit

/// Показы подключаемого экрана кита — избранного, подписок, главной кабинета: экран вошёл в окно.
///
/// Вошёл посреди перехода view controller'ов — push, pop, интерактивный свайп «назад» — показом
/// считается только завершённый и не отменённый переход: отменённый свайп оставляет на экране
/// верхний контроллер, а нижний, на время жеста вставленный в окно, так и не был показан. Без
/// перехода — показ сразу.
final class KitScreenShows {

    /// Переход, посреди которого вид вошёл в окно: у ближайшего view controller (он отдаёт и переход
    /// родителя — навигации, вкладок). Тесты подставляют свой.
    var transition: (UIView) -> UIViewControllerTransitionCoordinator? = KitScreenShows.transition(of:)

    /// Показ ждёт конца перехода.
    private(set) var isPending = false

    /// Номер входа в окно: показ по концу перехода — только у последнего входа.
    private var entry = 0

    /// Вид вошёл в окно: `shown` — сразу без перехода, иначе по концу неотменённого перехода, если
    /// вид всё ещё в окне.
    func entered(_ view: UIView, shown: @escaping () -> Void) {
        entry += 1
        let current = entry
        guard let coordinator = transition(view) else {
            isPending = false
            return shown()
        }
        isPending = true
        var settled = false
        let settle: (Bool) -> Void = { [weak self, weak view] cancelled in
            guard !settled else { return }
            settled = true
            guard let self, current == self.entry else { return }
            self.isPending = false
            guard !cancelled, view?.window != nil else { return }
            shown()
        }
        let queued = coordinator.animate(alongsideTransition: nil) { context in
            settle(context.isCancelled)
        }
        // Переход блок не принял — показ сразу, как без перехода.
        if !queued { settle(false) }
    }

    /// Вид ушёл из окна: показ, ждущий конца перехода, не состоится.
    func left() {
        entry += 1
        isPending = false
    }

    /// Переход ближайшего view controller вида; `nil` — перехода нет или вид не под контроллером.
    static func transition(of view: UIView) -> UIViewControllerTransitionCoordinator? {
        var responder = view.next
        while let current = responder {
            if let controller = current as? UIViewController {
                return controller.transitionCoordinator
            }
            responder = current.next
        }
        return nil
    }
}
