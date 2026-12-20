import Foundation

public enum Mode: String, Codable, CaseIterable {
    case story, survival
    public var name: String { self == .story ? "Story" : "Survival" }
}

public enum Role: String, Codable, CaseIterable {
    case mechanic, medic, marksman, scavenger
    public var name: String { rawValue.capitalized }
    public var help: String {
        switch self {
        case .mechanic: return "Fixes the barricades every morning, and during the night too."
        case .medic: return "Heals you every morning, and makes first aid kits work better."
        case .marksman: return "Shoots zombies on the sides you aren't facing."
        case .scavenger: return "Brings back extra supplies every day."
        }
    }
}

public struct Survivor: Codable, Equatable, Identifiable {
    public let id: Int
    public let name: String
    public let role: Role
    /// What they say when you find them.
    public let plea: String
}

public enum Phase: String, Codable {
    case day, scavenging, night, dead, rescued
}

/// The whole game in progress. Saved as JSON after every change.
public struct GameState: Codable, Equatable {
    public var mode: Mode
    public var difficulty: Difficulty
    public var day = 1
    public var phase: Phase = .day
    public var health = 100
    public var food = 4
    public var medicine = 1
    public var bullets = 36
    public var pistolClip = 8
    public var shells = 0
    public var shotgunClip = 0
    public var hasShotgun = false
    public var planks = 3
    public var barricades = [100, 100, 100, 100]
    public var survivors: [Survivor] = []
    public var run: ScavengeRun?
    public var scavengedToday = false
    public var met: Set<ZombieKind> = []
    public var kills = 0
    /// Things that happened, newest last, for the shelter screen.
    public var log: [String] = []
    var nextSurvivor = 1
    var usedNames: [String] = []
    var rng: SeededRNG

    public static let storyNights = 10
    public static let maxSurvivors = 4

    public init(mode: Mode, difficulty: Difficulty = .normal, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        self.mode = mode
        self.difficulty = difficulty
        self.rng = SeededRNG(seed: seed)
        if difficulty == .easy { food += 2; bullets += 16; planks += 2; medicine += 1 }
        if difficulty == .hard { food -= 1; bullets -= 8 }
    }

    public var people: Int { 1 + survivors.count }

    mutating func note(_ s: String) {
        log.append(s)
        if log.count > 8 { log.removeFirst(log.count - 8) }
    }

    func has(_ role: Role) -> [Survivor] { survivors.filter { $0.role == role } }

    // MARK: - Daytime

    public var places: [Location] { Location.allCases.filter { $0.firstDay <= day } }

    /// Board up the weakest windows with your planks. Returns what was done.
    @discardableResult
    public mutating func fortify() -> String {
        guard planks > 0 else { return "You don't have any planks." }
        var used = 0
        while planks > 0, let weakest = Direction.allCases.min(by: { barricades[$0.rawValue] < barricades[$1.rawValue] }),
              barricades[weakest.rawValue] < 100 {
            barricades[weakest.rawValue] = min(100, barricades[weakest.rawValue] + 30)
            planks -= 1
            used += 1
        }
        if used == 0 { return "Every window is already boarded up tight." }
        let s = "You nail up \(Item.planks.spoken(used)). Windows: \(windowReport)."
        note(s)
        return s
    }

    public var windowReport: String {
        Direction.allCases.map { "\($0.windowName) \(barricades[$0.rawValue])" }.joined(separator: ", ")
    }

    @discardableResult
    public mutating func heal() -> String {
        guard medicine > 0 else { return "You don't have a first aid kit." }
        guard health < 100 else { return "You're not hurt." }
        medicine -= 1
        let amount = has(.medic).isEmpty ? 35 : 55
        health = min(100, health + amount)
        let s = "You patch yourself up. Health \(health)."
        note(s)
        return s
    }

    public mutating func startScavenging(_ place: Location) {
        guard phase == .day, !scavengedToday else { return }
        var rooms: [Room] = []
        let extra = has(.scavenger).count
        for name in place.rooms {
            var loot: [Item] = []
            for _ in 0..<rng.int(1...2) + (extra > 0 && rng.chance(0.5) ? 1 : 0) {
                var item = weighted(place.loot)
                if item == .shotgun && (hasShotgun || loot.contains(.shotgun)) { item = .shells }
                loot.append(item)
            }
            var room = Room(name: name, loot: loot)
            if survivors.count < GameState.maxSurvivors, rng.chance(place.survivorChance) {
                room.survivor = makeSurvivor()
            }
            rooms.append(room)
        }
        run = ScavengeRun(location: place, rooms: rooms)
        phase = .scavenging
        scavengedToday = true
    }

