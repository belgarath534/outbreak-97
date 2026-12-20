import Foundation

/// One zombie in a fight.
public struct Zombie: Codable, Equatable, Identifiable {
    public let id: Int
    public let kind: ZombieKind
    public let side: Direction
    public var distance: Double
    public var health: Int
    var attackTimer: Double = 0
    var groanTimer: Double
    var closeTimer: Double = 0
    var screamed = false
    var lastStep: Int
}

/// A zombie that will appear `time` seconds into the fight.
public struct Spawn: Codable, Equatable {
    public var time: Double
    public var kind: ZombieKind
    public var side: Direction
}

/// What happened, for the app to play sounds, speak and vibrate. The rules never touch sound themselves.
public enum BattleEvent: Equatable {
    case spawned(Zombie)
    case step(Zombie)
    case groan(Zombie)
    case shot(Weapon)
    case swing
    case hit(Zombie, killed: Bool)
    case missed
    case emptyClick
    case reloadStarted(Weapon)
    case reloaded(Weapon)
    case outOfAmmo(Weapon)
    case turned(Direction)
    case switched(Weapon)
    case barricadeHit(Direction, left: Int)
    case barricadeBroken(Direction)
    case repairStarted(Direction)
    case repaired(Direction, now: Int)
    case noPlanks
    case barricadeFull(Direction)
    case hurt(by: Zombie, health: Int)
    case scream(Zombie)
    case helperShot(name: String, Zombie, killed: Bool)
    case helperRepaired(name: String, Direction)
    case firstMeeting(ZombieKind)
    case won
    case lost
}

/// Everything the player carries into a fight, and gets back afterwards.
public struct Loadout: Codable, Equatable {
    public var health: Int
    public var pistolClip: Int
    public var pistolAmmo: Int
    public var shotgunClip: Int
    public var shells: Int
    public var hasShotgun: Bool
    public var planks: Int

    public init(health: Int = 100, pistolClip: Int = 8, pistolAmmo: Int = 24, shotgunClip: Int = 0, shells: Int = 0,
                hasShotgun: Bool = false, planks: Int = 0) {
        self.health = health; self.pistolClip = pistolClip; self.pistolAmmo = pistolAmmo
        self.shotgunClip = shotgunClip; self.shells = shells; self.hasShotgun = hasShotgun; self.planks = planks
    }
}

/// A fight, played in real time: zombies come from four sides and you turn, shoot, reload and repair.
/// At night you're inside the shelter with a barricade on each side. Out scavenging there are no barricades.
public struct Battle {
    public private(set) var zombies: [Zombie] = []
    public private(set) var pending: [Spawn]
    public private(set) var loadout: Loadout
    public private(set) var facing: Direction = .front
    public private(set) var weapon: Weapon = .pistol
    /// Barricade strength on each side, 0 to 100. Nil when out scavenging.
    public private(set) var barricades: [Int]?
    public private(set) var time: Double = 0
    public private(set) var kills = 0
    public private(set) var over = false
    public private(set) var won = false
    public private(set) var reloading: Double = 0
    public private(set) var repairing: Double = 0
    public let night: Int
    public var marksmen: [String] = []
    public var mechanics: [String] = []
    /// Kinds already met in earlier fights, so the narrator only introduces each one once.
    public var met: Set<ZombieKind>
    public private(set) var events: [BattleEvent] = []

    var rng: SeededRNG
    let difficulty: Difficulty
    var nextID = 1
    var cooldown: Double = 0
    var helperTimer: Double = 0
    var mechanicTimer: Double = 0
    var repairSide: Direction = .front

    public static let repairTime = 2.0
    public static let repairAmount = 30
    public static let meleeRange = 1.5

    public init(night: Int, spawns: [Spawn], loadout: Loadout, barricades: [Int]?, difficulty: Difficulty = .normal,
                met: Set<ZombieKind> = [], seed: UInt64) {
        self.night = night
        self.pending = spawns.sorted { $0.time < $1.time }
        self.loadout = loadout
        self.barricades = barricades
        self.difficulty = difficulty
        self.met = met
        self.rng = SeededRNG(seed: seed)
        if loadout.pistolClip == 0 && loadout.pistolAmmo == 0 && loadout.hasShotgun { weapon = .shotgun }
    }

