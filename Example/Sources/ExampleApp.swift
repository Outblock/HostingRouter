import HostingRouterRouteMap
import SwiftUI

@main
struct ExampleApp: App {
    var body: some Scene {
        WindowGroup {
            let tabs = RouterTabs {
                RouterTab("Inbox", systemImage: "tray") { InboxView() }
                RouterTab("Profile", systemImage: "person") { ProfileView(name: "you") }
            }
            .onOpenURL(AppRoute.init(url:))

            // Comes back where it was after iOS closes the app in the background (UI tests turn it off).
            let environment = ProcessInfo.processInfo.environment
            if environment["NO_RESTORE"] == nil {
                tabs.restoresState(AppRoute.self)
            } else {
                tabs
            }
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
    @Page(SettingsView.self, path: "settings") case settings
    @Page(ClipsView.self, path: "clips") case clips
    @Page(ComposeView.self, path: "compose", presentation: .sheet()) case compose
    @Page(AudienceView.self, path: "compose/audience") case audience
    @Page(SignUpView.self, path: "signup/:step") case signUp(step: Int)
    @Page(WelcomeView.self, path: "welcome", presentation: .replaceStack) case welcome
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
            Section("Stacks") {
                RouteLink("New post (a sheet with its own stack)", to: AppRoute.compose)
                RouteLink("Sign up (a flow that clears the stack)", to: AppRoute.signUp(step: 1))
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
        .routeTabBar(.hidden)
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
        .routeTabBar(.hidden)
    }
}

/// A sheet with a stack of its own: pushes stay inside it, and one dismiss closes all of it.
struct ComposeView: View {
    @Environment(\.navigator) private var navigator

    var body: some View {
        Form {
            TextField("What's new?", text: .constant(""))
            RouteLink("Audience", to: AppRoute.audience)
        }
        .routeTitle("New post")
        .toolbar { Button("Cancel") { navigator.dismiss() } }
    }
}

struct AudienceView: View {
    @Environment(\.navigator) private var navigator

    var body: some View {
        List {
            Button("Everyone") { navigator.pop() }
            Button("Friends") { navigator.pop() }
            Button("Post now") { navigator.dismiss() }
        }
        .routeTitle("Audience")
    }
}

/// A multi-step flow: back to a given step, back to the start, or finish and leave nothing of it on the stack.
struct SignUpView: View {
    let step: Int
    @Environment(\.navigator) private var navigator

    var body: some View {
        VStack(spacing: 16) {
            Text("Step \(step) of 3").font(.largeTitle.bold())
            if step < 3 {
                RouteLink("Next", to: AppRoute.signUp(step: step + 1)).buttonStyle(.borderedProminent)
            } else {
                Button("Finish") { navigator.route(to: AppRoute.welcome) }.buttonStyle(.borderedProminent)
                Button("Back to step 1") {
                    navigator.popTo { if case .signUp(step: 1)? = $0 as? AppRoute { true } else { false } }
                }
                Button("Back to inbox") { navigator.popToRoot() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .routeTitle("Sign up")
    }
}

/// Opened with `.replaceStack`: the sign-up pages are gone, so back goes to the inbox.
struct WelcomeView: View {
    var body: some View {
        Text("Welcome 🍋").font(.largeTitle.bold())
            .routeTitle("Welcome")
    }
}
