import SwiftUI

struct ShelterView: View {
    @EnvironmentObject var store: GameStore
    @State private var confirmNight = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let g = store.game {
                    Header(title: "Day \(g.day)" + (g.mode == .story ? " of \(GameState.storyNights)" : ""))
                    Text("The Fischer house on Elm Street")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    MessageBox(text: store.message)

                    if g.scavengedToday {
                        Text("You've already been out today. Get ready for the night.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        BigButton(title: "Go scavenging", hint: "Pick a place to search before dark") { store.screen = .places }
                    }
                    BigButton(title: "Board up the windows", hint: "Uses planks on the weakest windows. You have \(g.planks).") {
                        store.update { $0.fortify() }
                    }
                    BigButton(title: "Use a first aid kit", hint: "Health \(g.health). You have \(g.medicine).") {
                        store.update { $0.heal() }
                    }
                    BigButton(title: "Start the night", hint: "Everyone eats, then the zombies come") { confirmNight = true }

                    section("Supplies") {
                        line("Health", "\(g.health)")
                        line("Food", "\(g.food) cans, \(g.people) to feed")
                        line("Bullets", "\(g.bullets + g.pistolClip)")
                        if g.hasShotgun { line("Shotgun shells", "\(g.shells + g.shotgunClip)") }
                        line("Planks", "\(g.planks)")
                        line("First aid kits", "\(g.medicine)")
                    }
                    section("Windows") {
                        ForEach(Direction.allCases, id: \.self) { d in
                            line(d.windowName.capitalizedFirst, "\(g.barricades[d.rawValue]) percent")
                        }
                    }
                    section(g.survivors.isEmpty ? "Nobody else is here" : "People with you") {
                        ForEach(g.survivors) { s in
                            Text("\(s.name), \(s.role.name.lowercased()). \(s.role.help)")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if g.mode == .story, let line = Story.mornings[g.day] {
                        BigButton(title: "Listen to Walt again") { store.walt(line) }
                    }
                    BigButton(title: "Save and quit to menu") { store.toMenu() }
                }
            }
            .padding()
        }
        .confirmationDialog("Start the night?", isPresented: $confirmNight) {
            Button("Start the night") { store.startNight() }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("Make sure the windows are boarded up and you have ammo.")
        }
    }

    func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    func line(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(value).bold()
        }
        .accessibilityElement(children: .combine)
    }
}

struct PlacesView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Header(title: "Where to?")
                Text("Each place has different supplies. More dangerous places have more zombies.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let g = store.game {
                    ForEach(g.places, id: \.self) { place in
                        BigButton(title: place.name, hint: place.hint) { store.goScavenging(place) }
                    }
                    let locked = Location.allCases.filter { $0.firstDay > g.day }
                    if !locked.isEmpty {
                        Text("Later: " + locked.map { "\($0.name) on day \($0.firstDay)" }.joined(separator: ", ") + ".")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                BigButton(title: "Back") { store.screen = .shelter }
            }
            .padding()
        }
    }
}
