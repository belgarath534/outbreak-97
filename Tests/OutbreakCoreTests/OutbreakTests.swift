import XCTest
@testable import OutbreakCore

/// A robot that plays like a decent player: faces the closest zombie (with a human-ish reaction delay),
/// shoots, reloads when empty and patches weak windows when nothing is close.
struct Robot {
    var reaction = 0.7
    var wait = 0.0
    var aim = 0.0
    var turnedAt: Direction?

    mutating func act(_ b: inout Battle, dt: Double) {
        wait -= dt
        guard wait <= 0 else { return }
        wait = reaction / 2
        let closest = b.zombies.min { $0.distance < $1.distance }
        if b.clip == 0 && b.reserve > 0 && b.reloading == 0 && (closest?.distance ?? 99) > 2 {
            b.reload(); return
        }
        if let z = closest {
            if z.side != b.facing {
                b.turn(to: z.side); wait = reaction; aim = 0.15; return
            }
            if b.reloading == 0 {
                if b.clip == 0 && b.reserve == 0 && b.loadout.hasShotgun { b.switchWeapon(); return }
                b.shoot()
            }
        } else if let bars = b.barricades, b.loadout.planks > 0, b.repairing == 0,
                  let weak = Direction.allCases.first(where: { bars[$0.rawValue] < 60 }) {
            b.turn(to: weak)
            b.startRepair()
        } else if b.clip < b.weapon.clipSize, b.reserve > 0, b.reloading == 0 {
            b.reload()
        }
    }
}

func play(_ battle: Battle, robot: Robot = Robot()) -> Battle {
    var b = battle
    var r = robot
    let dt = 1.0 / 30
    while !b.over && b.time < 600 {
        r.act(&b, dt: dt)
        b.update(dt)
        _ = b.takeEvents()
    }
    return b
}

final class OutbreakTests: XCTestCase {
    func testDirections() {
        XCTAssertEqual(Direction.front.turned(1), .right)
        XCTAssertEqual(Direction.front.turned(-1), .left)
        XCTAssertEqual(Direction.left.turned(2), .right)
        XCTAssertEqual(Direction.back.relative(to: .right), .right)
        XCTAssertEqual(Direction.front.relative(to: .left), .right)
    }

    func testShootingKillsWalkerInTwo() {
        var b = Battle(night: 1, spawns: [Spawn(time: 0, kind: .walker, side: .front)], loadout: Loadout(),
                       barricades: [100, 100, 100, 100], seed: 1)
        b.update(0.1)
        b.shoot()
        XCTAssertEqual(b.zombies.first?.health, 1)
        b.update(0.5)
        b.shoot()
        XCTAssertTrue(b.zombies.isEmpty)
        XCTAssertEqual(b.kills, 1)
        b.update(0.1)
        XCTAssertTrue(b.won)
    }

    func testShootingTheWrongWayMisses() {
        var b = Battle(night: 1, spawns: [Spawn(time: 0, kind: .walker, side: .left)], loadout: Loadout(),
                       barricades: nil, seed: 1)
        b.update(0.1)
        _ = b.takeEvents()
        b.shoot()
        XCTAssertTrue(b.takeEvents().contains(.missed))
        XCTAssertEqual(b.loadout.pistolClip, 7)
    }

    func testReload() {
        var b = Battle(night: 1, spawns: [Spawn(time: 100, kind: .walker, side: .left)],
                       loadout: Loadout(pistolClip: 1, pistolAmmo: 5), barricades: nil, seed: 1)
        b.shoot()
        b.update(0.5)
        b.shoot()  // empty: starts a reload
        XCTAssertGreaterThan(b.reloading, 0)
        b.update(2)
        XCTAssertEqual(b.loadout.pistolClip, 5)
        XCTAssertEqual(b.loadout.pistolAmmo, 0)
    }

