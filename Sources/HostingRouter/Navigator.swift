#if canImport(UIKit)
import SwiftUI
import UIKit
import Observation

/// One navigation stack, backed by a `UINavigationController`, driven from SwiftUI.
///
/// Every page is a SwiftUI view in a hosting controller of its own, so pushes, pops and the back swipe are UIKit's.
/// Views reach their navigator with `@Environment(\.navigator)`; code with no view (a view model, a push handler)
/// uses `Router`. A sheet or full-screen page gets a navigator of its own (`presented`), so pushes inside it stay in it.
@MainActor @Observable
public final class Navigator {
    /// A page above the root.
    public struct Entry: Identifiable, Equatable {
        public let id: UUID
        /// The route it was opened for; nil for a page pushed as a plain view.
        public let route: (any Route)?

        public static func == (a: Entry, b: Entry) -> Bool { a.id == b.id }
    }

    /// The pages above the root, bottom first. Follows the back swipe and the back button too.
    public private(set) var stack: [Entry] = []
    /// The navigator of the sheet or full-screen page over this one.
    public private(set) var presented: Navigator?
    /// The navigator that presented this one; nil for a root.
    @ObservationIgnored public private(set) weak var parent: Navigator?

    /// The routes on the stack, bottom first (pages pushed as plain views left out).
    public var routes: [any Route] { stack.compactMap(\.route) }
    /// The navigator on screen: the deepest presented one.
    public var top: Navigator { presented?.top ?? self }
    /// The root of the presentation chain.
    public var root: Navigator { parent?.root ?? self }
    /// The tabs this stack is one of (from any page, a sheet's included); nil outside `RouterTabs`.
    public var tabs: TabNavigator? { root.tabOwner }
    @ObservationIgnored weak var tabOwner: TabNavigator?

    @ObservationIgnored let shared: Shared
    @ObservationIgnored private(set) var controller: RouterNavigationController?

    /// A navigator whose first page is `root`. Show it with `RouterStack(navigator)` or `rootViewController`.
    /// The first one made becomes `Router.main`.
    public convenience init<Root: View>(@ViewBuilder root: () -> Root) {
        self.init(shared: Shared(), root: AnyView(root()))
    }

    /// A root navigator on a chain's `shared` (the tabs of a `TabNavigator` share one).
    init(shared: Shared, root: AnyView) {
        self.shared = shared
        install(RouterNavigationController(), root: root)
        if Router.main == nil { Router.main = self }
    }

    /// A navigator with nothing of its own at the bottom, for a stack drawn over the rest of the app: its root page is
    /// see-through, and while nothing is pushed `RouterStack` lets touches through to what is under it.
    public convenience init() {
        self.init { Color.clear }
        isOverlay = true
        controller?.view.backgroundColor = .clear
        controller?.viewControllers.first?.view.backgroundColor = .clear
    }

    /// Made with `init()`: the root page is see-through.
    @ObservationIgnored public private(set) var isOverlay = false

    private init(shared: Shared, parent: Navigator?) {
        self.shared = shared
        self.parent = parent
    }

    /// What a view gets with no `RouterStack` above it: every call does nothing and says so in debug builds.
    static let detached = Navigator(shared: Shared(), parent: nil)

    /// The controller to put on screen when the app's root is UIKit.
    public var rootViewController: UIViewController {
        guard let controller else { preconditionFailure("HostingRouter: a detached navigator has no controller") }
        return controller
    }

    // MARK: Configuration

    /// Pages hide the navigation bar unless they say otherwise (`.routeBar(.visible)`). Default true: most apps that
    /// use this draw their own bars. Shared by the whole presentation chain.
    public var barHiddenByDefault: Bool {
        get { shared.barHiddenByDefault }
        set { shared.barHiddenByDefault = newValue }
    }

    /// Wraps every page in `wrap`. Each page is a hosting controller of its own, so SwiftUI does not carry the
    /// environment of the view around `RouterStack` into it: pass on what pages need here (environment values, tint,
    /// color scheme). Shared by the whole presentation chain.
    public func wrapPages<V: View>(_ wrap: @escaping @MainActor (AnyView) -> V) {
        shared.wrap = { AnyView(wrap($0)) }
    }

