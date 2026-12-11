#if canImport(UIKit)
import SwiftUI
import UIKit

/// How `restoresState` writes routes down and reads them back: as their links.
struct Restoration {
    let key: String
    let encode: @MainActor (any Route) -> String?
    let decode: @MainActor (String) -> (any Route)?

    @MainActor init<R: LinkableRoute>(_ type: R.Type, key: String) {
        self.key = key
        encode = { ($0 as? R)?.linkPath }
        // Saved paths are read back as `restore://<path>`: with a custom scheme the host is the first segment.
        decode = { path in
            guard let url = URL(string: "restore://" + path) else { return nil }
            return R(url: url)
        }
    }
}

/// What is saved: the selected tab, and per tab its chain of stacks: the pages above the root, then for each sheet
/// or full-screen stack over it, its first page and the pages above that.
struct SavedState: Codable, Equatable {
    var selection: Int?
    var tabs: [[[String]]]
}

enum RestorationHost {
    case stack(Navigator)
    case tabs(TabNavigator)

    @MainActor func snapshot(_ restoration: Restoration) -> SavedState {
        switch self {
        case .stack(let navigator): SavedState(selection: nil, tabs: [navigator.savedChain(restoration)])
        case .tabs(let tabs): SavedState(selection: tabs.selection, tabs: tabs.tabs.map { $0.savedChain(restoration) })
        }
    }

    @MainActor func restore(_ state: SavedState, _ restoration: Restoration) async {
        switch self {
        case .stack(let navigator):
            if let chain = state.tabs.first { await navigator.restoreChain(chain, restoration) }
        case .tabs(let tabs):
            if let selection = state.selection { tabs.select(selection) }
            for (navigator, chain) in zip(tabs.tabs, state.tabs) { await navigator.restoreChain(chain, restoration) }
        }
    }
}

extension Navigator {
    /// This stack and the ones presented over it, as link paths. Stops at the first page without a link: what is
    /// above it can't be rebuilt without it.
    func savedChain(_ restoration: Restoration) -> [[String]] {
        var levels: [[String]] = []
        var navigator: Navigator? = self
        while let current = navigator {
            var level: [String] = []
            if current !== self {
                guard let route = current.rootRoute, let path = restoration.encode(route) else { break }
                level.append(path)
            }
            var complete = true
            for entry in current.stack {
                guard let route = entry.route, let path = restoration.encode(route) else { complete = false; break }
                level.append(path)
            }
            levels.append(level)
            guard complete else { break }
            navigator = current.presented
        }
        return levels
    }

    func restoreChain(_ levels: [[String]], _ restoration: Restoration) async {
        guard let first = levels.first else { return }
        let pushed = first.compactMap(restoration.decode)
        if !pushed.isEmpty { setStack(pushed, animated: false) }
        var navigator = self
        for level in levels.dropFirst() {
            guard let path = level.first, let route = restoration.decode(path) else { return }
            // Presenting needs the stack on screen.
            for _ in 0..<40 where navigator.controller?.view.window == nil {
                try? await Task.sleep(for: .milliseconds(50))
            }
            navigator.route(to: route, animated: false)
            guard let presented = navigator.presented else { return }
            let rest = level.dropFirst().compactMap(restoration.decode)
            if !rest.isEmpty { presented.setStack(rest, animated: false) }
            navigator = presented
        }
    }
}

/// Saves the stacks to `@SceneStorage` as they change and puts them back when the scene comes back.
struct RestoreState: ViewModifier {
    let restoration: Restoration?
    let host: RestorationHost

    func body(content: Content) -> some View {
        if let restoration {
            content.modifier(SceneSaver(restoration: restoration, host: host))
        } else {
            content
        }
    }
}

private struct SceneSaver: ViewModifier {
    let restoration: Restoration
    let host: RestorationHost
    @SceneStorage private var saved: String
    @State private var ready = false

    init(restoration: Restoration, host: RestorationHost) {
        self.restoration = restoration
        self.host = host
        _saved = SceneStorage(wrappedValue: "", restoration.key)
    }

    func body(content: Content) -> some View {
        let state = host.snapshot(restoration)
        content
            .task {
                guard !ready else { return }
                if let data = saved.data(using: .utf8), let old = try? JSONDecoder().decode(SavedState.self, from: data) {
                    await host.restore(old, restoration)
                }
                ready = true
                save(host.snapshot(restoration))
            }
            .onChange(of: state) { if ready { save(state) } }
    }

    private func save(_ state: SavedState) {
        guard let data = try? JSONEncoder().encode(state), let text = String(data: data, encoding: .utf8) else { return }
        if text != saved { saved = text }
    }
}

extension RouterView {
    /// Puts the stack back the way it was when the app comes back after being closed in the background: each page
    /// is saved as its link, so pages with a `path:` come back (and a sheet with the pages in it). The stack stops at
    /// the first page without one. `key` tells apart several restored stacks in one scene.
    public func restoresState<R: LinkableRoute>(_ type: R.Type, key: String = "HostingRouter") -> Self {
        var view = self
        view.restoration = Restoration(type, key: key)
        return view
    }
}

extension RouterTabs {
    /// Like `RouterView.restoresState`, for every tab, and the selected tab too.
    public func restoresState<R: LinkableRoute>(_ type: R.Type, key: String = "HostingRouter") -> Self {
        var view = self
        view.restoration = Restoration(type, key: key)
        return view
    }
}
#endif
