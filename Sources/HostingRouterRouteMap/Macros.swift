import SwiftUI
@_exported import HostingRouter

// `@RouteMap` and `@Page` live in their own product so apps that only use the router never build a macro
// (no swift-syntax build, no "Trust & Enable" prompt in Xcode or CI).

/// Makes an enum a route map: each `@Page` case opens its view, and the enum becomes a `Route`.
///
/// ```swift
/// @RouteMap
/// enum AppRoute {
///     @Page(ProfileView.self, path: "u/:id") case profile(id: UUID)
///     @Page(SearchView.self, path: "search") case search(q: String?)
///     @Page(ScanView.self, presentation: .sheet()) case scan(onResult: (String) -> Void)
/// }
/// ```
///
/// Writes:
/// - `page`: `ProfileView(id: id)`, the case's values passed by their labels (unlabeled ones in order);
/// - `presentation`, when a case gives one (the rest push);
/// - `init?(url:)` and `linkPath` for cases with a `path:` (`RouteURL` explains patterns), and `LinkableRoute`;
/// - `Kind`, a `CaseIterable` of the cases, with `kind` and `linkPatterns`, for tests that cover every page.
@attached(member, names: named(page), named(presentation), named(init(url:)), named(linkPath), named(Kind), named(kind), named(linkPatterns))
@attached(extension, conformances: Route, LinkableRoute)
public macro RouteMap() = #externalMacro(module: "HostingRouterMacros", type: "RouteMapMacro")

/// The view a `@RouteMap` case opens, and optionally its link pattern and how it opens.
@attached(peer)
public macro Page<V: View>(_ page: V.Type, path: String? = nil, presentation: RoutePresentation = .push) =
    #externalMacro(module: "HostingRouterMacros", type: "PageMacro")
