import Foundation

public enum ZombieKind: String, Codable, CaseIterable {
    case walker, runner, crawler, brute, screamer

    public var name: String {
        switch self {
        case .walker: return "Walker"
        case .runner: return "Runner"
        case .crawler: return "Crawler"
        case .brute: return "Brute"
        case .screamer: return "Screamer"
        }
    }

    /// How to recognise it and how to beat it, for How to Play and the first time you meet one.
    public var description: String {
        switch self {
        case .walker: return "Slow, groans a lot. Two shots."
        case .runner: return "Fast footsteps and short, angry breaths. One shot, but you have to be quick."
        case .crawler: return "Very quiet. Drags itself along the floor and starts close. One shot."
        case .brute: return "Heavy, slow footsteps and a deep roar. Takes five pistol shots, or two from the shotgun. Hits barricades hard."
        case .screamer: return "Shrieks. If you don't stop it quickly it screams and calls more zombies. Two shots."
        }
    }

    public var health: Int {
        switch self {
        case .walker: return 2
        case .runner: return 1
        case .crawler: return 1
        case .brute: return 5
        case .screamer: return 2
        }
    }

    /// Meters per second.
    public var speed: Double {
        switch self {
        case .walker: return 0.8
        case .runner: return 2.4
        case .crawler: return 0.55
        case .brute: return 0.6
        case .screamer: return 0.9
        }
    }

    /// How far away it is when you first hear it, in meters.
    public var startDistance: Double {
        switch self {
        case .crawler: return 6
        case .runner: return 14
        default: return 10
        }
    }

    /// Damage to a barricade with each hit.
    public var barricadeDamage: Int {
        switch self {
        case .walker: return 9
        case .runner: return 7
        case .crawler: return 6
        case .brute: return 22
        case .screamer: return 7
        }
    }

    /// Damage to you with each bite or hit.
    public var playerDamage: Int {
        switch self {
        case .walker: return 10
        case .runner: return 8
        case .crawler: return 12
        case .brute: return 25
        case .screamer: return 8
        }
    }

    /// Seconds between groans.
    public var groanGap: ClosedRange<Double> {
        switch self {
        case .walker: return 2.0...3.5
        case .runner: return 1.0...1.8
        case .crawler: return 3.5...5.5
        case .brute: return 2.5...4.0
        case .screamer: return 1.5...2.5
        }
    }

    /// The first night it can show up.
    public var firstNight: Int {
        switch self {
        case .walker: return 1
        case .runner: return 2
        case .crawler: return 3
        case .screamer: return 4
        case .brute: return 5
        }
    }
}

public enum Weapon: String, Codable, CaseIterable {
    case pistol, shotgun

    public var name: String { rawValue.capitalized }
    public var clipSize: Int { self == .pistol ? 8 : 2 }
    public var damage: Int { self == .pistol ? 1 : 3 }
    /// Meters.
    public var range: Double { self == .pistol ? 16 : 9 }
    public var reloadTime: Double { self == .pistol ? 1.6 : 2.4 }
    /// Seconds before the next shot.
    public var cooldown: Double { self == .pistol ? 0.28 : 0.8 }
    public var ammoName: String { self == .pistol ? "bullets" : "shells" }
}
