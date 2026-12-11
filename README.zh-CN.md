# HostingRouter

[English](README.md) | 中文

把 SwiftUI 页面放到真正的 `UINavigationController` 上。push、pop、返回手势、sheet 和 zoom 转场都由 UIKit 完成，页面本身仍是普通的 SwiftUI view。一个枚举就是整张路由表，其余代码由宏生成。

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

// 在 view 里
RouteLink("Open chat", to: AppRoute.chat(id: 1))
navigator.route(to: AppRoute.lesson(id: 7))          // @Environment(\.navigator)

// 其他任何地方：view model、推送处理
Router.route(to: AppRoute.chat(id: 1))
Router.open(URL(string: "myapp://chat/1")!)
```

## 安装

Swift Package Manager：在 Xcode 里选 File › Add Package Dependencies…，填 `https://github.com/outblock/HostingRouter`。或者写进 `Package.swift`：

```swift
.package(url: "https://github.com/outblock/HostingRouter", from: "0.1.0"),
```

## 为什么做这个

SwiftUI 的 `NavigationStack` 平时够用，可一旦链接要叠在当前画面之上打开，就不好办了：聊天里点开一节课、sheet 还开着时来了推送、从卡片 zoom 出去。很多 app 最后只能先关掉一层再重新打开，动画也在这个过程中丢了。`UINavigationController` 本来就能做好这些事；这个包让 SwiftUI 页面跑在它上面，并让每个页面要写的代码尽量少。

它来自 [Flow Wallet](https://github.com/Outblock/FRW-iOS) 里的路由（`RouteMap` + `Router.route(to:)`），那套路由支撑了一个 100 多个页面的钱包三年。

## 路由

一个路由说明它显示哪个页面、用什么方式打开。可以手写……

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

……也可以交给 `@RouteMap`。对每个 `@Page(SomeView.self)` case，它按参数标签把 case 的值传给 `SomeView`，并生成：

| 生成的内容 | 用途 |
|---|---|
| `page`、`presentation` | 实现 `Route` 协议 |
| `init?(url:)`、`linkPath` | 链接，用于带 `path:` 的 case |
| `Kind: CaseIterable`、`kind`、`linkPatterns` | 让测试覆盖每个页面 |

路由不需要 `Hashable`：case 可以带闭包或 view model。

`presentation` 可选 `.push`、`.zoom(source:)`、`.sheet(detents:grabber:)`、`.fullScreen`、`.zoomFullScreen(source:)`、`.replaceStack`。sheet 和全屏页面有自己的导航栈，在里面 push 的页面留在里面。

## 链接

`path: "u/:id"` 能匹配 `myapp://u/42` 和 `https://example.com/u/42`。自定义 scheme 时 host 算第一段；网页链接只看 path。模式里没出现的值从 query 取，所以 `path: "search"` 的 `case search(q: String?, page: Int)` 会读 `?q=…&page=…`。可选值可以缺省。支持 `String`、`Int`、`Double`、`Bool`、`UUID` 以及它们的 `RawRepresentable`；其他类型实现 `RouteParameter` 即可。

## 页面

页面默认隐藏系统导航栏（需要这个包的 app 大多自己画顶栏）。每个页面可以在 view 的任意位置设置：

```swift
.routeTitle("Settings")          // 显示系统导航栏和这个标题
.routeBar(.visible)               // 或 .hidden
.swipeBack(false)                 // 关闭返回手势；fullWidth: false 只保留边缘滑动（iOS 26）
.routeStatusBar(.lightContent)
.navigationSource("lesson")       // .zoom(source: "lesson") 从哪个 view 放大出来
```

`RouterView { … }.barsVisibleByDefault()` 可以反过来，默认显示导航栏。

隐藏导航栏时返回手势照样能用。在 iOS 26 上，`fullWidth: false` 只接受从前缘 24 pt 以内开始的滑动，页面自己的横向翻页仍然能用剩下的宽度。

## 用状态驱动导航栈，接入已有 app

和 `NavigationStack(path:)` 一样，可以用数组驱动导航栈。留在栈里的页面保留状态；返回手势会把结果写回数组：

```swift
@State private var path: [ChatRoute] = []
let navigator = Navigator()          // 没有自己的根页面：push 之前是透明的

ZStack {
    ExistingApp()
    RouterStack(navigator).path($path)
}
```

每个页面都是独立的 hosting controller，所以 `RouterStack` 外面的 environment 传不到页面里。把页面需要的东西一次性传进去：

```swift
navigator.wrapPages { page in page.environment(store).tint(.orange) }
```

## 测试

```swift
@Test func everyLinkOpens() {
    for kind in AppRoute.Kind.allCases {
        guard let pattern = AppRoute.linkPatterns[kind] else { continue }
        // 用 `pattern` 拼一个示例链接，检查 `AppRoute(url:)` 解析回 `kind`
    }
}

@MainActor @Test func chatOpensLesson() {
    let navigator = Navigator { InboxView() }
    navigator.route(to: AppRoute.chat(id: 1), animated: false)
    navigator.route(to: AppRoute.lesson(id: 7), animated: false)
    #expect(navigator.routes.compactMap { ($0 as? AppRoute)?.kind } == [.chat, .lesson])
}
```

`navigator.stack` 是 `@Observable` 的，会跟着返回手势更新，测试和 view 都能读。

## 示例 app

[`Example/`](Example) 是一个小 app，覆盖所有打开方式：聊天里的课程链接 push 到聊天之上、zoom、把值传回来的 sheet、链接、关闭返回手势的页面、带横向翻页的页面。打开 `Example/HostingRouterExample.xcodeproj` 直接运行。它的 UI 测试会点击、滑动走过这些页面。

`scripts/test.sh` 跑全部测试：macOS 上的包测试（含宏测试）、iOS 模拟器上的包测试、示例 app 的 UI 测试。`scripts/test.sh macos|ios|example` 只跑其中一部分；`SIMULATOR="iPhone 17"` 指定设备。

## 系统要求

iOS 17+。zoom 转场需要 iOS 18，更早的系统上是普通 push。全宽返回手势是 iOS 26 的功能。

## 状态

0.1：已用于 [Salty Lemon](https://saltylemon.app)。1.0 之前 API 可能还会变。

暂不支持：tab bar、状态恢复。

## 许可证

MIT