    /// Hands over what happened since the last call.
    public mutating func takeEvents() -> [BattleEvent] {
        defer { events.removeAll() }
        return events
    }

    public var remaining: Int { zombies.count + pending.count }
    public var clip: Int { weapon == .pistol ? loadout.pistolClip : loadout.shotgunClip }
    public var reserve: Int { weapon == .pistol ? loadout.pistolAmmo : loadout.shells }

    // MARK: - Player actions

    public mutating func turn(_ steps: Int) {
        guard !over else { return }
        facing = facing.turned(steps)
        repairing = 0
        events.append(.turned(facing))
    }

    public mutating func turn(to side: Direction) {
        guard !over, side != facing else { return }
        facing = side
        repairing = 0
        events.append(.turned(facing))
    }

    public mutating func shoot() {
        guard !over, reloading <= 0, cooldown <= 0 else { return }
        repairing = 0
        if clip == 0 {
            if reserve > 0 { events.append(.emptyClick); reload(); return }
            if weapon == .shotgun, loadout.pistolClip + loadout.pistolAmmo > 0 { switchWeapon(); return }
            swing()
            return
        }
        if weapon == .pistol { loadout.pistolClip -= 1 } else { loadout.shotgunClip -= 1 }
        cooldown = weapon.cooldown
        events.append(.shot(weapon))
        let inLine = zombies.filter { $0.side == facing && $0.distance <= weapon.range }
            .sorted { $0.distance < $1.distance }.map(\.id)
        guard let first = inLine.first else { events.append(.missed); return }
        damage(first, weapon.damage)
        // The shotgun's spread also catches a second zombie close behind the first.
        if weapon == .shotgun, inLine.count > 1, let s = zombies.first(where: { $0.id == inLine[1] }), s.distance <= 6 {
            damage(s.id, 1)
        }
        removeDead()
    }

    private mutating func damage(_ id: Int, _ amount: Int) {
        guard let i = zombies.firstIndex(where: { $0.id == id }) else { return }
        zombies[i].health -= amount
        events.append(.hit(zombies[i], killed: zombies[i].health <= 0))
    }

    private mutating func removeDead() {
        let dead = zombies.filter { $0.health <= 0 }.count
        kills += dead
        zombies.removeAll { $0.health <= 0 }
    }

    /// Out of ammo: swing the crowbar at anything right in front of you.
    mutating func swing() {
        cooldown = 0.9
        events.append(.swing)
        guard let z = zombies.filter({ $0.side == facing && $0.distance <= Battle.meleeRange })
            .min(by: { $0.distance < $1.distance }) else { events.append(.missed); return }
        damage(z.id, 1)
        // The hit knocks it back a step.
        if let i = zombies.firstIndex(where: { $0.id == z.id }) { zombies[i].distance += 1.2; zombies[i].attackTimer = 1.5 }
        removeDead()
    }

    public mutating func reload() {
        guard !over, reloading <= 0 else { return }
        if clip == weapon.clipSize { return }
        guard reserve > 0 else { events.append(.outOfAmmo(weapon)); return }
        repairing = 0
        reloading = weapon.reloadTime
        events.append(.reloadStarted(weapon))
    }

    public mutating func switchWeapon() {
        guard !over, loadout.hasShotgun, reloading <= 0 else { return }
        weapon = weapon == .pistol ? .shotgun : .pistol
        events.append(.switched(weapon))
    }

    /// Start fixing the barricade in front of you. Takes two seconds and a plank; turning or shooting stops it.
    public mutating func startRepair() {
        guard !over, let b = barricades, repairing <= 0 else { return }
        guard b[facing.rawValue] < 100 else { events.append(.barricadeFull(facing)); return }
        guard loadout.planks > 0 else { events.append(.noPlanks); return }
        repairSide = facing
        repairing = Battle.repairTime
        events.append(.repairStarted(facing))
    }

    // MARK: - Time