    /// Turns a link into the routes it opens; return nil when it isn't yours. Handlers run newest first.
    /// `@RouteMap` types with `path:` pages take one line: `navigator.onOpenURL(AppRoute.init(url:))`.
    public func onOpenURL(_ handler: @escaping @MainActor (URL) -> [any Route]?) {
        shared.linkHandlers.insert(handler, at: 0)
    }

    /// One route per link.
    public func onOpenURL<R: Route>(_ handler: @escaping @MainActor (URL) -> R?) {
        onOpenURL { url in handler(url).map { [$0] } }
    }

    // MARK: Opening

    /// Opens `route` the way it says (`Route.presentation`).
    public func route(to route: some Route, animated: Bool = true) {
        let page = AnyView(route.page)
        switch route.presentation {
        case .push:
            push(page, route: route, zoomSource: nil, animated: animated)
        case .zoom(let source):
            push(page, route: route, zoomSource: source, animated: animated)
        case .sheet(let detents, let grabber):
            present(page, route: route, style: .sheet(detents, grabber), animated: animated)
        case .fullScreen:
            present(page, route: route, style: .fullScreen(zoomSource: nil), animated: animated)
        case .zoomFullScreen(let source):
            present(page, route: route, style: .fullScreen(zoomSource: source), animated: animated)
        case .overFullScreen:
            present(page, route: route, style: .overFullScreen(zoomSource: nil), animated: animated)
        case .zoomOverFullScreen(let source):
            present(page, route: route, style: .overFullScreen(zoomSource: source), animated: animated)
        case .replaceStack:
            replaceStack(with: [(page, route)], animated: animated)
        }
    }

    /// Pushes `route` whatever its own presentation says.
    public func push(_ route: some Route, animated: Bool = true) {
        push(AnyView(route.page), route: route, zoomSource: nil, animated: animated)
    }

    /// Pushes a view that has no route.
    public func push<V: View>(animated: Bool = true, @ViewBuilder _ content: () -> V) {
        push(AnyView(content()), route: nil, zoomSource: nil, animated: animated)
    }

    /// Presents a view that has no route, as a sheet with a stack of its own.
    public func present<V: View>(animated: Bool = true, @ViewBuilder _ content: () -> V) {
        present(AnyView(content()), route: nil, style: .sheet([.large], false), animated: animated)
    }

    /// Everything above the root becomes these routes' pages, in one animation (each pushed whatever its presentation).
    public func setStack(_ routes: [any Route], animated: Bool = true) {
        replaceStack(with: routes.map { (AnyView($0.page), $0) }, animated: animated)
    }

    /// The pages above the root become `routes`. Pages already there for the same routes, bottom up, stay as they are
    /// (with their state); UIKit animates the change as a push or a pop. This is what `RouterStack.path` uses.
    public func setStack<R: Route & Equatable>(_ routes: [R], animated: Bool = true) {
        guard let controller = live() else { return }
        let current = Array(controller.viewControllers.dropFirst())
        var keep = 0
        while keep < current.count, keep < routes.count,
              let route = (current[keep] as? PageHostingController)?.entry?.route as? R, route == routes[keep] {
            keep += 1
        }
        guard keep < current.count || keep < routes.count else { return }
        let built = routes[keep...].map { makePage(AnyView($0.page), entry: Entry(id: UUID(), route: $0)) }
        controller.setViewControllers(Array(controller.viewControllers.prefix(1)) + current.prefix(keep) + built, animated: animated)
        sync()
    }

    // MARK: Going back

    /// Pops the top page; on the root of a presented stack, dismisses the stack instead.
    public func pop(animated: Bool = true) {
        guard let controller = live() else { return }
        if controller.viewControllers.count > 1 { controller.popViewController(animated: animated); sync() }
        else if parent != nil { dismiss(animated: animated) }
    }

    public func popToRoot(animated: Bool = true) {
        live()?.popToRootViewController(animated: animated)
        sync()
    }

