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
        if let tabBarController = nav.tabBarController { setTabBar(of: tabBarController, hidden: options.tabBarHidden ?? false, animated: animated) }
    }

    private func setTabBar(of controller: UITabBarController, hidden: Bool, animated: Bool) {
        if #available(iOS 18, *) {
            if controller.isTabBarHidden != hidden { controller.setTabBarHidden(hidden, animated: animated) }
        } else if controller.tabBar.isHidden != hidden {
            controller.tabBar.isHidden = hidden
        }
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
        // A hidden bar turns the back swipe off; these keep it on. On iOS 26 the edge swipe waits for the full-width
        // one to fail, and with UIKit's own delegate that one never gets going while the bar is hidden.
        interactivePopGestureRecognizer?.delegate = self
        if #available(iOS 26, *) { interactiveContentPopGestureRecognizer?.delegate = self }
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
        guard let page = topViewController as? PageHostingController else { return true }
        guard page.swipeBack else { return false }
        // A page that keeps its width for itself still goes back from the edge. With the bar hidden only the
        // full-width swipe starts at all (iOS 26), so it stands in for the edge one: from where the finger came down.
        if #available(iOS 26, *), gesture === interactiveContentPopGestureRecognizer, !page.fullSwipeBack {
            return touchDown <= Self.edgeWidth
        }
        return true
    }

    /// How far in from the leading edge the finger came down, for the edge check above.
    private var touchDown: CGFloat = 0

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let x = touch.location(in: view).x
        touchDown = view.effectiveUserInterfaceLayoutDirection == .rightToLeft ? view.bounds.width - x : x
        return true
    }

    /// A swipe that starts at the edge goes back before a scroll view under it gets it: a sideways pager on its first
    /// page would otherwise just bounce.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard isBackSwipe(gesture), other.view is UIScrollView, other is UIPanGestureRecognizer else { return false }
        return touchDown <= Self.edgeWidth
    }

    private func isBackSwipe(_ gesture: UIGestureRecognizer) -> Bool {
        if gesture === interactivePopGestureRecognizer { return true }
        if #available(iOS 26, *) { return gesture === interactiveContentPopGestureRecognizer }
        return false
    }

    /// How far in from the leading edge a back swipe may start on a page without `fullWidth`.
    static let edgeWidth: CGFloat = 24

    /// The full-width back swipe (iOS 26) follows the top page's `.swipeBack`; `gestureRecognizerShouldBegin` keeps it to the edge without `fullWidth`.
    func updateGestures() {
        guard #available(iOS 26, *), let page = topViewController as? PageHostingController else { return }
        interactiveContentPopGestureRecognizer?.isEnabled = page.swipeBack
    }
}
#endif