    public mutating func update(_ dt: Double) {
        guard !over, dt > 0 else { return }
        time += dt
        cooldown = max(0, cooldown - dt)

        if reloading > 0 {
            reloading -= dt
            if reloading <= 0 {
                reloading = 0
                let need = weapon.clipSize - clip
                if weapon == .pistol {
                    let n = min(need, loadout.pistolAmmo); loadout.pistolAmmo -= n; loadout.pistolClip += n
                } else {
                    let n = min(need, loadout.shells); loadout.shells -= n; loadout.shotgunClip += n
                }
                events.append(.reloaded(weapon))
            }
        }

        if repairing > 0 {
            repairing -= dt
            if repairing <= 0, var b = barricades, loadout.planks > 0 {
                repairing = 0
                loadout.planks -= 1
                b[repairSide.rawValue] = min(100, b[repairSide.rawValue] + Battle.repairAmount)
                barricades = b
                events.append(.repaired(repairSide, now: b[repairSide.rawValue]))
            }
        }

        while let next = pending.first, next.time <= time {
            pending.removeFirst()
            add(next.kind, next.side)
        }

        for i in zombies.indices { move(i, dt) }
        removeDead()
        helpers(dt)

        if loadout.health <= 0 {
            loadout.health = 0
            over = true
            events.append(.lost)
        } else if zombies.isEmpty && pending.isEmpty {
            over = true
            won = true
            reloading = 0
            repairing = 0
            events.append(.won)
        }
    }

    mutating func add(_ kind: ZombieKind, _ side: Direction) {
        let z = Zombie(id: nextID, kind: kind, side: side, distance: kind.startDistance, health: kind.health,
                       groanTimer: rng.double(0.2...1.0), lastStep: Int(kind.startDistance))
        nextID += 1
        zombies.append(z)
        if !met.contains(kind) {
            met.insert(kind)
            events.append(.firstMeeting(kind))
        }
        events.append(.spawned(z))
    }

    private mutating func move(_ i: Int, _ dt: Double) {
        var z = zombies[i]
        let speed = z.kind.speed * difficulty.speed
        if z.distance > 0 {
            z.distance = max(0, z.distance - speed * dt)
            let step = Int(z.distance.rounded(.up))
            if step < z.lastStep {
                z.lastStep = step
                zombies[i] = z
                events.append(.step(z))
            }
        }
        z.groanTimer -= dt
        if z.groanTimer <= 0 {
            z.groanTimer = rng.double(z.kind.groanGap)
            zombies[i] = z
            events.append(.groan(z))
        }
        if z.kind == .screamer && !z.screamed && z.distance <= 8 {
            z.closeTimer += dt
            if z.closeTimer >= 3.5 {
                z.screamed = true
                zombies[i] = z
                events.append(.scream(z))
                for _ in 0..<2 {
                    pending.append(Spawn(time: time + rng.double(1.5...4), kind: .walker, side: rng.pick(Direction.allCases)))
                }
                pending.sort { $0.time < $1.time }
            }
        }
        if z.distance <= 0 {
            z.attackTimer -= dt
            if z.attackTimer <= 0 {
                z.attackTimer = 1.5
                attack(z)
            }
        }
        zombies[i] = z
    }

    private mutating func attack(_ z: Zombie) {
        if var b = barricades, b[z.side.rawValue] > 0 {
            b[z.side.rawValue] = max(0, b[z.side.rawValue] - z.kind.barricadeDamage)
            barricades = b
            if b[z.side.rawValue] == 0 {
                events.append(.barricadeBroken(z.side))
            } else {
                events.append(.barricadeHit(z.side, left: b[z.side.rawValue]))
            }
            return
        }
        let hurt = max(1, Int((Double(z.kind.playerDamage) * difficulty.hurt).rounded()))
        loadout.health = max(0, loadout.health - hurt)
        events.append(.hurt(by: z, health: loadout.health))
    }

