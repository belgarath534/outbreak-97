import SwiftUI

struct MenuView: View {
    @EnvironmentObject var store: GameStore
    @State private var confirmNew: Mode?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Text("OUTBREAK 97")
                        .font(.system(size: 44, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 0.85, green: 0.15, blue: 0.1))
                    Text("Ten nights. Keep the windows shut.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.vertical, 30)

                Text("Wear headphones. Zombies are placed around you in 3D sound.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)

                if let g = store.saved(.story) {
                    BigButton(title: "Continue story", hint: "Day \(g.day)") { store.continueGame(g) }
                }
                BigButton(title: "New story", hint: "Ten nights until the helicopter comes") {
                    if store.saved(.story) != nil { confirmNew = .story } else { store.newGame(.story) }
                }
                if let g = store.saved(.survival) {
                    BigButton(title: "Continue survival", hint: "Day \(g.day)") { store.continueGame(g) }
                }
                BigButton(title: "Survival", hint: store.bestNights > 0 ? "Best: \(store.bestNights) nights" : "No rescue. Last as long as you can") {
                    if store.saved(.survival) != nil { confirmNew = .survival } else { store.newGame(.survival) }
                }
                BigButton(title: store.trainingDone ? "Training" : "Training (start here)", hint: "Learn to turn, shoot and reload") {
                    store.startTraining()
                }
                BigButton(title: "How to play") { store.screen = .howToPlay }
                BigButton(title: "Settings") { store.screen = .settings }
                BigButton(title: "Credits") { store.screen = .credits }
                MessageBox(text: store.message)
            }
            .padding()
        }
        .confirmationDialog("Start over?", isPresented: Binding(get: { confirmNew != nil }, set: { if !$0 { confirmNew = nil } })) {
            Button("Start a new game", role: .destructive) { if let m = confirmNew { store.newGame(m) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your saved game will be replaced.")
        }
    }
}

struct EndView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let g = store.game {
                    Header(title: g.phase == .rescued ? "Rescued" : "You died")
                    Text(summary(g))
                        .font(.title3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                MessageBox(text: store.message)
                BigButton(title: "Main menu") { store.toMenu() }
            }
            .padding()
        }
    }

    func summary(_ g: GameState) -> String {
        var s = g.phase == .rescued
            ? "You held out for all \(GameState.storyNights) nights and made it onto the helicopter."
            : "You survived \(g.nightsSurvived) \(g.nightsSurvived == 1 ? "night" : "nights")."
        s += " Zombies killed: \(g.kills)."
        if !g.survivors.isEmpty { s += " With you: \(g.survivors.map(\.name).joined(separator: ", "))." }
        if g.mode == .survival { s += " Your best: \(store.bestNights) nights." }
        return s
    }
}