    /// Pops back to the topmost page whose route matches. False when none does.
    @discardableResult
    public func popTo(animated: Bool = true, where matches: (any Route) -> Bool) -> Bool {
        guard let controller = live(),
              let page = controller.viewControllers.last(where: { ($0 as? PageHostingController)?.entry?.route.map(matches) ?? false })
        else { return false }
        controller.popToViewController(page, animated: animated)
        sync()
        return true
    }

    /// Pops back to the topmost page for `route`.
    @discardableResult
    public func popTo<R: Route & Equatable>(_ route: R, animated: Bool = true) -> Bool {
        popTo(animated: animated) { ($0 as? R) == route }
    }

    /// Closes this stack when it was presented, or what it presents when it is a root.
    public func dismiss(animated: Bool = true) {
        if let parent { parent.dismissPresented(animated: animated) } else { dismissPresented(animated: animated) }
    }

    /// Closes whatever this navigator presents (and everything over that).
    public func dismissPresented(animated: Bool = true) {
        guard presented != nil, let controller = live() else { return }
        controller.dismiss(animated: animated)
        presented = nil
    }

    // MARK: Links

    /// Opens a link with the `onOpenURL` handlers, on the navigator on screen (in the selected tab, under tabs).
    /// False when no handler took it.
    @discardableResult
    public func open(_ url: URL, animated: Bool = true) -> Bool {
        for handler in root.shared.linkHandlers {
            guard let routes = handler(url) else { continue }
            let target = tabs?.top ?? top
            for (index, route) in routes.enumerated() {
                target.route(to: route, animated: animated && index == routes.count - 1)
            }
            return true
        }
        return false
    }

    // MARK: Internals

    private enum Style {
        case sheet([SheetDetent], Bool)
        case fullScreen(zoomSource: AnyHashable?)
        case overFullScreen(zoomSource: AnyHashable?)
    }

    private func install(_ controller: RouterNavigationController, root: AnyView) {
        self.controller = controller
        controller.navigator = self
        controller.setViewControllers([makePage(root, entry: nil)], animated: false)
    }

    private func live() -> RouterNavigationController? {
        guard let controller else {
            assertionFailure("HostingRouter: no RouterStack above this view")
            return nil
        }
        return controller
    }

    private func push(_ view: AnyView, route: (any Route)?, zoomSource: AnyHashable?, animated: Bool) {
        guard let controller = live() else { return }
        let page = makePage(view, entry: Entry(id: UUID(), route: route))
        if let zoomSource { zoom(page, from: zoomSource) }
        controller.pushViewController(page, animated: animated)
        sync()
    }

    private func replaceStack(with pages: [(AnyView, any Route)], animated: Bool) {
        guard let controller = live() else { return }
        let built = pages.map { makePage($0.0, entry: Entry(id: UUID(), route: $0.1)) }
        controller.setViewControllers(Array(controller.viewControllers.prefix(1)) + built, animated: animated)
        sync()
    }

    private func present(_ view: AnyView, route: (any Route)?, style: Style, animated: Bool) {
        guard let controller = live() else { return }
        // One sheet at a time per stack: a second goes on the one showing.
        if let presented { return presented.present(view, route: route, style: style, animated: animated) }
        let child = Navigator(shared: shared, parent: self)
        let childController = RouterNavigationController()
        child.install(childController, root: view)
        child.rootRoute = route
        switch style {
        case .sheet(let detents, let grabber):
            childController.modalPresentationStyle = .pageSheet
            childController.sheetPresentationController?.detents = detents.map(\.uiKit)
            childController.sheetPresentationController?.prefersGrabberVisible = grabber
        case .fullScreen(let source):
            childController.modalPresentationStyle = .fullScreen
            if let source { zoom(childController, from: source) }
        case .overFullScreen(let source):
            // UIKit keeps the presenting screen in place; clear backgrounds let it show through the page
            childController.modalPresentationStyle = .overFullScreen
            childController.view.backgroundColor = .clear
            childController.viewControllers.first?.view.backgroundColor = .clear
            if let source { zoom(childController, from: source) }
        }
        presented = child
        controller.present(childController, animated: animated)
    }

    /// The route a presented stack was opened for (its root page).
    @ObservationIgnored public private(set) var rootRoute: (any Route)?

