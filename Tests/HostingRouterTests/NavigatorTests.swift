#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import HostingRouter

@MainActor @Suite struct NavigatorTests {
    let navigator = Navigator { HomeView() }
    let id = UUID()

    @Test func pushRecordsTheRoute() {
        navigator.route(to: AppRoute.profile(id: id), animated: false)
        #expect(navigator.stack.count == 1)
        #expect((navigator.routes.first as? AppRoute)?.kind == .profile)
        #expect(controllers.count == 2)
    }

    @Test func popAndPopToRootKeepTheStackInStep() {
        navigator.route(to: AppRoute.home, animated: false)
        navigator.route(to: AppRoute.profile(id: id), animated: false)
        navigator.push(animated: false) { Text("plain") }
        #expect(navigator.stack.count == 3)
        #expect(navigator.routes.count == 2, "a plain view has no route")
        navigator.pop(animated: false)
        #expect(navigator.stack.count == 2)
        navigator.popToRoot(animated: false)
        #expect(navigator.stack.isEmpty)
    }

    @Test func popToFindsTheTopmostMatch() {
        navigator.setStack([AppRoute.home, AppRoute.profile(id: id), AppRoute.search(q: nil, page: 1)], animated: false)
        #expect(navigator.stack.count == 3)
        #expect(navigator.popTo(animated: false) { ($0 as? AppRoute)?.kind == .profile })
        #expect((navigator.routes.last as? AppRoute)?.kind == .profile)
        #expect(!navigator.popTo(animated: false) { ($0 as? AppRoute)?.kind == .scan })
    }

    @Test func replaceStackKeepsOnlyTheRoot() {
        navigator.setStack([AppRoute.home, AppRoute.home], animated: false)
        navigator.route(to: Done.finished, animated: false)
        #expect(navigator.stack.count == 1)
        #expect(navigator.routes.first is Done)
    }

    @Test func linksOpenTheirRoutes() {
        navigator.onOpenURL(AppRoute.init(url:))
        #expect(navigator.open(URL(string: "myapp://u/\(id.uuidString)")!, animated: false))
        #expect((navigator.routes.last as? AppRoute)?.kind == .profile)
        #expect(!navigator.open(URL(string: "myapp://nowhere")!, animated: false))
    }

    @Test func newerLinkHandlersRunFirst() {
        navigator.onOpenURL(AppRoute.init(url:))
        navigator.onOpenURL { url in url.host() == "home" ? [AppRoute.home, AppRoute.profile(id: self.id)] : nil }
        #expect(navigator.open(URL(string: "myapp://home")!, animated: false))
        #expect(navigator.stack.count == 2)
    }

    @Test func pagesGetTheirNavigator() throws {
        navigator.route(to: AppRoute.home, animated: false)
        let page = try #require(controllers.last as? PageHostingController)
        #expect(page.navigator === navigator)
        #expect(page.entry == navigator.stack.last)
    }

    @Test func pagesHideTheBarByDefault() throws {
        navigator.route(to: AppRoute.home, animated: false)
        let page = try #require(controllers.last as? PageHostingController)
        #expect(page.barHidden)
        navigator.barHiddenByDefault = false
        #expect(!page.barHidden)
    }

    private var controllers: [UIViewController] {
        (navigator.rootViewController as! UINavigationController).viewControllers
    }
}

enum Done: Route {
    case finished
    var page: some View { Text("done") }
    var presentation: RoutePresentation { .replaceStack }
}
#endif

#if canImport(UIKit)
@MainActor
struct PathTests {
    enum Page: Route, Equatable {
        case a, b, c
        var page: some View { Text("page") }
    }

    @Test func keepsPagesThatStay() {
        let navigator = Navigator { Text("root") }
        navigator.setStack([Page.a, .b], animated: false)
        let first = navigator.stack
        navigator.setStack([Page.a, .b, .c], animated: false)
        #expect(Array(navigator.stack.prefix(2)) == first)
        navigator.setStack([Page.a, .c], animated: false)
        #expect(navigator.stack.first == first.first)
        #expect(navigator.routes.compactMap { $0 as? Page } == [.a, .c])
        navigator.setStack([Page](), animated: false)
        #expect(navigator.stack.isEmpty)
    }

    @Test func overlayRootIsClear() {
        let navigator = Navigator()
        #expect(navigator.isOverlay)
        #expect(navigator.rootViewController.view.backgroundColor == .clear)
    }

    @Test func overFullScreenIsSeeThrough() throws {
        let navigator = Navigator { Text("root") }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = navigator.rootViewController
        window.makeKeyAndVisible()
        navigator.route(to: OverlayRoute(), animated: false)
        let presented = try #require(navigator.presented)
        let controller = presented.rootViewController
        #expect(controller.modalPresentationStyle == .overFullScreen)
        #expect(controller.view.backgroundColor == .clear)
        #expect((controller as? UINavigationController)?.viewControllers.first?.view.backgroundColor == .clear)
        presented.dismiss(animated: false)
    }

