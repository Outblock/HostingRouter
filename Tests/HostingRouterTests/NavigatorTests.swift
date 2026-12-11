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
