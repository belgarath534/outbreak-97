import Foundation

/// Everything the narrator says. Walt is an old radio man who talks to you over a walkie-talkie.
/// Each line has an id; a recording named `<id>.m4a` in Audio/Voice is played if there is one,
/// otherwise the phone's voice reads the text.
public struct Line: Equatable {
    public let id: String
    public let text: String
}

public enum Story {
    public static let intro = Line(id: "intro", text: """
        October, nineteen ninety-seven. Millbrook, a nowhere town with one stoplight and a radio station on the hill. \
        That's me. Name's Walt. Three days ago folks started getting sick, and then they stopped being folks at all. \
        If you're hearing this, you found the walkie-talkie I left in the hardware store basement. Good. \
        Keep it close. The army says they'll send a helicopter to the high school field in ten days. \
        Ten nights. You just have to stay alive for ten nights. I'll be with you the whole way.
        """)

    public static let survivalIntro = Line(id: "survival_intro", text: """
        No helicopter is coming this time, friend. It's just you, the windows, and the dark. \
        Let's see how many nights you can last.
        """)

    public static let tutorial: [Line] = [
        Line(id: "tut_1", text: """
            Put your headphones on. Every zombie makes noise, and you'll hear where it is. \
            Swipe left or right to turn and face it.
            """),
        Line(id: "tut_2", text: "When the groaning is straight ahead of you, tap anywhere to shoot."),
        Line(id: "tut_3", text: "Swipe down to reload. Swipe up and I'll tell you how you're doing."),
        Line(id: "tut_4", text: """
            At night the windows are boarded up. If one is getting knocked in, face it and hold your finger down to nail a plank across it.
            """),
        Line(id: "tut_5", text: "That's a runner. Hear how fast it is? Turn and shoot, quick."),
        Line(id: "tut_done", text: "Not bad. Not bad at all. You might just make it."),
    ]

    /// What Walt says each morning in story mode.
    public static let mornings: [Int: Line] = [
        1: Line(id: "day_1", text: """
            First morning. You're holed up in the old Fischer house on Elm Street. Four windows, one door, and a cellar full of nothing. \
            Go out while it's light. The grocery is close. Get food, get planks, and get back before dark.
            """),
        2: Line(id: "day_2", text: """
            You made it. Most people didn't, last night. The pharmacy and the church are worth a look today. \
            And listen, if you find anyone alive out there, bring them back. Every extra pair of hands helps.
            """),
        3: Line(id: "day_3", text: """
            The school's open. Kids hid in there the first day, some of them might still be in there. \
            Careful, though. Where there were crowds, there are crowds now. And watch out for the crawlers. You barely hear them.
            """),
        4: Line(id: "day_4", text: """
            Bad news. I heard screaming last night, the kind that brings the rest running. \
            If you hear one shriek, put it down fast. The police station's on Main. There might still be guns in the armory.
            """),
        5: Line(id: "day_5", text: """
            Halfway. Five more nights. Saint Anne's Hospital has medicine, but it was the first place to fall. \
            And something big has been walking down Elm Street. Heavy steps. You'll know it when you hear it.
            """),
        6: Line(id: "day_6", text: """
            The radio's getting quieter. Fewer people answering. You're still here, though. Keep those windows strong.
            """),
        7: Line(id: "day_7", text: """
            The army called. They're still coming. Three more nights after this one. I've been sitting up here in the station a long time, friend. \
            You're the only voice I've heard in two days.
            """),
        8: Line(id: "day_8", text: """
            Something's got into the station building. I can hear it in the stairwell. Don't you worry about me. You worry about tonight.
            """),
        9: Line(id: "day_9", text: """
            Last full day. Get everything you can. Ammo, planks, food. Tonight's going to be loud, and tomorrow night louder.
            """),
        10: Line(id: "day_10", text: """
            This is it. The last night. At first light the helicopter lands on the high school field. \
            Hold on until dawn. Whatever you hear tonight, hold on.
            """),
    ]

    public static let nightfall = Line(id: "nightfall", text: "The sun's going down. Here they come.")
    public static let survived = Line(id: "survived", text: "Sun's up. They're backing off. You made it through the night.")
    public static let died = Line(id: "died", text: "Friend? Come in, friend. Come in. ... Damn it.")
    public static let rescued = Line(id: "rescued", text: """
        Hear that? Rotors. That's the helicopter, coming in low over the school. You did it, friend. Ten nights. \
        Get to the field. And when you're up in the air, look back at the radio station on the hill. Wave for old Walt.
        """)
    public static let scavengeStart = Line(id: "scavenge_start", text: "Keep quiet in there. The more noise you make, the more of them come.")
    public static let ambush = Line(id: "ambush", text: "They heard you! Fight, or run for it.")
    public static let lowAmmo = Line(id: "low_ammo", text: "You're running low on bullets.")
    public static let breached = Line(id: "breached", text: "They're inside! Shoot it!")

    public static func meet(_ kind: ZombieKind) -> Line {
        switch kind {
        case .walker: return Line(id: "meet_walker", text: "That groaning? That's a walker. Slow. Two shots usually does it.")
        case .runner: return Line(id: "meet_runner", text: "Fast footsteps. That's a runner. Turn and shoot, now!")
        case .crawler: return Line(id: "meet_crawler", text: "Listen close. Something's dragging itself along the floor. A crawler. They're quiet, and they start close.")
        case .screamer: return Line(id: "meet_screamer", text: "A screamer. Kill it before it screams, or it'll call the others.")
        case .brute: return Line(id: "meet_brute", text: "Those heavy steps. That's a brute. It'll tear a window right off. Use everything you've got.")
        }
    }

    static let names = ["Maria", "Dwayne", "Kelly", "Marcus", "Tasha", "Eddie", "Rosa", "Pete", "Jenny", "Carl",
                        "Lisa", "Tommy", "Gloria", "Ray", "Denise", "Luis", "Amber", "Frank", "Nina", "Joe"]

    static func plea(name: String, role: Role) -> String {
        switch role {
        case .mechanic: return "Don't shoot! I'm \(name). I fix things. Cars, doors, anything. Please, take me with you."
        case .medic: return "Over here, please. I'm \(name), I'm a nurse. I can help if you're hurt. Just get me out of here."
        case .marksman: return "Easy. I'm \(name). I've got a rifle but no bullets left. Get me somewhere safe and I'll cover your back."
        case .scavenger: return "Hey. I'm \(name). I know every back door in this town. Take me with you and I'll find you supplies."
        }
    }

    /// Every fixed line, for recording the narrator.
    public static var allLines: [Line] {
        var lines = [intro, survivalIntro, nightfall, survived, died, rescued, scavengeStart, ambush, lowAmmo, breached]
        lines += tutorial
        lines += mornings.keys.sorted().compactMap { mornings[$0] }
        lines += ZombieKind.allCases.map(meet)
        return lines
    }
}
