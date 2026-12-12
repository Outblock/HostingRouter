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
.package(url: "https://github.com/outblock/HostingRouter", from: "0.2.0"),
```

两个 product，选一个：

| Product | Import | 内容 |
|---|---|---|
| `HostingRouterRouteMap` | `import HostingRouterRouteMap` | 全部功能，加上 `@RouteMap` / `@Page` 宏（本文示例用的就是它） |
| `HostingRouter` | `import HostingRouter` | 只有路由：自己的 enum 实现 `Route`、自己写 `page`。不带宏，不编译 swift-syntax，Xcode 和 CI 也不会弹「Trust & Enable」 |

从 0.1 升级：用了 `@RouteMap` 的话，改依赖 `HostingRouterRouteMap` 并 import 它。

## 为什么做这个

SwiftUI 的 `NavigationStack` 平时够用，可一旦链接要叠在当前画面之上打开，就不好办了：聊天里点开一节课、sheet 还开着时来了推送、从卡片 zoom 出去。很多 app 最后只能先关掉一层再重新打开，动画也在这个过程中丢了。`UINavigationController` 本来就能做好这些事；这个包让 SwiftUI 页面跑在它上面，并让每个页面要写的代码尽量少。

## 常见操作

| push、pop、返回手势 | 自带导航栈的 sheet | 回到某一页、清空栈 |
|:-:|:-:|:-:|
| ![](docs/media/push-pop.gif) | ![](docs/media/sheet-stack.gif) | ![](docs/media/clear-stack.gif) |
| **从任何地方打开链接** | **tab，每个 tab 一个栈** | |
| ![](docs/media/links.gif) | ![](docs/media/tabs.gif) | |

### push 和 pop

聊天里的链接把课程页 push 到聊天之上，返回就回到聊天。导航栏返回、代码里 `pop()`、边缘返回手势都可以，有没有系统导航栏都行。

```swift
RouteLink("Group chat 1", to: AppRoute.chat(id: 1))       // 在 view 里
navigator.route(to: AppRoute.lesson(id: 1))               // @Environment(\.navigator)
navigator.pop()
```

`.zoom(source:)` 从标了 `.navigationSource(_:)` 的 view 放大推入，pop 时缩回去。

### 嵌套导航栈

`.sheet` 或 `.fullScreen` 路由打开时自带一个导航栈。在里面 push 的页面留在里面，`pop()` 在里面往回走，在任意深度 `dismiss()` 会关掉整个 sheet。

```swift
@Page(ComposeView.self, presentation: .sheet()) case compose
@Page(AudienceView.self) case audience

// ComposeView 里
RouteLink("Audience", to: AppRoute.audience)              // 在 sheet 里 push
// AudienceView 里
Button("Friends") { navigator.pop() }                     // 回到 New post，sheet 还在
Button("Post now") { navigator.dismiss() }                // 关掉 sheet 和里面所有页面
```

### 回到某一页、回到根页面、清空栈

```swift
navigator.popTo { if case .signUp(step: 1)? = $0 as? AppRoute { true } else { false } }
navigator.popTo(route)                                    // 路由类型是 Equatable 时
navigator.popToRoot()

// 完成一个流程：栈变成 根页面 + welcome，返回时跳过注册的几页。
@Page(WelcomeView.self, presentation: .replaceStack) case welcome
navigator.route(to: AppRoute.welcome)

navigator.setStack([AppRoute.chat(id: 1), AppRoute.lesson(id: 1)])   // 一次动画换成任意栈
```

### 链接，以及 view 之外的代码

`Router` 作用于屏幕上当前的那个栈，包括 sheet 里的栈，所以推送通知或 view model 不需要知道现在显示的是什么。

```swift
Router.route(to: AppRoute.chat(id: 1))
Router.open(URL(string: "myapp://u/ada")!)               // 按 @Page 的 path 匹配
```

### Tab

`RouterTabs` 就是 `UITabBarController`，每个 tab 是一个有自己导航栈的 `Navigator`。切换 tab 时各自的栈都保留；再点一下当前 tab 回到它的根页面；`Router`、链接和 sheet 都作用在当前选中的 tab 上。

```swift
RouterTabs {
    RouterTab("Inbox", systemImage: "tray") { InboxView() }
    RouterTab("Profile", systemImage: "person") { ProfileView(name: "you") }
}
.onOpenURL(AppRoute.init(url:))

navigator.tabs?.select(1)                                 // 页面里；任何地方用 Router.select(tab: 1)
navigator.tabs?.setBadge("3", at: 0)
.routeTabBar(.hidden)                                     // 需要整块屏幕的页面
```

### 状态恢复

一行代码，app 在后台被系统关掉后再打开，会回到原来的位置：选中的 tab、每个 tab 的栈，以及 sheet 和里面的页面。

```swift
RouterTabs { … }                                          // 或 RouterView { … }
    .restoresState(AppRoute.self)
```

每个页面按它的链接保存（`@SceneStorage`），所以能恢复的是有 `path:` 的页面；栈恢复到第一个没有 `path:` 的页面为止。只要路由类型里有一个带 `path:` 的页面，它就是 `LinkableRoute`，状态恢复只需要这个。和 iOS 所有的状态恢复一样，用户在多任务里把 app 划掉后不会恢复。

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

`presentation` 可选 `.push`、`.zoom(source:)`、`.sheet(detents:grabber:)`、`.fullScreen`、`.zoomFullScreen(source:)`、`.overFullScreen`（透明，下面的页面留在屏幕上）、`.zoomOverFullScreen(source:)`、`.replaceStack`。sheet 和全屏页面有自己的导航栈，在里面 push 的页面留在里面。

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

上面的录屏来自 [`Example/`](Example)，它的 UI 测试检查了录屏里的每个操作。`scripts/test.sh` 跑全部测试（`macos`、`ios` 或 `example` 只跑一部分；`SIMULATOR="iPhone 17"` 指定设备），`scripts/record-demos.py` 重新录制 GIF。

## 系统要求

iOS 17+。zoom 转场需要 iOS 18，更早的系统上是普通 push。全宽返回手势是 iOS 26 的功能。

## 状态

0.1：已用于 [Salty Lemon](https://saltylemon.app)。1.0 之前 API 可能还会变。

暂不支持：分栏视图（iPad 侧边栏）。

## 许可证

MIT
