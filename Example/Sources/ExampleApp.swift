import HostingRouter
import SwiftUI

@main
struct ExampleApp: App {
    var body: some Scene {
        WindowGroup {
            RouterView { InboxView() }
                .onOpenURL(AppRoute.init(url:))
        }
    }
}

/// The whole app's route map: one line per page.
@RouteMap
enum AppRoute {
    @Page(ChatView.self, path: "chat/:id") case chat(id: Int)
    @Page(LessonView.self, path: "lesson/:id", presentation: .zoom(source: "lesson")) case lesson(id: Int)
    @Page(ProfileView.self, path: "u/:name") case profile(name: String)
    @Page(PickerView.self, presentation: .sheet(detents: [.medium, .large], grabber: true)) case picker(onPick: (String) -> Void)
    @Page(SettingsView.self) case settings
    @Page(ClipsView.self) case clips
}

/// A view model with no view: `Router` reaches the stack on screen.
@MainActor final class InboxModel {
    func openNewest() { Router.route(to: AppRoute.chat(id: 1)) }
}

struct InboxView: View {
    private let model = InboxModel()

    var body: some View {
        List {
            Section("Chats") {
                ForEach(1...3, id: \.self) { id in
                    RouteLink(to: AppRoute.chat(id: id)) { Label("Group chat \(id)", systemImage: "bubble.left.and.bubble.right") }
                }
            }
            Section {
                Button("Newest chat (from a view model)") { model.openNewest() }
                RouteLink("Settings", to: AppRoute.settings)
                RouteLink("Clips", to: AppRoute.clips)
                Button("Open link hostingrouter://u/ada") { Router.open(URL(string: "hostingrouter://u/ada")!) }
            }
        }
        .routeTitle("Inbox")
    }
}

/// A chat whose links push over it: back comes straight back here.
struct ChatView: View {
    let id: Int
    @Environment(\.navigator) private var navigator
    @State private var picked: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                bubble("Look at this lesson 👇")
                Button { navigator.route(to: AppRoute.lesson(id: id)) } label: {
                    RoundedRectangle(cornerRadius: 16).fill(.orange.gradient)
                        .frame(height: 180)
                        .overlay(Text("Lesson \(id)").font(.title.bold()).foregroundStyle(.white))
                        .navigationSource("lesson")
                }
                bubble("and @ada's profile").onTapGesture { navigator.route(to: AppRoute.profile(name: "ada")) }
                Button("Pick a sticker") { navigator.route(to: AppRoute.picker { picked = $0 }) }
                if let picked { bubble("You picked \(picked)") }
            }
            .padding()
        }
        .routeTitle("Chat \(id)")
    }

    private func bubble(_ text: String) -> some View {
        Text(text).padding(12).background(.quaternary, in: .rect(cornerRadius: 14))
    }
}

/// Draws its own bar (the default): full-bleed, no system bar.
struct LessonView: View {
    let id: Int
    @Environment(\.navigator) private var navigator

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.orange.ignoresSafeArea()
            Text("Lesson \(id)").font(.largeTitle.bold()).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            Button { navigator.pop() } label: {
                Image(systemName: "chevron.left").font(.title2.bold()).foregroundStyle(.white).padding()
            }
            .accessibilityLabel("Back")
        }
        .routeStatusBar(.lightContent)
    }
}

struct ProfileView: View {
    let name: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill").font(.system(size: 80))
            Text("@\(name)").font(.title2)
            RouteLink("Message", to: AppRoute.chat(id: 9))
        }
        .routeTitle(name)
    }
}

struct PickerView: View {
    let onPick: (String) -> Void
    @Environment(\.navigator) private var navigator

    var body: some View {
        List(["🍋", "💃", "🔥"], id: \.self) { sticker in
            Button(sticker) { onPick(sticker); navigator.dismiss() }
        }
        .routeTitle("Stickers")
    }
}

struct SettingsView: View {
    var body: some View {
        Form { Toggle("Swipe back disabled here", isOn: .constant(true)) }
            .routeTitle("Settings")
            .swipeBack(false)
    }
}

/// Sideways content and no system bar: the page keeps its width, and back is a swipe from the edge only.
struct ClipsView: View {
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(1...5, id: \.self) { clip in
                    Text("Clip \(clip)").font(.largeTitle.bold()).foregroundStyle(.white)
                        .containerRelativeFrame(.horizontal)
                        .frame(maxHeight: .infinity)
                        .background(Color(hue: Double(clip) / 6, saturation: 0.6, brightness: 0.7))
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .ignoresSafeArea()
        .swipeBack(true, fullWidth: false)
    }
}
