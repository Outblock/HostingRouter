#if canImport(UIKit)
import SwiftUI
import UIKit
import Observation

/// One tab: its bar item and its first page. The tab gets a stack of its own.
public struct RouterTab {
    let title: String
    let image: UIImage?
    let selectedImage: UIImage?
    let root: AnyView

    /// A tab with an SF Symbol: `RouterTab("Inbox", systemImage: "tray") { InboxView() }`.
    public init<Root: View>(_ title: String, systemImage: String, @ViewBuilder root: () -> Root) {
        self.init(title, image: UIImage(systemName: systemImage), root: root)
    }

    /// A tab with images of your own.
    public init<Root: View>(_ title: String, image: UIImage?, selectedImage: UIImage? = nil, @ViewBuilder root: () -> Root) {
        self.title = title
        self.image = image
        self.selectedImage = selectedImage
        self.root = AnyView(root())
    }
}

@resultBuilder
public enum RouterTabBuilder {
    public static func buildExpression(_ tab: RouterTab) -> [RouterTab] { [tab] }
    public static func buildBlock(_ tabs: [RouterTab]...) -> [RouterTab] { tabs.flatMap { $0 } }
    public static func buildOptional(_ tabs: [RouterTab]?) -> [RouterTab] { tabs ?? [] }
    public static func buildEither(first tabs: [RouterTab]) -> [RouterTab] { tabs }
    public static func buildEither(second tabs: [RouterTab]) -> [RouterTab] { tabs }
    public static func buildArray(_ tabs: [[RouterTab]]) -> [RouterTab] { tabs.flatMap { $0 } }
}

/// Tabs on a real `UITabBarController`, each tab a `Navigator` with a stack of its own.
///
/// All tabs share one set of link handlers and defaults. `Router`, links and `RouteLink`s in a sheet act on the
/// selected tab. Tapping the selected tab again pops it to its root (UIKit's own behaviour).
@MainActor @Observable
public final class TabNavigator {
    /// One navigator per tab, in order.
    public let tabs: [Navigator]
    /// The selected tab. Set it to switch; follows taps on the bar.
    public var selection: Int {
        didSet {
            guard selection != oldValue else { return }
            if controller.selectedIndex != selection { controller.selectedIndex = selection }
        }
    }

    /// The selected tab's navigator.
    public var selected: Navigator { tabs[selection] }
    /// The navigator on screen: the selected tab's, or the sheet over it.
    public var top: Navigator { selected.top }

    @ObservationIgnored let shared: Shared
    @ObservationIgnored private let controller: RouterTabBarController

    public init(selection: Int = 0, @RouterTabBuilder _ content: () -> [RouterTab]) {
        let items = content()
        precondition(!items.isEmpty, "HostingRouter: RouterTabs needs at least one tab")
        let shared = Shared()
        self.shared = shared
        tabs = items.map { Navigator(shared: shared, root: $0.root) }
        self.selection = min(max(selection, 0), items.count - 1)
        controller = RouterTabBarController()
        for (navigator, item) in zip(tabs, items) {
            navigator.tabOwner = self
            navigator.rootViewController.tabBarItem = UITabBarItem(title: item.title, image: item.image,
                                                                   selectedImage: item.selectedImage)
        }
        controller.owner = self
        controller.setViewControllers(tabs.map(\.rootViewController), animated: false)
        controller.selectedIndex = self.selection
        if Router.tabs == nil { Router.tabs = self }
    }

    /// The controller to put on screen when the app's root is UIKit.
    public var rootViewController: UIViewController { controller }

    /// Switches to tab `index`; `popToRoot` also pops its stack.
    public func select(_ index: Int, popToRoot: Bool = false) {
        guard tabs.indices.contains(index) else { return }
        selection = index
        if popToRoot {
            tabs[index].dismissPresented(animated: false)
            tabs[index].popToRoot(animated: false)
        }
    }

    /// The badge on tab `index` (nil clears it).
    public func setBadge(_ badge: String?, at index: Int) {
        guard tabs.indices.contains(index) else { return }
        tabs[index].rootViewController.tabBarItem.badgeValue = badge
    }

    /// See `Navigator.onOpenURL`. Links open on the selected tab.
    public func onOpenURL(_ handler: @escaping @MainActor (URL) -> [any Route]?) {
        shared.linkHandlers.insert(handler, at: 0)
    }

    public func onOpenURL<R: Route>(_ handler: @escaping @MainActor (URL) -> R?) {
        onOpenURL { url in handler(url).map { [$0] } }
    }

    /// Opens a link on the selected tab. False when no handler took it.
    @discardableResult
    public func open(_ url: URL, animated: Bool = true) -> Bool { selected.open(url, animated: animated) }

    /// See `Navigator.barHiddenByDefault`; one setting for every tab.
    public var barHiddenByDefault: Bool {
        get { shared.barHiddenByDefault }
        set { shared.barHiddenByDefault = newValue }
    }

    /// See `Navigator.wrapPages`; wraps the pages of every tab.
    public func wrapPages<V: View>(_ wrap: @escaping @MainActor (AnyView) -> V) {
        shared.wrap = { AnyView(wrap($0)) }
    }
}

final class RouterTabBarController: UITabBarController, UITabBarControllerDelegate {
    weak var owner: TabNavigator?

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
    }

    override var childForStatusBarStyle: UIViewController? { selectedViewController }
    override var childForStatusBarHidden: UIViewController? { selectedViewController }

    func tabBarController(_ controller: UITabBarController, didSelect viewController: UIViewController) {
        if let owner, owner.selection != controller.selectedIndex { owner.selection = controller.selectedIndex }
    }
}

/// Tabs as a SwiftUI view: the app's root, usually.
///
/// ```swift
/// RouterTabs {
///     RouterTab("Inbox", systemImage: "tray") { InboxView() }
///     RouterTab("Profile", systemImage: "person") { ProfileView() }
/// }
/// .onOpenURL(AppRoute.init(url:))
/// ```
public struct RouterTabs: View {
    @State private var tabs: TabNavigator
    var restoration: Restoration?

    public init(selection: Int = 0, @RouterTabBuilder _ content: () -> [RouterTab]) {
        _tabs = State(initialValue: TabNavigator(selection: selection, content))
    }

    /// Uses tabs you made (and may keep, for UIKit code or tests).
    public init(_ tabs: TabNavigator) {
        _tabs = State(initialValue: tabs)
    }

    public var body: some View {
        TabsController(tabs: tabs)
            .ignoresSafeArea()
            .onOpenURL { tabs.open($0) }
            .modifier(RestoreState(restoration: restoration, host: .tabs(tabs)))
    }

    /// Opens links with a route type's `init?(url:)`, on the selected tab.
    public func onOpenURL<R: Route>(_ parse: @escaping @MainActor (URL) -> R?) -> Self {
        tabs.onOpenURL(parse)
        return self
    }

    /// Opens links with a handler that may return several routes.
    public func onOpenURL(_ handler: @escaping @MainActor (URL) -> [any Route]?) -> Self {
        tabs.onOpenURL(handler)
        return self
    }

    /// Shows the system navigation bar unless a page hides it.
    public func barsVisibleByDefault() -> Self {
        tabs.barHiddenByDefault = false
        return self
    }
}

private struct TabsController: UIViewControllerRepresentable {
    let tabs: TabNavigator
    func makeUIViewController(context: Context) -> UIViewController { tabs.rootViewController }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
#endif