    func testZombiesBreakBarricadesThenBite() {
        var b = Battle(night: 1, spawns: [Spawn(time: 0, kind: .brute, side: .back)], loadout: Loadout(),
                       barricades: [100, 100, 30, 100], seed: 1)
        var events: [BattleEvent] = []
        for _ in 0..<(60 * 30) { b.update(1.0 / 30); events += b.takeEvents() }
        XCTAssertTrue(events.contains(.barricadeBroken(.back)))
        XCTAssertTrue(events.contains { if case .hurt = $0 { return true }; return false })
    }

    func testRepairUsesPlank() {
        var b = Battle(night: 1, spawns: [Spawn(time: 100, kind: .walker, side: .left)],
                       loadout: Loadout(planks: 2), barricades: [40, 100, 100, 100], seed: 1)
        b.startRepair()
        b.update(Battle.repairTime + 0.1)
        XCTAssertEqual(b.barricades?[0], 70)
        XCTAssertEqual(b.loadout.planks, 1)
    }

    func testScreamerCallsMore() {
        var b = Battle(night: 4, spawns: [Spawn(time: 0, kind: .screamer, side: .front)], loadout: Loadout(),
                       barricades: [100, 100, 100, 100], seed: 3)
        for _ in 0..<(12 * 30) { b.update(1.0 / 30) }
        XCTAssertTrue(b.remaining > 1, "the screamer should have called walkers")
    }

    func testRobotWinsTraining() {
        let b = play(Battle(night: 1, spawns: Waves.training(), loadout: Loadout(), barricades: [100, 100, 100, 100], seed: 9))
        XCTAssertTrue(b.won)
        XCTAssertGreaterThan(b.loadout.health, 80)
    }

    /// Each night on its own, with the supplies a typical player would have: a decent player should usually win,
    /// and later nights should be harder than early ones.
    func testNightsAreFairAndGetHarder() {
        var winRates: [Double] = []
        var damage: [Double] = []
        for night in [1, 3, 5, 7, 10] {
            var wins = 0, hurt = 0
            for seed in 1...60 {
                var rng = SeededRNG(seed: UInt64(seed * 31 + night))
                let spawns = Waves.night(night, difficulty: .normal, rng: &rng)
                let load = Loadout(health: 100, pistolClip: 8, pistolAmmo: 30 + night * 6, planks: 3)
                let bars = [100, 90, 80, 100].map { max(30, $0 - night * 4) }
                let b = play(Battle(night: night, spawns: spawns, loadout: load, barricades: bars, seed: UInt64(seed)))
                if b.won { wins += 1 }
                hurt += 100 - b.loadout.health
            }
            winRates.append(Double(wins) / 60)
            damage.append(Double(hurt) / 60)
        }
        print("Win rate by night (1,3,5,7,10):", winRates, "average damage:", damage)
        XCTAssertGreaterThan(winRates[0], 0.95, "night 1 should be easy")
        XCTAssertGreaterThan(winRates[4], 0.6, "night 10 should be beatable")
        XCTAssertLessThan(damage[0], damage[4], "later nights should hurt more")
    }

    func testSlowRobotStrugglesLater() {
        var wins = 0
        for seed in 1...40 {
            var rng = SeededRNG(seed: UInt64(seed))
            let spawns = Waves.night(10, difficulty: .hard, rng: &rng)
            let b = play(Battle(night: 10, spawns: spawns, loadout: Loadout(pistolAmmo: 40), barricades: [60, 60, 60, 60],
                                difficulty: .hard, seed: UInt64(seed)), robot: Robot(reaction: 1.4))
            if b.won { wins += 1 }
        }
        print("Slow robot, night 10 hard:", wins, "of 40")
        XCTAssertLessThan(wins, 40, "night 10 on hard shouldn't be free for a slow player")
    }

