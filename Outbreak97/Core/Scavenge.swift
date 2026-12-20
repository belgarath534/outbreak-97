import Foundation

public enum Item: String, Codable, CaseIterable {
    case food, medicine, bullets, shells, planks, shotgun

    public func spoken(_ n: Int) -> String {
        switch self {
        case .food: return n == 1 ? "a can of food" : "\(n) cans of food"
        case .medicine: return n == 1 ? "a first aid kit" : "\(n) first aid kits"
        case .bullets: return "\(n) bullets"
        case .shells: return n == 1 ? "a shotgun shell" : "\(n) shotgun shells"
        case .planks: return n == 1 ? "a wooden plank" : "\(n) wooden planks"
        case .shotgun: return "a shotgun"
        }
    }

    /// How many you find at once.
    var amount: ClosedRange<Int> {
        switch self {
        case .food: return 1...3
        case .medicine: return 1...1
        case .bullets: return 10...16
        case .shells: return 2...4
        case .planks: return 1...3
        case .shotgun: return 1...1
        }
    }
}

public enum Location: String, Codable, CaseIterable {
    case grocery, gasStation, hardware, pharmacy, school, police, hospital, church

    public var name: String {
        switch self {
        case .grocery: return "Millbrook Grocery"
        case .gasStation: return "The gas station on Route 9"
        case .hardware: return "Dale's Hardware"
        case .pharmacy: return "The pharmacy"
        case .school: return "Millbrook High School"
        case .police: return "The police station"
        case .hospital: return "Saint Anne's Hospital"
        case .church: return "The old church"
        }
    }

    /// What's usually there, for the list of places.
    public var hint: String {
        switch self {
        case .grocery: return "Food. A few zombies."
        case .gasStation: return "Food and a little of everything. Quiet."
        case .hardware: return "Wooden planks. Some ammo."
        case .pharmacy: return "Medicine."
        case .school: return "Food, planks, and people hiding. Lots of zombies."
        case .police: return "Ammo, maybe a shotgun. Dangerous."
        case .hospital: return "Medicine and people. Very dangerous."
        case .church: return "People hiding, some food. Quiet."
        }
    }

    /// The day it can be reached.
    public var firstDay: Int {
        switch self {
        case .grocery, .gasStation, .hardware: return 1
        case .pharmacy, .church: return 2
        case .school: return 3
        case .police: return 4
        case .hospital: return 5
        }
    }

    /// Base chance per noisy action that zombies notice you.
    public var danger: Double {
        switch self {
        case .gasStation, .church: return 0.07
        case .grocery, .pharmacy, .hardware: return 0.11
        case .school: return 0.16
        case .police: return 0.2
        case .hospital: return 0.26
        }
    }

    /// Chance a room has someone hiding in it.
    public var survivorChance: Double {
        switch self {
        case .church, .school, .hospital: return 0.25
        case .police: return 0.15
        default: return 0.08
        }
    }

    var loot: [(Item, Int)] {
        switch self {
        case .grocery: return [(.food, 6), (.bullets, 2), (.medicine, 1)]
        case .gasStation: return [(.food, 3), (.bullets, 3), (.planks, 2), (.medicine, 1)]
        case .hardware: return [(.planks, 5), (.bullets, 3), (.shells, 1), (.food, 1)]
        case .pharmacy: return [(.medicine, 5), (.food, 2), (.bullets, 1)]
        case .school: return [(.food, 4), (.planks, 3), (.bullets, 2), (.medicine, 1)]
        case .police: return [(.bullets, 7), (.shells, 3), (.shotgun, 2), (.medicine, 1)]
        case .hospital: return [(.medicine, 5), (.food, 1), (.bullets, 2)]
        case .church: return [(.food, 3), (.planks, 2), (.bullets, 1), (.medicine, 1)]
        }
    }

    var rooms: [String] {
        switch self {
        case .grocery: return ["the front aisles", "the frozen food section", "the stock room", "the manager's office"]
        case .gasStation: return ["the shop", "the garage", "the back office"]
        case .hardware: return ["the front counter", "the lumber aisle", "the paint aisle", "the loading dock"]
        case .pharmacy: return ["the front shelves", "behind the counter", "the storage room"]
        case .school: return ["the main hallway", "the cafeteria", "the gym", "the science lab", "the principal's office"]
        case .police: return ["the front desk", "the offices", "the holding cells", "the evidence room", "the armory"]
        case .hospital: return ["the emergency room", "the waiting room", "a patient ward", "the supply room", "the pharmacy"]
        case .church: return ["the main hall", "the back rooms", "the bell tower stairs"]
        }
    }

    /// The sound of the place, for the app.
    public var ambience: String {
        switch self {
        case .grocery, .pharmacy, .hardware, .gasStation: return "amb_store"
        case .school, .police, .hospital: return "amb_building"
        case .church: return "amb_church"
        }
    }
}

public struct Room: Codable, Equatable {
    public var name: String
    public var loot: [Item]
    public var survivor: Survivor?
    public var searches = 0
}

/// A trip out of the shelter to one place, room by room.
public struct ScavengeRun: Codable, Equatable {
    public let location: Location
    public var rooms: [Room]
    public var room = 0
    /// How much noise you've made. The more noise, the more likely zombies come.
    public var noise = 0
    public var found: [Item: Int] = [:]
    public var foundSurvivors: [Survivor] = []
    /// Someone you've found but not yet answered.
    public var survivorAsking: Survivor?

    public var here: Room { rooms[room] }
    public var lastRoom: Bool { room == rooms.count - 1 }

    public var foundSummary: String {
        let items = Item.allCases.compactMap { item in found[item].map { item.spoken($0) } }
        var parts = items
        if !foundSurvivors.isEmpty { parts.append(foundSurvivors.map(\.name).joined(separator: " and ")) }
        return parts.isEmpty ? "Nothing yet." : parts.joined(separator: ", ") + "."
    }

    public var noiseWord: String {
        switch noise {
        case 0...1: return "quiet"
        case 2...4: return "a little noisy"
        case 5...7: return "noisy"
        default: return "very loud"
        }
    }
}

public enum SearchKind { case quiet, fast }

/// What happened after an action while scavenging.
public enum ScavengeResult: Equatable {
    case found([Item: Int])
    case nothingLeft
    case foundSurvivor(Survivor)
    case zombies
    case movedOn(String)
    case listened(String)
}
