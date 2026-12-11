#if canImport(UIKit)
import SwiftUI
import UIKit

/// The hosting controller of one page: puts the navigator in the page's environment and applies what the page asks
/// of its bar, back swipe and status bar (`PageOptions`).
final class PageHostingController: UIHostingController<AnyView> {
    let entry: Navigator.Entry?
    private(set) weak var navigator: Navigator?

    private(set) var options = PageOptions() {
        didSet { if options != oldValue { apply(animated: true) } }
    }

    init(content: AnyView, entry: Navigator.Entry?, navigator: Navigator) {
        self.entry = entry
        self.navigator = navigator
        let box = Box()
        super.init(rootView: AnyView(
            PageRoot(content: content, shared: navigator.shared)
                .environment(\.navigator, navigator)
                .onPreferenceChange(PageOptionsKey.self) { options in
                    MainActor.assumeIsolated { box.page?.options = options }
                }
        ))
        box.page = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        apply(animated: animated)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { options.statusBar ?? .default }

    var barHidden: Bool { options.barHidden ?? navigator?.shared.barHiddenByDefault ?? true }
    var swipeBack: Bool { options.swipeBack ?? true }
    var fullSwipeBack: Bool { options.fullSwipeBack ?? true }

    private func apply(animated: Bool) {
        navigationItem.title = options.title
        guard let nav = navigationController, nav.topViewController === self else { return }
        if nav.isNavigationBarHidden != barHidden { nav.setNavigationBarHidden(barHidden, animated: animated) }
        setNeedsStatusBarAppearanceUpdate()
        (nav as? RouterNavigationController)?.updateGestures()
    }

    @MainActor private final class Box { weak var page: PageHostingController? }
}

/// A page's view, in what `Navigator.wrapPages` gave.
private struct PageRoot: View {
    let content: AnyView
    let shared: Shared
    var body: some View {
        if let wrap = shared.wrap { wrap(content) } else { content }
    }
}

/// The navigation controller of one stack: reports UIKit's own changes (the back swipe, a swipe-down dismiss) to its
/// navigator and keeps the back swipe working with the bar hidden.
final class RouterNavigationController: UINavigationController, UINavigationControllerDelegate, UIGestureRecognizerDelegate {
    weak var navigator: Navigator?

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        // A hidden bar turns the edge swipe off; this keeps it on.
        interactivePopGestureRecognizer?.delegate = self
    }

    override var childForStatusBarStyle: UIViewController? { topViewController }
    override var childForStatusBarHidden: UIViewController? { topViewController }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil && navigator?.parent != nil { navigator?.didDismiss() }
    }

    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        if let page = viewController as? PageHostingController, navigationController.isNavigationBarHidden != page.barHidden {
            navigationController.setNavigationBarHidden(page.barHidden, animated: animated)
        }
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        navigator?.sync()
        updateGestures()
    }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard viewControllers.count > 1, transitionCoordinator == nil else { return false }
        return (topViewController as? PageHostingController)?.swipeBack ?? true
    }

    /// The full-width back swipe (iOS 26) follows the top page's `.swipeBack`.
    func updateGestures() {
        guard #available(iOS 26, *), let page = topViewController as? PageHostingController else { return }
        interactiveContentPopGestureRecognizer?.isEnabled = page.swipeBack && page.fullSwipeBack
    }
}
#endif