    func testScavengingFindsThingsAndGoesHome() {
        var g = GameState(mode: .story, seed: 5)
        let food = g.food
        g.startScavenging(.grocery)
        XCTAssertEqual(g.phase, .scavenging)
        var fights = 0
        for _ in 0..<12 {
            switch g.search(.quiet) {
            case .zombies:
                fights += 1
                g.finishEncounter(play(g.encounterBattle()))
            case .foundSurvivor: g.answerSurvivor(take: true)
            case .nothingLeft: _ = g.moveOn()
            default: break
            }
            if g.phase != .scavenging { break }
        }
        if g.phase == .scavenging { g.goHome() }
        XCTAssertEqual(g.phase, .day)
        XCTAssertNil(g.run)
        XCTAssertTrue(g.scavengedToday)
        XCTAssertGreaterThanOrEqual(g.food, food)
    }

    func testFleeDropsHalf() {
        var g = GameState(mode: .story, seed: 2)
        g.startScavenging(.hardware)
        g.run?.found = [.planks: 6, .bullets: 4]
        let planks = g.planks
        g.flee()
        XCTAssertEqual(g.planks, planks + 3)
        XCTAssertEqual(g.phase, .day)
    }

    func testSupperAndHunger() {
        var g = GameState(mode: .story, seed: 1)
        g.food = 0
        _ = g.supper()
        XCTAssertEqual(g.health, 90)
        g.food = 3
        _ = g.supper()
        XCTAssertEqual(g.food, 2)
    }

    func testFortifyAndHeal() {
        var g = GameState(mode: .story, seed: 1)
        g.barricades = [40, 100, 100, 70]
        g.planks = 3
        g.fortify()
        XCTAssertEqual(g.barricades, [100, 100, 100, 100])
        XCTAssertEqual(g.planks, 0)
        g.health = 50
        g.medicine = 1
        g.heal()
        XCTAssertEqual(g.health, 85)
    }

    /// The robot plays the whole story, scavenging every day, many times. It should usually win on normal.
    func testWholeStory() {
        var rescued = 0, nights = 0
        let games = 30
        for seed in 1...games {
            var g = GameState(mode: .story, seed: UInt64(seed))
            while g.phase == .day {
                do {
                    let p = g.places
                    let place: Location
                    if g.food < g.people + 1 { place = .grocery }
                    else if g.bullets < 50 { place = p.contains(.police) ? .police : .gasStation }
                    else if g.planks < 3 { place = .hardware }
                    else { place = p.contains(.school) ? .school : (p.contains(.church) ? .church : .gasStation) }
                    g.startScavenging(place)
                    var actions = 0
                    while g.phase == .scavenging && actions < 14 {
                        actions += 1
                        let r = g.search(.quiet)
                        switch r {
                        case .zombies: g.finishEncounter(play(g.encounterBattle()))
                        case .foundSurvivor: g.answerSurvivor(take: true)
                        case .nothingLeft:
                            if g.run?.lastRoom == true { g.goHome() } else { _ = g.moveOn() }
                        default: break
                        }
                        if g.phase == .scavenging, (g.run?.noise ?? 0) > 6 { g.goHome() }
                    }
                    if g.phase == .scavenging { g.goHome() }
                }
                guard g.phase == .day else { break }
                if g.health < 65 { g.heal() }
                g.fortify()
                _ = g.supper()
                let b = play(g.nightBattle())
                _ = g.finishNight(b)
            }
            if g.phase == .rescued { rescued += 1 }
            nights += g.nightsSurvived
        }
        print("Story: rescued \(rescued) of \(games), average nights \(Double(nights) / Double(games))")
        XCTAssertGreaterThan(rescued, games / 2, "a decent player should usually finish the story on normal")
    }

    func testSaveRoundTrip() throws {
        var g = GameState(mode: .survival, seed: 4)
        g.startScavenging(.gasStation)
        let data = try JSONEncoder().encode(g)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(back, g)
    }

    func testEveryLineHasUniqueID() {
        let ids = Story.allLines.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
        XCTAssertEqual(Story.mornings.count, GameState.storyNights)
    }
}
