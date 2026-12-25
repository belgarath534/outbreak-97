import SwiftUI

@main
struct Outbreak97App: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = GameStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.85, green: 0.2, blue: 0.15))
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch store.screen {
            case .menu: MenuView()
            case .shelter: ShelterView()
            case .places: PlacesView()
            case .scavenge: ScavengeView()
            case .ambush: AmbushView()
            case .battle: BattleView()
            case .end: EndView()
            case .howToPlay: HowToPlayView()
            case .settings: SettingsView()
            case .credits: CreditsView()
            }
        }
    }
}

/// A big, plain button that reads well with VoiceOver.
struct BigButton: View {
    let title: String
    var hint: String? = nil
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Text(title)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityHint(hint ?? "")
    }
}

/// The last thing said, so it can be read again.
struct MessageBox: View {
    let text: String
    var body: some View {
        if !text.isEmpty {
            Text(text)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel("Last message: \(text)")
        }
    }
}

struct Header: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.largeTitle.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
