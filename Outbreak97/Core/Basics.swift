import Foundation

/// A small random number generator that can be saved and replayed, so tests can play the same night twice.
public struct SeededRNG: RandomNumberGenerator, Codable, Equatable {
    var state: UInt64
    public init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// True with the given chance (0 to 1).
    public mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &self) < p }
    public mutating func int(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &self) }
    public mutating func double(_ range: ClosedRange<Double>) -> Double { Double.random(in: range, using: &self) }
    public mutating func pick<T>(_ items: [T]) -> T { items[Int.random(in: 0..<items.count, using: &self)] }
}

/// The four sides of where you stand. In the shelter these are the four boarded-up windows.
public enum Direction: Int, Codable, CaseIterable {
    case front = 0, right, back, left

    /// Turning: +1 is a quarter turn to the right, -1 to the left.
    public func turned(_ steps: Int) -> Direction { Direction(rawValue: ((rawValue + steps) % 4 + 4) % 4)! }

    /// Where this side is compared with the way you face.
    public func relative(to facing: Direction) -> Direction { turned(-facing.rawValue) }

    /// Name of a side of the shelter.
    public var windowName: String {
        switch self {
        case .front: return "north window"
        case .right: return "east window"
        case .back: return "south window"
        case .left: return "west window"
        }
    }

    /// Spoken from your point of view, used with `relative(to:)`.
    public var spoken: String {
        switch self {
        case .front: return "ahead of you"
        case .right: return "on your right"
        case .back: return "behind you"
        case .left: return "on your left"
        }
    }

    /// Angle in radians, clockwise from straight ahead.
    public var angle: Double { Double(rawValue) * .pi / 2 }
}

public enum Difficulty: String, Codable, CaseIterable {
    case easy, normal, hard
    public var name: String { rawValue.capitalized }
    /// How fast zombies move, compared with normal.
    public var speed: Double { switch self { case .easy: return 0.75; case .normal: return 1; case .hard: return 1.2 } }
    /// How many zombies come, compared with normal.
    public var crowd: Double { switch self { case .easy: return 0.7; case .normal: return 1; case .hard: return 1.35 } }
    /// How much zombies hurt, compared with normal.
    public var hurt: Double { switch self { case .easy: return 0.6; case .normal: return 1; case .hard: return 1.3 } }
}