    private func zoom(_ page: UIViewController, from source: AnyHashable) {
        guard #available(iOS 18, *) else { return }
        let sources = shared.sources
        page.preferredTransition = .zoom { _ in MainActor.assumeIsolated { sources.view(for: source) } }
    }

    func makePage(_ view: AnyView, entry: Entry?) -> PageHostingController {
        PageHostingController(content: view, entry: entry, navigator: self)
    }

    /// Reads the stack back from the controller after a change UIKit made on its own (a back swipe).
    func sync() {
        guard let controller else { return }
        let entries = controller.viewControllers.dropFirst().compactMap { ($0 as? PageHostingController)?.entry }
        if entries != stack { stack = entries }
    }

    /// The presented stack went away, by `dismiss` or a swipe down.
    func didDismiss() {
        guard let parent, parent.presented === self else { return }
        parent.presented = nil
    }
}

/// What a presentation chain shares: link handlers, zoom sources, defaults.
@MainActor @Observable
final class Shared {
    @ObservationIgnored var linkHandlers: [@MainActor (URL) -> [any Route]?] = []
    @ObservationIgnored var barHiddenByDefault = true
    @ObservationIgnored let sources = SourceViews()
    /// `Navigator.wrapPages`.
    var wrap: (@MainActor (AnyView) -> AnyView)?
}

/// The views `.navigationSource` marks, for zoom transitions.
@MainActor
final class SourceViews {
    private final class Weak { weak var view: UIView?; init(_ view: UIView) { self.view = view } }
    private var views: [AnyHashable: Weak] = [:]

    func set(_ view: UIView, for id: AnyHashable) { views[id] = Weak(view) }
    func remove(_ view: UIView, for id: AnyHashable) { if views[id]?.view === view { views[id] = nil } }
    func view(for id: AnyHashable) -> UIView? {
        guard let view = views[id]?.view, view.window != nil else { return nil }
        return view
    }
}

private struct NavigatorKey: EnvironmentKey {
    static var defaultValue: Navigator { MainActor.assumeIsolated { .detached } }
}

extension EnvironmentValues {
    /// The navigator of the stack this view is on.
    public var navigator: Navigator {
        get { self[NavigatorKey.self] }
        set { self[NavigatorKey.self] = newValue }
    }
}

/// Navigation from anywhere, a view model or a push handler included: acts on the navigator on screen.
///
/// `Router.route(to: Wallet.receive)`. Inside a view, `@Environment(\.navigator)` is the same thing scoped to the
/// stack the view is on.
@MainActor
public enum Router {
    /// The app's root navigator: the first one made, unless set.
    public static var main: Navigator?
    /// The app's tabs: the first `TabNavigator` made, unless set. When there are tabs, `Router` acts on the selected one.
    public static var tabs: TabNavigator?

    private static var top: Navigator? {
        if let tabs { return tabs.top }
        guard let main else { assertionFailure("HostingRouter: no navigator yet (Router.main)"); return nil }
        return main.top
    }

    /// Switches tab (`popToRoot` also pops that tab's stack).
    public static func select(tab index: Int, popToRoot: Bool = false) { tabs?.select(index, popToRoot: popToRoot) }

    public static func route(to route: some Route, animated: Bool = true) { top?.route(to: route, animated: animated) }
    public static func push(_ route: some Route, animated: Bool = true) { top?.push(route, animated: animated) }
    public static func pop(animated: Bool = true) { top?.pop(animated: animated) }
    public static func popToRoot(animated: Bool = true) { top?.popToRoot(animated: animated) }
    /// Closes the sheet or full-screen stack on screen.
    public static func dismiss(animated: Bool = true) { top?.dismiss(animated: animated) }
    @discardableResult public static func open(_ url: URL, animated: Bool = true) -> Bool {
        (tabs?.selected ?? main)?.open(url, animated: animated) ?? false
    }
}

extension SheetDetent {
    var uiKit: UISheetPresentationController.Detent {
        switch self {
        case .medium: .medium()
        case .large: .large()
        case .height(let h): .custom { _ in h }
        }
    }
}
#endif
