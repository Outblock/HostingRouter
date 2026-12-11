#if canImport(UIKit)
import SwiftUI
import UIKit

/// What a page asks of its stack. Set with the modifiers below, anywhere in the page.
struct PageOptions: Equatable {
    var barHidden: Bool?
    var title: String?
    var swipeBack: Bool?
    var fullSwipeBack: Bool?
    var statusBar: UIStatusBarStyle?
    var tabBarHidden: Bool?

    /// Inner settings win over outer ones.
    mutating func merge(_ other: PageOptions) {
        barHidden = other.barHidden ?? barHidden
        title = other.title ?? title
        swipeBack = other.swipeBack ?? swipeBack
        fullSwipeBack = other.fullSwipeBack ?? fullSwipeBack
        statusBar = other.statusBar ?? statusBar
        tabBarHidden = other.tabBarHidden ?? tabBarHidden
    }
}

struct PageOptionsKey: PreferenceKey {
    static let defaultValue = PageOptions()
    static func reduce(value: inout PageOptions, nextValue: () -> PageOptions) { value.merge(nextValue()) }
}

/// The system navigation bar of a page.
public enum RouteBar: Sendable { case hidden, visible }

extension View {
    /// Shows or hides the system navigation bar on this page (default: `Navigator.barHiddenByDefault`).
    public func routeBar(_ bar: RouteBar) -> some View {
        pageOptions(PageOptions(barHidden: bar == .hidden))
    }

    /// The title in the system navigation bar; shows the bar.
    public func routeTitle(_ title: String) -> some View {
        pageOptions(PageOptions(barHidden: false, title: title))
    }

    /// Lets the back swipe close this page (default on). `fullWidth` false keeps only the edge swipe on iOS 26, for
    /// pages whose content swipes sideways.
    public func swipeBack(_ enabled: Bool, fullWidth: Bool = true) -> some View {
        pageOptions(PageOptions(swipeBack: enabled, fullSwipeBack: fullWidth))
    }

    /// The status bar style while this page is on top.
    public func routeStatusBar(_ style: UIStatusBarStyle) -> some View {
        pageOptions(PageOptions(statusBar: style))
    }

    /// Hides the tab bar while this page is on top (default: shown). Only pages in a `RouterTabs` tab have one.
    public func routeTabBar(_ bar: RouteBar) -> some View {
        pageOptions(PageOptions(tabBarHidden: bar == .hidden))
    }

    /// Adds to what the view's children set rather than replacing it (`preference(key:value:)` would), so
    /// `.routeTitle("Settings").swipeBack(false)` keeps the title. Inner settings still win.
    private func pageOptions(_ outer: PageOptions) -> some View {
        transformPreference(PageOptionsKey.self) { inner in
            var options = outer
            options.merge(inner)
            inner = options
        }
    }

    /// Marks this view as where `.zoom(source: id)` pages zoom out of and back into.
    public func navigationSource(_ id: some Hashable) -> some View {
        modifier(SourceMarker(id: AnyHashable(id)))
    }
}

private struct SourceMarker: ViewModifier {
    let id: AnyHashable
    @Environment(\.navigator) private var navigator

    func body(content: Content) -> some View {
        content.background(SourceAnchor(id: id, sources: navigator.shared.sources))
    }
}

/// A plain UIView the size of the marked view, for UIKit's zoom transition to measure.
private struct SourceAnchor: UIViewRepresentable {
    let id: AnyHashable
    let sources: SourceViews

    final class Coordinator { var id: AnyHashable?; var sources: SourceViews? }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        register(view, context: context)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { register(view, context: context) }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        if let id = coordinator.id { coordinator.sources?.remove(view, for: id) }
    }

    private func register(_ view: UIView, context: Context) {
        if let old = context.coordinator.id, old != id { context.coordinator.sources?.remove(view, for: old) }
        context.coordinator.id = id
        context.coordinator.sources = sources
        sources.set(view, for: id)
    }
}
#endif