    @Test func zoomOverFullScreenIsSeeThroughToo() throws {
        let navigator = Navigator { Text("root") }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = navigator.rootViewController
        window.makeKeyAndVisible()
        navigator.route(to: OverlayRoute(zoom: "card"), animated: false)
        let controller = try #require(navigator.presented).rootViewController
        #expect(controller.modalPresentationStyle == .overFullScreen)
        #expect(controller.view.backgroundColor == .clear)
        navigator.dismissPresented(animated: false)
    }

    @Test func wrapsPages() {
        let navigator = Navigator { Text("root") }
        var wrapped = 0
        navigator.wrapPages { page in wrapped += 1; return page.tint(.red) }
        navigator.push(Page.a, animated: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = navigator.rootViewController
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        #expect(wrapped > 0)
    }
}
#endif

#if canImport(UIKit)
@MainActor @Suite struct TabTests {
    let id = UUID()

    private func makeTabs() -> TabNavigator {
        TabNavigator(selection: 1) {
            RouterTab("Home", systemImage: "house") { HomeView() }
            RouterTab("Me", systemImage: "person") { HomeView() }
        }
    }

    @Test func eachTabHasItsOwnStack() {
        let tabs = makeTabs()
        #expect(tabs.selection == 1)
        tabs.tabs[0].route(to: AppRoute.home, animated: false)
        #expect(tabs.tabs[0].stack.count == 1)
        #expect(tabs.tabs[1].stack.isEmpty)
        #expect(tabs.tabs.allSatisfy { $0.tabs === tabs })
        let controller = tabs.rootViewController as! UITabBarController
        #expect(controller.viewControllers?.count == 2)
        #expect(controller.selectedIndex == 1)
        #expect(controller.viewControllers?[0].tabBarItem.title == "Home")
    }

    @Test func selectSwitchesAndCanPop() {
        let tabs = makeTabs()
        tabs.tabs[0].setStack([AppRoute.home, AppRoute.profile(id: id)], animated: false)
        tabs.select(0)
        #expect((tabs.rootViewController as! UITabBarController).selectedIndex == 0)
        #expect(tabs.top === tabs.tabs[0])
        #expect(tabs.tabs[0].stack.count == 2)
        tabs.select(0, popToRoot: true)
        #expect(tabs.tabs[0].stack.isEmpty)
    }

    @Test func linksOpenOnTheSelectedTab() {
        let tabs = makeTabs()
        tabs.onOpenURL(AppRoute.init(url:))
        #expect(tabs.tabs[0].open(URL(string: "myapp://home")!, animated: false), "any tab's navigator takes the shared handlers")
        #expect(tabs.tabs[1].stack.count == 1, "and opens on the selected tab")
        #expect(tabs.tabs[0].stack.isEmpty)
    }
}

@MainActor @Suite struct RestorationTests {
    let id = UUID()

    @Test func savesStacksAsLinksAndStopsAtThePageWithout() {
        let navigator = Navigator { HomeView() }
        let restoration = Restoration(AppRoute.self, key: "test")
        navigator.setStack([AppRoute.home, AppRoute.profile(id: id)], animated: false)
        #expect(navigator.savedChain(restoration) == [["home", "u/\(id.uuidString.lowercased())"]])
        navigator.push(animated: false) { Text("plain") }
        navigator.push(AppRoute.home, animated: false)
        #expect(navigator.savedChain(restoration) == [["home", "u/\(id.uuidString.lowercased())"]], "a page without a link ends it")
    }

    @Test func restoresTheStack() async {
        let restoration = Restoration(AppRoute.self, key: "test")
        let navigator = Navigator { HomeView() }
        await navigator.restoreChain([["home", "search?page=2&q=hi"]], restoration)
        let routes = navigator.routes.compactMap { $0 as? AppRoute }
        #expect(routes.map(\.kind) == [.home, .search])
        guard case .search(let q, let page) = routes.last else { Issue.record("not search"); return }
        #expect(q == "hi" && page == 2)
    }

    @Test func tabsSaveTheirSelection() {
        let tabs = TabNavigator {
            RouterTab("Home", systemImage: "house") { HomeView() }
            RouterTab("Me", systemImage: "person") { HomeView() }
        }
        tabs.select(1)
        tabs.tabs[1].route(to: AppRoute.home, animated: false)
        let state = RestorationHost.tabs(tabs).snapshot(Restoration(AppRoute.self, key: "test"))
        #expect(state == SavedState(selection: 1, tabs: [[[]], [["home"]]]))
    }
}
private struct OverlayRoute: Route {
    var zoom: String? = nil
    var page: some View { Text("over") }
    var presentation: RoutePresentation { zoom.map { .zoomOverFullScreen(source: $0) } ?? .overFullScreen }
}
#endif
