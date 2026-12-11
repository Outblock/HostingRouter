// Macros run on the host, so these tests only build there (`swift test`), not for an iOS simulator.
#if canImport(HostingRouterMacros)
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest
import HostingRouterMacros

private let macros: [String: Macro.Type] = ["RouteMap": RouteMapMacro.self, "Page": PageMacro.self]

final class RouteMapMacroTests: XCTestCase {
    func testExpandsPagesPresentationKindsAndLinks() {
        assertMacroExpansion(
            """
            @RouteMap
            public enum AppRoute {
                @Page(ProfileView.self, path: "u/:id") case profile(id: UUID)
                @Page(ScanView.self, presentation: .sheet()) case scan(onResult: (String) -> Void)
            }
            """,
            expandedSource: """
            public enum AppRoute {
                case profile(id: UUID)
                case scan(onResult: (String) -> Void)

                @MainActor @ViewBuilder public var page: some SwiftUI.View {
                    switch self {
                    case .profile(let id):
                        ProfileView(id: id)
                    case .scan(let onResult):
                        ScanView(onResult: onResult)
                    }
                }

                @MainActor public var presentation: HostingRouter.RoutePresentation {
                    switch self {
                    case .scan:
                        .sheet()
                    default:
                        .push
                    }
                }

                /// Every page of this map, for tests that cover them all.
                public enum Kind: String, CaseIterable, Sendable {
                    case profile
                    case scan
                }

                public var kind: Kind {
                    switch self {
                    case .profile:
                        .profile
                    case .scan:
                        .scan
                    }
                }

                /// The link pattern of each page that has one.
                public static let linkPatterns: [Kind: String] = [
                    .profile: "u/:id",
                ]

                /// The page a link opens, by the `path:` patterns; nil when none matches.
                public init?(url: Foundation.URL) {
                    if let values = HostingRouter.RouteURL.match(url, "u/:id"), let id = values["id"].flatMap(UUID.parse(routeParameter:)) {
                        self = .profile(id: id)
                        return
                    }
                    return nil
                }

                /// This page's link path (`u/42`); nil for a page without a `path:`.
                public var linkPath: String? {
                    switch self {
                    case .profile(let id):
                        HostingRouter.RouteURL.build("u/:id", ["id": id.routeParameter])
                    default:
                        nil
                    }
                }
            }

            extension AppRoute: HostingRouter.Route, HostingRouter.LinkableRoute {
            }
            """,
            macros: macros
        )
    }

    func testRejectsAPathNameTheCaseDoesNotHave() {
        assertMacroExpansion(
            """
            @RouteMap
            enum AppRoute {
                @Page(ProfileView.self, path: "u/:user") case profile(id: UUID)
            }
            """,
            expandedSource: """
            enum AppRoute {
                case profile(id: UUID)
            }

            extension AppRoute: HostingRouter.Route {
            }
            """,
            diagnostics: [DiagnosticSpec(message: "path names :user, which profile has no value for", line: 1, column: 1)],
            macros: macros
        )
    }

    func testEveryCaseNeedsAPage() {
        assertMacroExpansion(
            """
            @RouteMap
            enum AppRoute {
                case loose
            }
            """,
            expandedSource: """
            enum AppRoute {
                case loose
            }

            extension AppRoute: HostingRouter.Route {
            }
            """,
            diagnostics: [DiagnosticSpec(message: "every case of a @RouteMap enum needs @Page(SomeView.self)", line: 1, column: 1)],
            macros: macros
        )
    }
}
#endif
