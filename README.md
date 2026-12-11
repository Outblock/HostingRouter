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
.package(url: "https://github.com/outblock/HostingRouter", from: "0.1.0"),
```

## Why

SwiftUI's `NavigationStack` is fine until a link has to land on top of whatever is showing: a chat link that opens a
lesson, a push notification while a sheet is up, a zoom out of a card. Apps end up closing layers and reopening
them, and the animation goes missing on the way. A `UINavigationController` already does all of that; this package
puts SwiftUI pages on it with as little code per page as possible.

It grew out of the router in [Flow Wallet](https://github.com/Outblock/FRW-iOS) (`RouteMap` + `Router.route(to:)`),
which ran a 100-page wallet for three years.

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
`.zoomFullScreen(source:)`, `.replaceStack`. A sheet or full-screen page gets a stack of its own, so pushes inside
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

## Example app

[`Example/`](Example) is a small app with every presentation: a chat whose lesson link pushes over it, a zoom, a
sheet that hands a value back, a link, a page with the back swipe off and one with a sideways pager. Open
`Example/HostingRouterExample.xcodeproj` and run. Its UI tests tap and swipe through those pages.

`scripts/test.sh` runs everything: the package on macOS (macro tests included), the package on an iOS simulator, and
the example's UI tests. `scripts/test.sh macos|ios|example` runs one part; `SIMULATOR="iPhone 17"` picks the device.

## Requirements

iOS 17+. Zoom transitions need iOS 18; before that they are plain pushes. The full-width back swipe is iOS 26's.

## Status

0.1: used in [Salty Lemon](https://saltylemon.app). The API may still change before 1.0.

Not yet: tab bars, state restoration.

## License

MIT
