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
public struct RouterStack: UIViewControllerRepresentable {
    let navigator: Navigator

    public init(_ navigator: Navigator) { self.navigator = navigator }

    public func makeUIViewController(context: Context) -> UIViewController { navigator.rootViewController }
    public func updateUIViewController(_ controller: UIViewController, context: Context) {}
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
