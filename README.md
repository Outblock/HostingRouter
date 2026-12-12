# HostingRouter

English | [中文](README.zh-CN.md)

SwiftUI pages on a real `UINavigationController`. Push, pop, the back swipe, sheets and zoom transitions are
UIKit's own; your pages stay plain SwiftUI views. One enum is the whole route map, and a macro writes the rest.

```swift
@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            RouterView { InboxView() }
                .onOpenURL(AppRoute.init(url:))
        }
    }
}

@RouteMap
enum AppRoute {
    @Page(ChatView.self, path: "chat/:id") case chat(id: Int)
    @Page(LessonView.self, path: "lesson/:id", presentation: .zoom(source: "lesson")) case lesson(id: Int)
    @Page(PickerView.self, presentation: .sheet(detents: [.medium])) case picker(onPick: (String) -> Void)
}

// In a view
RouteLink("Open chat", to: AppRoute.chat(id: 1))
navigator.route(to: AppRoute.lesson(id: 7))          // @Environment(\.navigator)

// Anywhere else: a view model, a push handler
Router.route(to: AppRoute.chat(id: 1))
Router.open(URL(string: "myapp://chat/1")!)
```

## Install

Swift Package Manager: in Xcode, File › Add Package Dependencies…, `https://github.com/outblock/HostingRouter`. Or in
`Package.swift`:

```swift
.package(url: "https://github.com/outblock/HostingRouter", from: "0.2.0"),
```

Two products. Pick one:

| Product | Import | What you get |
|---|---|---|
| `HostingRouterRouteMap` | `import HostingRouterRouteMap` | everything, plus the `@RouteMap` / `@Page` macros (the examples here) |
| `HostingRouter` | `import HostingRouter` | the router alone: conform your own enum to `Route` and write `page` yourself. No macro, so no swift-syntax build and no "Trust & Enable" prompt in Xcode or CI |

Upgrading from 0.1: if you use `@RouteMap`, depend on `HostingRouterRouteMap` and import it instead.

## Why

SwiftUI's `NavigationStack` is fine until a link has to land on top of whatever is showing: a chat link that opens a
lesson, a push notification while a sheet is up, a zoom out of a card. Apps end up closing layers and reopening
them, and the animation goes missing on the way. A `UINavigationController` already does all of that; this package
puts SwiftUI pages on it with as little code per page as possible.

## Common moves

| Push, pop, back swipe | A sheet with its own stack | Pop to a page, clear the stack |
|:-:|:-:|:-:|
| ![](docs/media/push-pop.gif) | ![](docs/media/sheet-stack.gif) | ![](docs/media/clear-stack.gif) |
| **Links from anywhere** | **Tabs, a stack each** | |
| ![](docs/media/links.gif) | ![](docs/media/tabs.gif) | |

### Push and pop

A link in a chat pushes the lesson on top of the chat, so back returns to the chat. Back works from the bar, from
code, and from the edge swipe, with or without the system bar.

```swift
RouteLink("Group chat 1", to: AppRoute.chat(id: 1))       // in a view
navigator.route(to: AppRoute.lesson(id: 1))               // @Environment(\.navigator)
navigator.pop()
```

`.zoom(source:)` pushes out of the view marked `.navigationSource(_:)` and shrinks back into it on pop.

### Nested stacks

A `.sheet` or `.fullScreen` route opens with a stack of its own. Pages pushed inside it stay inside it, `pop()`
walks back within it, and `dismiss()` from any depth closes the whole sheet.

```swift
@Page(ComposeView.self, presentation: .sheet()) case compose
@Page(AudienceView.self) case audience

// in ComposeView
RouteLink("Audience", to: AppRoute.audience)              // pushes inside the sheet
// in AudienceView
Button("Friends") { navigator.pop() }                     // back to New post, sheet stays
Button("Post now") { navigator.dismiss() }                // closes the sheet and everything in it
```

### Pop to a page, pop to root, clear the stack

```swift
navigator.popTo { if case .signUp(step: 1)? = $0 as? AppRoute { true } else { false } }
navigator.popTo(route)                                    // when the route type is Equatable
navigator.popToRoot()

// Finishing a flow: the stack becomes root + welcome, so back skips the sign-up pages.
@Page(WelcomeView.self, presentation: .replaceStack) case welcome
navigator.route(to: AppRoute.welcome)

navigator.setStack([AppRoute.chat(id: 1), AppRoute.lesson(id: 1)])   // any stack in one animation
```

### Links and code outside views

`Router` acts on whatever stack is on screen, including one inside a sheet, so a push notification or a view model
doesn't need to know what's showing.

```swift
Router.route(to: AppRoute.chat(id: 1))
Router.open(URL(string: "myapp://u/ada")!)               // matched against the @Page paths
```

### Tabs

`RouterTabs` is a `UITabBarController`; each tab is a `Navigator` with its own stack. Switching tabs keeps each
stack, tapping the selected tab pops it to its root, and `Router`, links and sheets act on the selected tab.

