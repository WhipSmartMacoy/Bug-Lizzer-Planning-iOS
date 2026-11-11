import SwiftUI

@main
struct BugLizzerApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Palette.green)
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .bottom) {
            switch store.phase {
            case .loading:
                ProgressView("Loading…")
            case .signedOut:
                SignInView()
            case .needsName(let email):
                NamePromptView(email: email)
            case .waiting(let name):
                WaitingView(name: name)
            case .ready:
                MainTabs()
            }

            if let t = store.toast {
                Text(t)
                    .font(.subheadline)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 70)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onTapGesture { store.toast = nil }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toast)
        .task { await store.start() }
        // Keep everyone's changes showing up: refresh when the app comes back, and every 30 seconds.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    if store.phase == .ready { await store.load() }
                    else if case .waiting = store.phase { await store.start() }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if scenePhase == .active {
                    if store.phase == .ready { await store.load() }
                    else if case .waiting = store.phase { await store.start() }
                }
            }
        }
    }
}

struct MainTabs: View {
    var body: some View {
        TabView {
            PlanView().tabItem { Label("Plan", systemImage: "calendar") }
            ShopView().tabItem { Label("Shop", systemImage: "cart") }
            RecipesView().tabItem { Label("Recipes", systemImage: "book") }
            IngredientsView().tabItem { Label("Ingredients", systemImage: "carrot") }
            HouseholdView().tabItem { Label("Household", systemImage: "person.2") }
        }
    }
}