    private mutating func weighted(_ table: [(Item, Int)]) -> Item {
        let total = table.reduce(0) { $0 + $1.1 }
        var r = rng.int(1...total)
        for (item, w) in table { r -= w; if r <= 0 { return item } }
        return table[0].0
    }

    private mutating func makeSurvivor() -> Survivor {
        let free = Story.names.filter { !usedNames.contains($0) }
        let name = free.isEmpty ? "Sam" : rng.pick(free)
        usedNames.append(name)
        let role = rng.pick(Role.allCases)
        let s = Survivor(id: nextSurvivor, name: name, role: role, plea: Story.plea(name: name, role: role))
        nextSurvivor += 1
        return s
    }

    // MARK: - Scavenging

    /// Search the room you're in. Quiet finds one thing; fast finds up to two but makes a lot of noise.
    public mutating func search(_ kind: SearchKind) -> ScavengeResult {
        guard var r = run else { return .nothingLeft }
        var room = r.here
        room.searches += 1
        r.noise += kind == .quiet ? 1 : 3
        if let person = room.survivor, room.searches >= 1 {
            room.survivor = nil
            r.rooms[r.room] = room
            r.survivorAsking = person
            run = r
            return .foundSurvivor(person)
        }
        let take = min(room.loot.count, kind == .quiet ? 1 : 2)
        guard take > 0 else {
            r.rooms[r.room] = room
            run = r
            return noticed(kind == .quiet ? 1 : 3) ? .zombies : .nothingLeft
        }
        var got: [Item: Int] = [:]
        for _ in 0..<take {
            let item = room.loot.removeFirst()
            let n = item == .shotgun ? 1 : rng.int(item.amount)
            got[item, default: 0] += n
            r.found[item, default: 0] += n
        }
        r.rooms[r.room] = room
        run = r
        if noticed(kind == .quiet ? 1 : 3) { return .zombies }
        return .found(got)
    }

    /// Answer someone you found: take them with you or leave them.
    public mutating func answerSurvivor(take: Bool) {
        guard var r = run, let person = r.survivorAsking else { return }
        r.survivorAsking = nil
        if take { r.foundSurvivors.append(person) }
        run = r
    }

    public mutating func listen() -> ScavengeResult {
        guard let r = run else { return .listened("") }
        let chance = encounterChance(1)
        let word: String
        switch chance {
        case ..<0.12: word = "It's quiet. Nothing nearby that you can hear."
        case ..<0.22: word = "You hear something shuffling a few rooms away."
        case ..<0.35: word = "Groaning, close. They're starting to notice you."
        default: word = "They're right outside the door. Leave, or get ready to fight."
        }
        let left = r.here.loot.isEmpty ? "This room looks picked clean." : "There's still stuff here."
        return .listened("\(word) \(left) You've been \(r.noiseWord).")
    }

    public mutating func moveOn() -> ScavengeResult {
        guard var r = run, !r.lastRoom else { return .nothingLeft }
        r.room += 1
        r.noise += 1
        run = r
        if noticed(1) { return .zombies }
        return .movedOn(r.here.name)
    }

    func encounterChance(_ loudness: Int) -> Double {
        guard let r = run else { return 0 }
        return min(0.75, r.location.danger * Double(loudness) * 0.6 + Double(r.noise) * 0.025 + Double(day) * 0.005)
    }

    private mutating func noticed(_ loudness: Int) -> Bool { rng.chance(encounterChance(loudness)) }

    /// The fight when zombies catch you out scavenging.
    public mutating func encounterBattle() -> Battle {
        let danger = run?.location.danger ?? 0.1
        let spawns = Waves.encounter(day: day, danger: danger, difficulty: difficulty, rng: &rng)
        var b = Battle(night: day, spawns: spawns, loadout: loadout, barricades: nil, difficulty: difficulty,
                       met: met, seed: rng.next())
        b.marksmen = []
        return b
    }

    /// After an encounter: you won and stay, or you lost (dead).
    public mutating func finishEncounter(_ b: Battle) {
        take(b)
        if var r = run { r.noise = max(0, r.noise / 2); run = r }
        if health <= 0 { phase = .dead; run = nil }
    }

    /// Run from the zombies instead of fighting: you get away, but drop half of what you found.
    @discardableResult
    public mutating func flee() -> String {
        guard let r = run else { return "" }
        var kept = r
        for (item, n) in r.found where item != .shotgun { kept.found[item] = n / 2 }
        run = kept
        let lost = r.found.filter { $0.key != .shotgun }.reduce(0) { $0 + ($1.value - $1.value / 2) }
        let hurt = rng.chance(0.4) ? 10 : 0
        health = max(1, health - hurt)
        return goHome(prefix: lost > 0 ? "You run for it and drop some of what you were carrying." : "You run for it.")
            + (hurt > 0 ? " One of them caught your arm on the way out. Health \(health)." : "")
    }

