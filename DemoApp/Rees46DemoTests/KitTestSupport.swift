import XCTest
import REES46

/// What the tests of the kit's components share: the colours in both themes, the views of a kind
/// in a tree, and a layout of a component at its own size.
enum KitTest {

    static let light = UITraitCollection(userInterfaceStyle: .light)
    static let dark = UITraitCollection(userInterfaceStyle: .dark)

    /// `#RRGGBBAA`.
    static func hex(_ color: UIColor, _ traits: UITraitCollection) -> String {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()), Int((a * 255).rounded()))
    }

    /// The views of the kind in the tree, in the order of their drawing.
    static func views<T: UIView>(_ type: T.Type, in root: UIView) -> [T] {
        root.subviews.flatMap { subview -> [T] in
            (subview as? T).map { [$0] + views(type, in: subview) } ?? views(type, in: subview)
        }
    }

    /// The same, without what is hidden itself or sits in something hidden.
    static func visible<T: UIView>(_ type: T.Type, in root: UIView) -> [T] {
        views(type, in: root).filter { view in
            var current: UIView? = view
            while let shown = current, shown !== root {
                if shown.isHidden { return false }
                current = shown.superview
            }
            return true
        }
    }

    static func texts(in root: UIView) -> [String] {
        visible(UILabel.self, in: root).compactMap { $0.attributedText?.string }
    }

    static func label(_ text: String, in root: UIView) -> UILabel? {
        visible(UILabel.self, in: root).first { $0.attributedText?.string == text }
    }

    /// Lays the component out alone at its own size, or at the given width.
    @discardableResult
    static func fit(_ view: UIView, width: CGFloat? = nil, height: CGFloat? = nil) -> CGSize {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 1000, height: 2000))
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor)
        ])
        if let width { view.widthAnchor.constraint(equalToConstant: width).isActive = true }
        if let height { view.heightAnchor.constraint(equalToConstant: height).isActive = true }
        let smallest = [view.widthAnchor.constraint(equalToConstant: 0), view.heightAnchor.constraint(equalToConstant: 0)]
        for constraint in smallest {
            // Weaker than a hugging: the component keeps its own size and no more.
            constraint.priority = UILayoutPriority(10)
            constraint.isActive = true
        }
        container.layoutIfNeeded()
        hold(container, for: view)
        return view.bounds.size
    }

    static func frame(_ view: UIView, in root: UIView) -> CGRect {
        view.convert(view.bounds, to: root)
    }

    /// The container of a component under test lives as long as the component does.
    private static func hold(_ container: UIView, for view: UIView) {
        objc_setAssociatedObject(view, &holder, container, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static var holder: UInt8 = 0
}

extension XCTestCase {

    /// The colour is the token in the light and in the dark theme.
    func assertColor(_ color: UIColor?, _ token: UIColor, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        guard let color else { return XCTFail("no colour \(message)", file: file, line: line) }
        XCTAssertEqual(KitTest.hex(color, KitTest.light), KitTest.hex(token, KitTest.light), "light \(message)", file: file, line: line)
        XCTAssertEqual(KitTest.hex(color, KitTest.dark), KitTest.hex(token, KitTest.dark), "dark \(message)", file: file, line: line)
    }

    /// The label has the size, the line height, the weight and the colour.
    func assertText(
        _ label: UILabel?, _ size: CGFloat, _ lineHeight: CGFloat, _ weight: UIFont.Weight, _ color: UIColor,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        guard let text = label?.attributedText, text.length > 0 else { return XCTFail("no text", file: file, line: line) }
        let attributes = text.attributes(at: 0, effectiveRange: nil)
        let expected = UIFont.systemFont(ofSize: size, weight: weight)
        XCTAssertEqual(attributes[.font] as? UIFont, expected, file: file, line: line)
        XCTAssertEqual((attributes[.paragraphStyle] as? NSParagraphStyle)?.minimumLineHeight, lineHeight, file: file, line: line)
        assertColor(attributes[.foregroundColor] as? UIColor, color, file: file, line: line)
    }
}

/// A view controller transition a kit screen enters the window in, ended by the test: `finish()` as a
/// completed push or pop, `cancel()` as a back swipe let go before the end.
final class FakeTransition: NSObject, UIViewControllerTransitionCoordinator {

    /// What `animate(alongsideTransition:completion:)` answers; `false` — the transition takes no block.
    var takesBlocks = true
    private var completions: [(UIViewControllerTransitionCoordinatorContext) -> Void] = []

    /// The completions waiting for the end.
    var waiting: Int { completions.count }

    func finish() { end(cancelled: false) }
    func cancel() { end(cancelled: true) }

    private func end(cancelled: Bool) {
        isCancelled = cancelled
        let ending = completions
        completions.removeAll()
        ending.forEach { $0(self) }
    }

    func animate(
        alongsideTransition animation: ((UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((UIViewControllerTransitionCoordinatorContext) -> Void)?
    ) -> Bool {
        guard takesBlocks else { return false }
        completion.map { completions.append($0) }
        return true
    }

    func animateAlongsideTransition(
        in view: UIView?,
        animation: ((UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((UIViewControllerTransitionCoordinatorContext) -> Void)?
    ) -> Bool {
        animate(alongsideTransition: animation, completion: completion)
    }

    func notifyWhenInteractionEnds(_ handler: @escaping (UIViewControllerTransitionCoordinatorContext) -> Void) {}
    func notifyWhenInteractionChanges(_ handler: @escaping (UIViewControllerTransitionCoordinatorContext) -> Void) {}

    private(set) var isCancelled = false
    let isAnimated = true
    let presentationStyle = UIModalPresentationStyle.none
    let initiallyInteractive = true
    let isInterruptible = false
    let isInteractive = true
    let transitionDuration: TimeInterval = 0.35
    let percentComplete: CGFloat = 0.3
    let completionVelocity: CGFloat = 1
    let completionCurve = UIView.AnimationCurve.easeInOut
    let containerView = UIView()
    let targetTransform = CGAffineTransform.identity
    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? { nil }
    func view(forKey key: UITransitionContextViewKey) -> UIView? { nil }
}

/// A real navigation whose pop the test drives as a back swipe: a slide of its own, interactive while
/// `interactive` is on — `swipe.update(_:)`, then `swipe.cancel()` or `swipe.finish()`.
final class SwipeBackNavigation: NSObject, UINavigationControllerDelegate {

    var interactive = false
    private(set) var swipe: UIPercentDrivenInteractiveTransition?

    func navigationController(
        _ navigationController: UINavigationController,
        animationControllerFor operation: UINavigationController.Operation,
        from fromVC: UIViewController,
        to toVC: UIViewController
    ) -> UIViewControllerAnimatedTransitioning? {
        operation == .pop ? Slide() : nil
    }

    func navigationController(
        _ navigationController: UINavigationController,
        interactionControllerFor animationController: UIViewControllerAnimatedTransitioning
    ) -> UIViewControllerInteractiveTransitioning? {
        guard interactive else { return nil }
        let swipe = UIPercentDrivenInteractiveTransition()
        self.swipe = swipe
        return swipe
    }

    /// The top screen slides off to the right over the one under it; a cancelled slide takes the one
    /// under it out of the window again, as the system's back swipe does.
    private final class Slide: NSObject, UIViewControllerAnimatedTransitioning {

        func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval { 0.2 }

        func animateTransition(using context: UIViewControllerContextTransitioning) {
            guard let from = context.view(forKey: .from), let to = context.view(forKey: .to),
                  let toController = context.viewController(forKey: .to) else {
                return context.completeTransition(!context.transitionWasCancelled)
            }
            to.frame = context.finalFrame(for: toController)
            context.containerView.insertSubview(to, belowSubview: from)
            UIView.animate(withDuration: 0.2, delay: 0, options: .curveLinear, animations: {
                from.frame.origin.x = context.containerView.bounds.width
            }, completion: { _ in
                let cancelled = context.transitionWasCancelled
                if cancelled { to.removeFromSuperview() }
                context.completeTransition(!cancelled)
            })
        }
    }
}

extension XCTestCase {

    /// Runs the main loop until `condition` holds, for at most `seconds`.
    @discardableResult
    func spin(until condition: () -> Bool, seconds: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        return condition()
    }
}