```swift
RouterTabs {
    RouterTab("Inbox", systemImage: "tray") { InboxView() }
    RouterTab("Profile", systemImage: "person") { ProfileView(name: "you") }
}
.onOpenURL(AppRoute.init(url:))

navigator.tabs?.select(1)                                 // from a page; Router.select(tab: 1) from anywhere
navigator.tabs?.setBadge("3", at: 0)
.routeTabBar(.hidden)                                     // on a page that wants the whole screen
```

### State restoration

One line brings the app back where it was after iOS closed it in the background: the selected tab, each tab's
stack, and a sheet with the pages in it.

```swift
RouterTabs { … }                                          // or RouterView { … }
    .restoresState(AppRoute.self)
```

Each page is saved as its link (`@SceneStorage`), so the pages that come back are the ones with a `path:`; a stack
stops at the first page without one. A route type with any `path:` page is a `LinkableRoute`, which is all
restoration needs. Like all iOS state restoration, it doesn't come back after the user swipes the app away.

## Routes

A route says what page it shows and how it opens. Write one by hand…

```swift
enum Wallet: Route {
    case receive, scan(onResult: (String) -> Void)

    var page: some View {
        switch self {
        case .receive: ReceiveView()
        case .scan(let done): ScanView(onResult: done)
        }
    }

    var presentation: RoutePresentation {
        if case .scan = self { .sheet() } else { .push }
    }
}
```

…or let `@RouteMap` write it. For each `@Page(SomeView.self)` case it calls `SomeView` with the case's values by
label, and adds:

| Generated | What for |
|---|---|
| `page`, `presentation` | the `Route` conformance |
| `init?(url:)`, `linkPath` | links, for cases with `path:` |
| `Kind: CaseIterable`, `kind`, `linkPatterns` | tests that cover every page |

Routes need not be `Hashable`: a case can carry a closure or a view model.

`presentation` is one of `.push`, `.zoom(source:)`, `.sheet(detents:grabber:)`, `.fullScreen`,
`.zoomFullScreen(source:)`, `.overFullScreen` (see-through, what's under stays on screen), `.zoomOverFullScreen(source:)`, `.replaceStack`. A sheet or full-screen page gets a stack of its own, so pushes inside
it stay inside it.

## Links

`path: "u/:id"` matches `myapp://u/42` and `https://example.com/u/42`. With a custom scheme the host is the first
segment; on the web only the path counts. Values the pattern doesn't place come from the query, so
`case search(q: String?, page: Int)` with `path: "search"` reads `?q=…&page=…`. Optional values may be missing.
`String`, `Int`, `Double`, `Bool`, `UUID` and any `RawRepresentable` of those work; conform to `RouteParameter` for
more.

## Pages

Pages hide the system bar by default (most apps that need this draw their own). Per page, anywhere in the view:

```swift
.routeTitle("Settings")          // shows the system bar with this title
.routeBar(.visible)               // or .hidden
.swipeBack(false)                 // no back swipe; fullWidth: false keeps only the edge swipe (iOS 26)
.routeStatusBar(.lightContent)
.navigationSource("lesson")       // what .zoom(source: "lesson") zooms out of
```

`RouterView { … }.barsVisibleByDefault()` flips the default.

The back swipe works with the bar hidden. On iOS 26, `fullWidth: false` keeps it to a swipe that starts within
24 pt of the leading edge, so a page with its own sideways pager keeps the rest of the width.

## State-driven stacks and existing apps

An array can drive the stack, like `NavigationStack(path:)`. Pages that stay keep their state; the back swipe writes
the array back:

```swift
@State private var path: [ChatRoute] = []
let navigator = Navigator()          // no root page of its own: see-through until something is pushed

ZStack {
    ExistingApp()
    RouterStack(navigator).path($path)
}
```

Each page is a hosting controller of its own, so the environment around `RouterStack` does not reach the pages. Pass on
what they need once:

```swift
navigator.wrapPages { page in page.environment(store).tint(.orange) }
```

## Testing

```swift
@Test func everyLinkOpens() {
    for kind in AppRoute.Kind.allCases {
        guard let pattern = AppRoute.linkPatterns[kind] else { continue }
        // build a sample link from `pattern` and check `AppRoute(url:)` gives `kind` back
    }
}

@MainActor @Test func chatOpensLesson() {
    let navigator = Navigator { InboxView() }
    navigator.route(to: AppRoute.chat(id: 1), animated: false)
    navigator.route(to: AppRoute.lesson(id: 7), animated: false)
    #expect(navigator.routes.compactMap { ($0 as? AppRoute)?.kind } == [.chat, .lesson])
}
```

`navigator.stack` is `@Observable` and follows the back swipe, so tests and views can read it.

The recordings above come from [`Example/`](Example), whose UI tests check every move in them.
`scripts/test.sh` runs all tests (`macos`, `ios` or `example` for one part; `SIMULATOR="iPhone 17"` picks the device),
and `scripts/record-demos.py` re-records the GIFs.

## Requirements

iOS 17+. Zoom transitions need iOS 18; before that they are plain pushes. The full-width back swipe is iOS 26's.

## Status

0.1: used in [Salty Lemon](https://saltylemon.app). The API may still change before 1.0.

Not yet: split views (iPad sidebars).

## License

MIT