    /// Head back to the shelter with what you found.
    @discardableResult
    public mutating func goHome(prefix: String = "You make it back to the shelter.") -> String {
        guard let r = run else { return "" }
        for (item, n) in r.found {
            switch item {
            case .food: food += n
            case .medicine: medicine += n
            case .bullets: bullets += n
            case .shells: shells += n
            case .planks: planks += n
            case .shotgun: hasShotgun = true
            }
        }
        var text = prefix + " You brought back: " + r.foundSummary
        for person in r.foundSurvivors where survivors.count < GameState.maxSurvivors {
            survivors.append(person)
            text += " \(person.name) the \(person.role.name.lowercased()) joins you."
        }
        let helpers = has(.scavenger)
        if !helpers.isEmpty {
            let extraFood = rng.int(1...2) * helpers.count
            let extraBullets = rng.int(2...5) * helpers.count
            food += extraFood
            bullets += extraBullets
            text += " \(helpers[0].name) found \(Item.food.spoken(extraFood)) and \(extraBullets) bullets."
        }
        note(text)
        run = nil
        phase = .day
        return text
    }

    // MARK: - Night

    public var loadout: Loadout {
        Loadout(health: health, pistolClip: pistolClip, pistolAmmo: bullets, shotgunClip: shotgunClip, shells: shells,
                hasShotgun: hasShotgun, planks: planks)
    }

    /// Supper: everyone eats one can. If there isn't enough, you go hungry and people may leave.
    public mutating func supper() -> String {
        let need = people
        if food >= need {
            food -= need
            let s = need == 1 ? "You eat a can of food alone." : "Everyone eats. \(food) cans left."
            note(s)
            return s
        }
        let short = need - food
        food = 0
        var s = "There isn't enough food. "
        health = max(1, health - 10)
        s += "You go hungry. Health \(health)."
        if short > 1 || rng.chance(0.5), let leaver = survivors.indices.randomElement(using: &rng) {
            let gone = survivors.remove(at: leaver)
            s += " \(gone.name) packs up and leaves in the night."
        }
        note(s)
        return s
    }

    public mutating func nightBattle() -> Battle {
        phase = .night
        let spawns = Waves.night(day, difficulty: difficulty, rng: &rng)
        var b = Battle(night: day, spawns: spawns, loadout: loadout, barricades: barricades, difficulty: difficulty,
                       met: met, seed: rng.next())
        b.marksmen = has(.marksman).map(\.name)
        b.mechanics = has(.mechanic).map(\.name)
        return b
    }

    private mutating func take(_ b: Battle) {
        let l = b.loadout
        health = l.health
        pistolClip = l.pistolClip
        bullets = l.pistolAmmo
        shotgunClip = l.shotgunClip
        shells = l.shells
        hasShotgun = l.hasShotgun
        planks = l.planks
        met = b.met
        kills += b.kills
        if let bar = b.barricades { barricades = bar }
    }

    /// After the night. Returns the morning report.
    public mutating func finishNight(_ b: Battle) -> String {
        take(b)
        if health <= 0 {
            phase = .dead
            return "You didn't make it through night \(day)."
        }
        if mode == .story && day >= GameState.storyNights {
            phase = .rescued
            return "Dawn. You made it through all \(GameState.storyNights) nights."
        }
        day += 1
        phase = .day
        scavengedToday = false
        var report = ["Morning. Day \(day)."]
        // Searching the bodies outside the windows.
        let loot = b.kills * 2 / 3 + rng.int(0...3)
        if loot > 0 {
            bullets += loot
            report.append("You search the bodies outside and find \(loot) bullets.")
        }
        for m in has(.mechanic) {
            for i in barricades.indices { barricades[i] = min(100, barricades[i] + 15) }
            report.append("\(m.name) fixed up the windows.")
        }
        for m in has(.medic) where health < 100 {
            health = min(100, health + 15)
            report.append("\(m.name) cleaned your wounds. Health \(health).")
        }
        let s = report.joined(separator: " ")
        note(s)
        return s
    }

    /// Nights you got through, for Survival's best score.
    public var nightsSurvived: Int { phase == .dead ? day - 1 : day - (phase == .day ? 1 : 0) }

    /// A spoken summary of everything you have.
    public var statusReport: String {
        var parts = ["Health \(health).", "\(Item.food.spoken(food).capitalizedFirst).",
                     "\(bullets + pistolClip) bullets."]
        if hasShotgun { parts.append("Shotgun with \(shells + shotgunClip) shells.") }
        parts.append("\(Item.planks.spoken(planks).capitalizedFirst).")
        parts.append("\(Item.medicine.spoken(medicine).capitalizedFirst).")
        return parts.joined(separator: " ")
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
