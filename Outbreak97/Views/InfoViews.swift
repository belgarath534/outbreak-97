import SwiftUI

struct HowToPlayView: View {
    @EnvironmentObject var store: GameStore

    static let controls = """
        In a fight:
        Swipe left or right: turn a quarter turn.
        Tap: shoot whatever is in front of you. Out of ammo, tap swings your crowbar at anything right on top of you.
        Swipe down: reload.
        Swipe up: hear your health, ammo, the window in front of you, and where the zombies are.
        Hold a finger down: nail a plank over the window in front of you.
        Two-finger tap: switch between pistol and shotgun, once you have one.
        Two-finger swipe up, or the VoiceOver magic tap: pause.
        """

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Header(title: "How to play")
                part("The story", """
                    Millbrook, October 1997. The dead are walking. Walt, an old radio man, talks to you over a walkie-talkie. \
                    The army will send a helicopter in ten days. Survive ten nights. In Survival mode there's no rescue: see how long you last.
                    """)
                part("Wear headphones", """
                    Every zombie groans and shuffles, and you hear it where it is: ahead, behind, left or right. \
                    The louder it is, the closer it is. Turn until the sound is straight ahead, then shoot.
                    """)
                part("Fighting", HowToPlayView.controls)
                part("Days", """
                    Each day you can go out once to scavenge. Pick a place, then search room by room. Searching fast finds more but makes noise, \
                    and noise brings zombies. Listen to hear how close they are. When they come, fight or run. Running drops half your supplies. \
                    Back at the shelter, board up the windows with planks and patch yourself up with first aid kits.
                    """)
                part("Nights", """
                    Everyone eats one can of food, then the zombies come. Your shelter has four windows: north, east, south and west. \
                    When you turn, you hear which window you're facing. Zombies batter the boards; if a window breaks, they get in and bite. \
                    Survive until every zombie is down.
                    """)
                part("People", """
                    You can find people hiding while you scavenge. A mechanic fixes windows, a medic heals you, a marksman shoots zombies \
                    on the sides you aren't facing, and a scavenger brings back extra supplies. Everyone eats, though.
                    """)
                part("Zombies", ZombieKind.allCases.map { "\($0.name): \($0.description)" }.joined(separator: "\n"))
                BigButton(title: "Back") { store.screen = .menu }
            }
            .padding()
        }
    }

    func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(text)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        Form {
            Section("Difficulty") {
                Picker("Difficulty", selection: $store.difficultyRaw) {
                    ForEach(Difficulty.allCases, id: \.self) { Text($0.name).tag($0.rawValue) }
                }
                Text("Takes effect when you start a new game. Easy has slower zombies and more supplies.")
                    .font(.footnote)
            }
            Section("Screen") {
                Picker("Whole game", selection: $store.gameOrientation) {
                    ForEach(ScreenOrientation.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Fights", selection: $store.fightOrientation) {
                    ForEach(FightOrientation.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Text("Fights can turn sideways on their own, so you can hold the phone like a controller. Left and right swipes always follow the screen.")
                    .font(.footnote)
            }
            Section("Sound") {
                Slider(value: $store.musicVolume, in: 0...1) { Text("Music volume") }
                    .accessibilityValue("\(Int(store.musicVolume * 100)) percent")
                Slider(value: $store.effectsVolume, in: 0...1) { Text("Sound effects volume") }
                    .accessibilityValue("\(Int(store.effectsVolume * 100)) percent")
                Slider(value: $store.speechRate, in: 0.35...0.62) { Text("Narrator speed") }
                    .accessibilityValue("\(Int((store.speechRate - 0.35) / 0.27 * 100)) percent")
                Button("Test the narrator") { store.narrator.speak("Keep those windows shut, friend.") }
            }
            Section {
                Button("Back") { store.screen = .menu }
            }
        }
    }
}

struct CreditsView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Header(title: "Credits")
                Text("Outbreak 97, a Leo Productions game.")
                Text("Music by Kevin MacLeod (incompetech.com), licensed under Creative Commons: By Attribution 4.0. Classic Horror 3, Volatile Reaction, Dark Times, Darkness Speaks, Lasting Hope.")
                Text("Gunshots by Vincent Sevedge, Creative Commons Attribution 3.0.")
                Text("Zombie sounds by artisticdude, ianzazz and Antum Deluge. Creature, wood, metal and household sounds by rubberduck. Gun reloads by starninjas. Footsteps by tinyworlds. Heartbeat by bart. All from OpenGameArt.org, public domain (CC0).")
                BigButton(title: "Back") { store.screen = .menu }
            }
            .padding()
        }
    }
}
