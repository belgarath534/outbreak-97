import SwiftUI

struct ScavengeView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let g = store.game, let run = g.run {
                    Header(title: run.location.name)
                    Text("Room \(run.room + 1) of \(run.rooms.count): \(run.here.name). You've been \(run.noiseWord).")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.updatesFrequently)
                    MessageBox(text: store.message)

                    if let person = run.survivorAsking {
                        Text("\(person.name) is a \(person.role.name.lowercased()). \(person.role.help)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        BigButton(title: "Take \(person.name) with you") { store.answerSurvivor(take: true) }
                        BigButton(title: "Leave them") { store.answerSurvivor(take: false) }
                    } else {
                        BigButton(title: "Search quietly", hint: "Find one thing. Makes a little noise.") { store.search(.quiet) }
                        BigButton(title: "Search fast", hint: "Find up to two things. Makes a lot of noise.") { store.search(.fast) }
                        BigButton(title: "Listen", hint: "Hear how close the zombies are") { store.listen() }
                        if !run.lastRoom {
                            BigButton(title: "Go to the next room", hint: "Makes a little noise") { store.moveOn() }
                        }
                        BigButton(title: "Go home", hint: "Take what you found back to the shelter") { store.goHome() }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Carrying").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text(run.foundSummary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Health \(g.health). \(g.bullets + g.pistolClip) bullets.")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding()
        }
    }
}

struct AmbushView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        VStack(spacing: 20) {
            Header(title: "They heard you!")
            Text("Zombies are coming. Fight them, or run back to the shelter and drop half of what you're carrying.")
                .font(.title3)
                .frame(maxWidth: .infinity, alignment: .leading)
            BigButton(title: "Fight", hint: "Turn, shoot, reload. No barricades out here.") { store.fightEncounter() }
            BigButton(title: "Run for it", hint: "You keep half your supplies and the people you found") { store.flee() }
            Spacer()
        }
        .padding()
    }
}
