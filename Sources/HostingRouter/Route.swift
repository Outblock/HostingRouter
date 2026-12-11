import SwiftUI

/// A page of the app and how it opens. A route type is a route map: one enum per feature, each case a page.
///
/// ```swift
/// enum Wallet: Route {
///     case receive, send(to: Address), scan(onResult: (String) -> Void)
///
///     var page: some View {
///         switch self {
///         case .receive: ReceiveView()
///         case .send(let to): SendView(to: to)
///         case .scan(let done): ScanView(onResult: done)
///         }
///     }
///
///     var presentation: RoutePresentation {
///         if case .scan = self { .sheet() } else { .push }
///     }
/// }
///
/// Router.route(to: Wallet.receive)   // from anywhere, a view model included
/// ```
///
/// Routes need not be `Hashable`: a case may carry a closure or a view model. `@RouteMap` writes `page` (and links)
/// for you.
public protocol Route {
    associatedtype Page: View
    /// The page this route shows.
    @MainActor @ViewBuilder var page: Page { get }
    /// How it opens. Default: pushed.
    @MainActor var presentation: RoutePresentation { get }
}

extension Route {
    @MainActor public var presentation: RoutePresentation { .push }
}

/// How a route opens.
public enum RoutePresentation {
    /// Pushed on the stack it was opened from.
    case push
    /// Pushed, zooming out of the view marked `.navigationSource(id)` (iOS 18+; a plain push before that).
    case zoom(source: AnyHashable)
    /// Over everything with a stack of its own: a sheet.
    case sheet(detents: [SheetDetent] = [.large], grabber: Bool = false)
    /// Over everything with a stack of its own, full screen.
    case fullScreen
    /// Full screen with a stack of its own, zooming out of the view marked `.navigationSource(id)` (iOS 18+).
    case zoomFullScreen(source: AnyHashable)
    /// Full screen over what is showing, which stays on screen under it: the page is see-through where it draws
    /// nothing (a card viewer over its set, a dimmed overlay). A stack of its own, like `.fullScreen`.
    case overFullScreen
    /// `.overFullScreen`, zooming out of the view marked `.navigationSource(id)` and back into it (iOS 18+).
    case zoomOverFullScreen(source: AnyHashable)
    /// The stack becomes its root and this page (sign-in done → home, a finished flow → its result).
    case replaceStack
}

/// A height a sheet can rest at.
public enum SheetDetent: Hashable, Sendable {
    case medium, large
    /// A fixed height in points.
    case height(CGFloat)
}
