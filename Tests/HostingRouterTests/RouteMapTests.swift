import Foundation
import SwiftUI
import Testing
@testable import HostingRouter
import HostingRouterRouteMap

struct ProfileView: View { let id: UUID; var body: some View { Text(id.uuidString) } }
struct SearchView: View { let q: String?; let page: Int; var body: some View { Text(q ?? "") } }
struct ScanView: View { let onResult: (String) -> Void; var body: some View { Text("scan") } }
struct LessonView: View { let id: UUID; let comments: Bool?; init(_ id: UUID, comments: Bool?) { self.id = id; self.comments = comments } ; var body: some View { Text("lesson") } }
struct HomeView: View { var body: some View { Text("home") } }

enum Tab: String, RouteParameter { case discover, me }
struct TabView: View { let tab: Tab; var body: some View { Text(tab.rawValue) } }

@RouteMap
enum AppRoute {
    @Page(HomeView.self, path: "home") case home
    @Page(ProfileView.self, path: "u/:id") case profile(id: UUID)
    @Page(SearchView.self, path: "search") case search(q: String?, page: Int)
    @Page(ScanView.self, presentation: .sheet(detents: [.medium])) case scan(onResult: (String) -> Void)
    @Page(TabView.self, path: "tab/:tab") case tab(tab: Tab)
}

@Suite struct RouteMapTests {
    let id = UUID()

    @Test func parsesCustomSchemeLinks() throws {
        let route = try #require(AppRoute(url: URL(string: "myapp://u/\(id.uuidString)")!))
        guard case .profile(let parsed) = route else { Issue.record("got \(route.kind)"); return }
        #expect(parsed == id)
    }

    @Test func parsesWebLinksByPathOnly() throws {
        let route = try #require(AppRoute(url: URL(string: "https://example.com/u/\(id.uuidString)")!))
        #expect(route.kind == .profile)
    }

    @Test func readsQueryValues() throws {
        let route = try #require(AppRoute(url: URL(string: "myapp://search?q=hello%20world&page=2")!))
        guard case .search(let q, let page) = route else { Issue.record("got \(route.kind)"); return }
        #expect(q == "hello world")
        #expect(page == 2)
    }

    @Test func optionalValuesMayBeMissing_requiredMayNot() {
        #expect(AppRoute(url: URL(string: "myapp://search?page=1")!)?.kind == .search)
        #expect(AppRoute(url: URL(string: "myapp://search?q=x")!) == nil)
    }

    @Test func rejectsWhatItDoesNotKnow() {
        #expect(AppRoute(url: URL(string: "myapp://u/not-a-uuid")!) == nil)
        #expect(AppRoute(url: URL(string: "myapp://nowhere")!) == nil)
        #expect(AppRoute(url: URL(string: "myapp://u/\(id.uuidString)/extra")!) == nil)
    }

    @Test func rawRepresentableParameters() {
        guard case .tab(let tab)? = AppRoute(url: URL(string: "myapp://tab/me")!) else { Issue.record("no tab"); return }
        #expect(tab == .me)
    }

    @Test func linkPathRoundTrips() throws {
        let routes: [AppRoute] = [.home, .profile(id: id), .search(q: "a b/c", page: 3), .search(q: nil, page: 1), .tab(tab: .discover)]
        for route in routes {
            let path = try #require(route.linkPath)
            let back = try #require(AppRoute(url: URL(string: "myapp://" + path)!), "\(path)")
            #expect(back.linkPath == path)
            #expect(back.kind == route.kind)
        }
        #expect(AppRoute.scan(onResult: { _ in }).linkPath == nil)
    }

    /// The test an app writes once: every page with a link opens from it.
    @Test func everyLinkedPageHasAWorkingPattern() {
        for kind in AppRoute.Kind.allCases {
            guard let pattern = AppRoute.linkPatterns[kind] else { continue }
            #expect(!pattern.isEmpty, "\(kind)")
        }
        #expect(Set(AppRoute.linkPatterns.keys) == [.home, .profile, .search, .tab])
    }

    @MainActor @Test func presentationComesFromTheMap() {
        if case .sheet(let detents, _) = AppRoute.scan(onResult: { _ in }).presentation { #expect(detents == [.medium]) }
        else { Issue.record("scan should be a sheet") }
        if case .push = AppRoute.home.presentation {} else { Issue.record("home should push") }
    }
}

@Suite struct RouteURLTests {
    @Test func buildPutsUnplacedValuesInTheQuery() {
        #expect(RouteURL.build("u/:id", ["id": "42", "tab": "likes", "x": nil]) == "u/42?tab=likes")
    }

    @Test func matchIsCaseInsensitiveForFixedSegments() {
        #expect(RouteURL.match(URL(string: "myapp://U/42")!, "u/:id")?["id"] == "42")
    }
}
