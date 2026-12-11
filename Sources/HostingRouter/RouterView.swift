#if canImport(UIKit)
import SwiftUI
import UIKit

/// The whole setup in one view: a navigator with `root` as its first page, which also opens the app's links.
///
/// ```swift
/// @main struct MyApp: App {
///     var body: some Scene {
///         WindowGroup {
///             RouterView { HomeView() }
///                 .onOpenURL(AppRoute.init(url:))   // only for links; drop it if you have none
///         }
///     }
/// }
/// ```
public struct RouterView<Root: View>: View {
    @State private var navigator: Navigator
    var restoration: Restoration?

    public init(@ViewBuilder root: () -> Root) {
        _navigator = State(initialValue: Navigator(root: root))
    }

    /// Uses a navigator you made (and may keep, for UIKit code or tests).
    public init(_ navigator: Navigator) where Root == EmptyView {
        _navigator = State(initialValue: navigator)
    }

    public var body: some View {
        RouterStack(navigator)
            .ignoresSafeArea()
            .onOpenURL { navigator.open($0) }
            .modifier(RestoreState(restoration: restoration, host: .stack(navigator)))
    }
}

extension RouterView {
    /// Opens links with a route type's `init?(url:)` (what `@RouteMap` writes for `path:` pages).
    public func onOpenURL<R: Route>(_ parse: @escaping @MainActor (URL) -> R?) -> Self {
        navigator.onOpenURL(parse)
        return self
    }

    /// Opens links with a handler that may return several routes (a deep page and the pages under it).
    public func onOpenURL(_ handler: @escaping @MainActor (URL) -> [any Route]?) -> Self {
        navigator.onOpenURL(handler)
        return self
    }

    /// Shows the system navigation bar unless a page hides it.
    public func barsVisibleByDefault() -> Self {
        navigator.barHiddenByDefault = false
        return self
    }
}

/// A navigator's stack as a SwiftUI view. `RouterView` is this plus the setup.
public struct RouterStack: View {
    let navigator: Navigator

    public init(_ navigator: Navigator) { self.navigator = navigator }

    public var body: some View {
        StackController(navigator: navigator)
            // An overlay stack with nothing pushed is see-through: touches go to what is under it.
            .allowsHitTesting(!navigator.isOverlay || !navigator.stack.isEmpty || navigator.presented != nil)
    }

    /// The stack follows `path` (the routes above the root, bottom first), and `path` follows the back swipe and the
    /// back button. Like `NavigationStack(path:)`: change the array to navigate. `animated` is asked on each change.
    public func path<R: Route & Equatable>(_ path: Binding<[R]>, animated: @escaping @MainActor () -> Bool = { true }) -> some View {
        modifier(PathBinding(navigator: navigator, path: path, animated: animated))
    }
}

private struct StackController: UIViewControllerRepresentable {
    let navigator: Navigator
    func makeUIViewController(context: Context) -> UIViewController { navigator.rootViewController }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

private struct PathBinding<R: Route & Equatable>: ViewModifier {
    let navigator: Navigator
    @Binding var path: [R]
    let animated: @MainActor () -> Bool

    func body(content: Content) -> some View {
        content
            .onAppear { navigator.setStack(path, animated: false) }
            .onChange(of: path) { navigator.setStack(path, animated: animated()) }
            .onChange(of: navigator.stack) {
                let routes = navigator.routes.compactMap { $0 as? R }
                if routes != path { path = routes }
            }
    }
}

/// A button that opens a route: `RouteLink(to: Wallet.receive) { Text("Receive") }`.
public struct RouteLink<R: Route, Label: View>: View {
    let route: R
    let label: Label
    @Environment(\.navigator) private var navigator

    public init(to route: R, @ViewBuilder label: () -> Label) {
        self.route = route
        self.label = label()
    }

    public var body: some View {
        Button { navigator.route(to: route) } label: { label }
    }
}

extension RouteLink where Label == Text {
    public init(_ title: LocalizedStringKey, to route: R) {
        self.route = route
        self.label = Text(title)
    }
}
#endif