    private mutating func helpers(_ dt: Double) {
        if !marksmen.isEmpty, !zombies.isEmpty {
            helperTimer += dt
            let gap = 7.0 / Double(marksmen.count)
            if helperTimer >= gap {
                helperTimer = 0
                // Helpers cover the sides you aren't facing, closest zombie first.
                let targets = zombies.indices.filter { zombies[$0].side != facing }
                    .sorted { zombies[$0].distance < zombies[$1].distance }
                if let t = targets.first {
                    zombies[t].health -= 1
                    events.append(.helperShot(name: rng.pick(marksmen), zombies[t], killed: zombies[t].health <= 0))
                    removeDead()
                }
            }
        }
        if !mechanics.isEmpty, var b = barricades {
            mechanicTimer += dt
            if mechanicTimer >= 9.0 / Double(mechanics.count) {
                mechanicTimer = 0
                if let weakest = Direction.allCases.filter({ b[$0.rawValue] < 100 }).min(by: { b[$0.rawValue] < b[$1.rawValue] }),
                   b[weakest.rawValue] < 70 {
                    b[weakest.rawValue] = min(100, b[weakest.rawValue] + 12)
                    barricades = b
                    events.append(.helperRepaired(name: rng.pick(mechanics), weakest))
                }
            }
        }
    }

    // MARK: - Asking about the fight

    /// Zombies on one side, closest first.
    public func zombies(on side: Direction) -> [Zombie] {
        zombies.filter { $0.side == side }.sorted { $0.distance < $1.distance }
    }

    /// A short spoken report: health, ammo and what's out there.
    public func status() -> String {
        var parts = ["Health \(loadout.health)."]
        parts.append("\(weapon.name): \(clip) in the gun, \(reserve) \(weapon.ammoName) left.")
        if let b = barricades {
            parts.append("Barricade ahead: \(b[facing.rawValue]) percent.")
            if loadout.planks > 0 { parts.append("\(loadout.planks) planks.") }
        }
        let counts = Direction.allCases.map { side in (side, zombies(on: side).count) }.filter { $0.1 > 0 }
        if counts.isEmpty {
            parts.append(pending.isEmpty ? "It's quiet." : "Nothing close, but more are coming.")
        } else {
            for (side, n) in counts {
                parts.append("\(n) \(side.relative(to: facing).spoken).")
            }
        }
        return parts.joined(separator: " ")
    }
}

// MARK: - Making fights

public enum Waves {
    /// The zombies for one night at the shelter.
    public static func night(_ night: Int, difficulty: Difficulty, rng: inout SeededRNG) -> [Spawn] {
        let base = 4.5 + Double(night) * 1.25
        let count = max(3, Int((base * difficulty.crowd).rounded()))
        let kinds = ZombieKind.allCases.filter { $0.firstNight <= night }
        var spawns: [Spawn] = []
        var t = 3.0
        let gap = max(1.8, 4.6 - Double(night) * 0.3)
        for i in 0..<count {
            var kind: ZombieKind = .walker
            if i > 0, kinds.count > 1, rng.chance(min(0.65, 0.25 + Double(night) * 0.04)) {
                kind = rng.pick(Array(kinds.dropFirst()))
            }
            spawns.append(Spawn(time: t, kind: kind, side: rng.pick(Direction.allCases)))
            // Sometimes two come at once later on.
            if night >= 3, rng.chance(0.2) {
                spawns.append(Spawn(time: t + 0.6, kind: .walker, side: rng.pick(Direction.allCases)))
            }
            t += gap * rng.double(0.6...1.4)
        }
        return spawns
    }

    /// The zombies that catch you while you're scavenging: fewer, and mostly in front and to the sides.
    public static func encounter(day: Int, danger: Double, difficulty: Difficulty, rng: inout SeededRNG) -> [Spawn] {
        let count = max(1, Int((Double(1 + day / 3 + (danger > 0.25 ? 1 : 0)) * difficulty.crowd).rounded()))
        let kinds = ZombieKind.allCases.filter { $0.firstNight <= day && $0 != .brute }
        var spawns: [Spawn] = []
        var t = 1.5
        for _ in 0..<count {
            spawns.append(Spawn(time: t, kind: rng.pick(kinds), side: rng.pick([.front, .front, .left, .right, .back])))
            t += rng.double(2.0...4.0)
        }
        return spawns
    }

    /// The training fight: one zombie at a time, from each side in turn.
    public static func training() -> [Spawn] {
        [Spawn(time: 2, kind: .walker, side: .front),
         Spawn(time: 14, kind: .walker, side: .right),
         Spawn(time: 26, kind: .walker, side: .left),
         Spawn(time: 38, kind: .walker, side: .back),
         Spawn(time: 50, kind: .runner, side: .front)]
    }
}
