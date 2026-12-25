import Foundation
import SwiftUI
import UIKit

enum Screen: Equatable {
    case menu, shelter, places, scavenge, ambush, battle, end, howToPlay, settings, credits
}

enum FightKind: Equatable { case night, encounter, training }

/// Holds the game, saves it, and connects the rules to sound, speech and the screens.
final class GameStore: ObservableObject {
    @Published var screen: Screen = .menu { didSet { if screen != oldValue { applyOrientation() } } }
    @Published var game: GameState?
    @Published var fight: FightKind = .night
    /// The last thing said, shown on screen too.
    @Published var message = ""
    /// Shown on the battle screen; only changes when something happens.
    @Published var battleText = ""
    @Published var paused = false
    @Published var bestNights = UserDefaults.standard.integer(forKey: "bestNights")

    @Published var difficultyRaw = UserDefaults.standard.string(forKey: "difficulty") ?? Difficulty.normal.rawValue {
        didSet { UserDefaults.standard.set(difficultyRaw, forKey: "difficulty") }
    }
    @Published var musicVolume = UserDefaults.standard.object(forKey: "musicVolume") as? Double ?? 0.6 {
        didSet { UserDefaults.standard.set(musicVolume, forKey: "musicVolume"); audio.musicVolume = Float(musicVolume) }
    }
    @Published var effectsVolume = UserDefaults.standard.object(forKey: "effectsVolume") as? Double ?? 1.0 {
        didSet { UserDefaults.standard.set(effectsVolume, forKey: "effectsVolume"); audio.effectsVolume = Float(effectsVolume) }
    }
    @Published var speechRate = UserDefaults.standard.object(forKey: "speechRate") as? Double ?? 0.5 {
        didSet { UserDefaults.standard.set(speechRate, forKey: "speechRate"); narrator.rate = Float(speechRate) }
    }
    @Published var trainingDone = UserDefaults.standard.bool(forKey: "trainingDone") {
        didSet { UserDefaults.standard.set(trainingDone, forKey: "trainingDone") }
    }
    /// Which way the screen turns for the whole game, and for fights.
    @Published var gameOrientation = ScreenOrientation(rawValue: UserDefaults.standard.string(forKey: "gameOrientation") ?? "") ?? .portrait {
        didSet { UserDefaults.standard.set(gameOrientation.rawValue, forKey: "gameOrientation"); applyOrientation() }
    }
    @Published var fightOrientation = FightOrientation(rawValue: UserDefaults.standard.string(forKey: "fightOrientation") ?? "") ?? .same {
        didSet { UserDefaults.standard.set(fightOrientation.rawValue, forKey: "fightOrientation"); applyOrientation() }
    }

    let audio = AudioEngine()
    let narrator = Narrator()
    private(set) var battle: Battle?
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0
    private var tutorialStep = 0
    private var lastHealthSpoken = 100
    private var warnedWindows: Set<Direction> = []
    private var heartbeatTimer: Double = 0
    private var endFightTimer: Double = 0

    var difficulty: Difficulty { Difficulty(rawValue: difficultyRaw) ?? .normal }

    init() {
        audio.musicVolume = Float(musicVolume)
        audio.effectsVolume = Float(effectsVolume)
        narrator.rate = Float(speechRate)
        narrator.onSpeaking = { [weak self] on in
            DispatchQueue.main.async { self?.audio.duckMusic(on) }
        }
        audio.playMusic("menu")
        applyOrientation()
    }

    // MARK: - Orientation

    func applyOrientation() {
        var choice = gameOrientation
        if screen == .battle {
            switch fightOrientation {
            case .same: break
            case .portrait: choice = .portrait
            case .landscape: choice = .landscape
            }
        }
        OrientationLock.set(choice.mask)
    }

    // MARK: - Saving

    private func url(_ mode: Mode) -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("outbreak-\(mode.rawValue).json")
    }

    func save() {
        guard let g = game else { return }
        if g.phase == .dead || g.phase == .rescued {
            try? FileManager.default.removeItem(at: url(g.mode))
            return
        }
        if let data = try? JSONEncoder().encode(g) { try? data.write(to: url(g.mode), options: .atomic) }
    }

    func saved(_ mode: Mode) -> GameState? {
        guard let data = try? Data(contentsOf: url(mode)) else { return nil }
        return try? JSONDecoder().decode(GameState.self, from: data)
    }

    // MARK: - Talking

    /// A game message: read by VoiceOver if it's on, otherwise by the narrator's voice.
    func tell(_ text: String) {
        message = text
        if UIAccessibility.isVoiceOverRunning {
            // A moment's wait so VoiceOver doesn't cut it off while reading the button you pressed.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                UIAccessibility.post(notification: .announcement, argument: text)
            }
        } else {
            narrator.speak(text)
        }
    }

    /// One of Walt's lines over the radio.
    func walt(_ line: Line) {
        audio.playHere("radio", volume: 0.5)
        message = line.text
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.narrator.say(line) }
    }

    // MARK: - Menu

    func newGame(_ mode: Mode) {
        var g = GameState(mode: mode, difficulty: difficulty)
        g.note(mode == .story ? "Day 1. You found Walt's walkie-talkie." : "Survival. Last as long as you can.")
        game = g
        save()
        screen = .shelter
        audio.playMusic("day")
        audio.playAmbience(nil)
        walt(mode == .story ? Story.intro : Story.survivalIntro)
        if mode == .story, let morning = Story.mornings[1] {
            narrator.onFinished = { [weak self] in
                DispatchQueue.main.async {
                    self?.narrator.onFinished = nil
                    self?.narrator.say(morning, interrupt: false)
                }
            }
        }
    }

    func continueGame(_ g: GameState) {
        game = g
        narrator.stop()
        switch g.phase {
        case .scavenging:
            screen = .scavenge
            audio.playMusic(nil)
            audio.playAmbience(g.run?.location.ambience)
            tell("You're still at \(g.run?.location.name ?? "the store"), in \(g.run?.here.name ?? "a room").")
        case .night:
            startNight(skipSupper: true)
        default:
            screen = .shelter
            audio.playMusic("day")
            audio.playAmbience(nil)
            tell("Day \(g.day). \(g.statusReport)")
        }
    }

    func toMenu() {
        stopLoop()
        battle = nil
        narrator.stop()
        save()
        screen = .menu
        paused = false
        audio.playAmbience(nil)
        audio.playMusic("menu")
    }

    // MARK: - Shelter

    func update(_ change: (inout GameState) -> String) {
        guard var g = game else { return }
        let text = change(&g)
        game = g
        save()
        tell(text)
    }

    func goScavenging(_ place: Location) {
        guard var g = game else { return }
        g.startScavenging(place)
        game = g
        save()
        screen = .scavenge
        audio.playMusic(nil)
        audio.playAmbience(place.ambience)
        audio.playHere("door_open")
        if g.day <= 2 { walt(Story.scavengeStart) } else { tell("\(place.name). You're in \(g.run?.here.name ?? "the first room").") }
    }

    // MARK: - Scavenging

    func search(_ kind: SearchKind) {
        guard var g = game else { return }
        audio.playHere(kind == .quiet ? "search" : "search_fast")
        let result = g.search(kind)
        game = g
        save()
        handle(result)
    }

    func listen() {
        guard var g = game else { return }
        let result = g.listen()
        game = g
        handle(result)
    }

    func moveOn() {
        guard var g = game else { return }
        for i in 0..<3 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.4) { self.audio.playHere("step_player", volume: 0.7) } }
        let result = g.moveOn()
        game = g
        save()
        handle(result)
    }

    private func handle(_ result: ScavengeResult) {
        switch result {
        case .found(let items):
            audio.playHere("pickup")
            let list = Item.allCases.compactMap { item in items[item].map { item.spoken($0) } }.joined(separator: " and ")
            tell("You found \(list).")
        case .nothingLeft:
            tell(game?.run?.lastRoom == true ? "Nothing else here. This is the last room. Time to head home." : "Nothing left in here. Try the next room.")
        case .foundSurvivor(let s):
            Haptics.tap()
            message = s.plea
            narrator.speak(s.plea)
        case .zombies:
            Haptics.heavy()
            audio.play("walker_groan", angle: .pi / 2, distance: 4)
            audio.play("runner_groan", angle: -.pi / 3, distance: 6)
            screen = .ambush
            walt(Story.ambush)
        case .movedOn(let room):
            audio.playHere("door_open", volume: 0.7)
            tell("You move on to \(room).")
        case .listened(let text):
            tell(text)
        }
    }

    func answerSurvivor(take: Bool) {
        guard var g = game, let s = g.run?.survivorAsking else { return }
        g.answerSurvivor(take: take)
        game = g
        save()
        tell(take ? "\(s.name) follows you, keeping close." : "You leave \(s.name) behind.")
    }

    func goHome() {
        guard var g = game else { return }
        let text = g.goHome()
        game = g
        save()
        screen = .shelter
        audio.playAmbience(nil)
        audio.playMusic("day")
        audio.playHere("door_open")
        tell(text)
    }

    func flee() {
        guard var g = game else { return }
        for i in 0..<6 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.22) { self.audio.playHere("step_player") } }
        let text = g.flee()
        game = g
        save()
        screen = .shelter
        audio.playAmbience(nil)
        audio.playMusic("day")
        tell(text)
    }

    // MARK: - Fights

    func fightEncounter() {
        guard var g = game else { return }
        let b = g.encounterBattle()
        game = g
        begin(b, kind: .encounter)
    }

    func startNight(skipSupper: Bool = false) {
        guard var g = game else { return }
        var text = ""
        if !skipSupper { text = g.supper() }
        let b = g.nightBattle()
        game = g
        save()
        if !text.isEmpty { message = text; narrator.speak(text) }
        begin(b, kind: .night)
        narrator.say(Story.nightfall, interrupt: text.isEmpty)
    }

    func startTraining() {
        var b = Battle(night: 1, spawns: Waves.training(), loadout: Loadout(pistolClip: 8, pistolAmmo: 40, planks: 3),
                       barricades: [100, 100, 40, 100], met: Set(ZombieKind.allCases), seed: 7)
        b.marksmen = []
        tutorialStep = 0
        begin(b, kind: .training)
        narrator.say(Story.tutorial[0])
    }

    private func begin(_ b: Battle, kind: FightKind) {
        battle = b
        fight = kind
        paused = false
        lastHealthSpoken = b.loadout.health
        warnedWindows = []
        endFightTimer = 0
        screen = .battle
        audio.playMusic("chase")
        audio.playAmbience(kind == .encounter ? game?.run?.location.ambience : "amb_night")
        updateBattleText()
        startLoop()
    }

    private func startLoop() {
        stopLoop()
        let l = CADisplayLink(target: LinkTarget { [weak self] in self?.tick() }, selector: #selector(LinkTarget.fire))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
        lastTick = CACurrentMediaTime()
    }

    private func stopLoop() {
        link?.invalidate()
        link = nil
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.1, now - lastTick)
        lastTick = now
        guard var b = battle, !paused else { return }
        if b.over {
            endFightTimer += dt
            if endFightTimer > 1.2 { finishFight(b) }
            return
        }
        b.update(dt)
        tutorial(b)
        let events = b.takeEvents()
        battle = b
        for e in events { play(e, b) }
        if b.loadout.health < 40 {
            heartbeatTimer -= dt
            if heartbeatTimer <= 0 { heartbeatTimer = b.loadout.health < 20 ? 0.7 : 1.1; audio.playHere("heartbeat", volume: 0.8) }
        }
    }

    private func tutorial(_ b: Battle) {
        guard fight == .training else { return }
        let marks: [(Double, Int)] = [(5, 1), (16, 2), (28, 3), (50, 4)]
        for (time, step) in marks where b.time >= time && tutorialStep < step {
            tutorialStep = step
            narrator.say(Story.tutorial[step])
        }
    }

    /// A player action from the battle screen.
    func act(_ action: (inout Battle) -> Void) {
        guard var b = battle, !paused, !b.over else { return }
        action(&b)
        let events = b.takeEvents()
        battle = b
        for e in events { play(e, b) }
        updateBattleText()
    }

    func status() {
        guard let b = battle else { return }
        narrator.speak(b.status())
    }

    func pause(_ on: Bool) {
        paused = on
        if on {
            narrator.speak("Paused.")
        } else {
            lastTick = CACurrentMediaTime()
            narrator.speak("Back to it.")
        }
    }

    private func angle(_ side: Direction, _ b: Battle) -> Double { side.relative(to: b.facing).angle }

    private func play(_ e: BattleEvent, _ b: Battle) {
        switch e {
        case .spawned(let z), .groan(let z):
            let vol: Float = z.kind == .crawler ? 0.6 : 1
            audio.play("\(z.kind.rawValue)_groan", angle: angle(z.side, b), distance: z.distance, volume: vol)
        case .step(let z):
            let vol: Float = z.kind == .crawler ? 0.45 : (z.kind == .brute ? 1 : 0.7)
            audio.play("step_\(z.kind.rawValue)", angle: angle(z.side, b), distance: z.distance, volume: vol)
        case .shot(let w):
            audio.playHere(w == .pistol ? "pistol_shot" : "shotgun_shot")
            Haptics.shot()
        case .swing:
            audio.playHere("swing", volume: 0.8)
        case .hit(let z, let killed):
            audio.play("hit", angle: angle(z.side, b), distance: z.distance, volume: 0.8)
            if killed {
                audio.play("zombie_die", angle: angle(z.side, b), distance: z.distance)
                Haptics.heavy()
            }
            updateBattleText()
        case .missed:
            break
        case .emptyClick:
            audio.playHere("empty_click")
        case .reloadStarted(let w):
            audio.playHere(w == .pistol ? "reload_pistol" : "reload_shotgun")
        case .reloaded:
            updateBattleText()
        case .outOfAmmo(let w):
            narrator.speak(w == .pistol ? "Out of bullets! Use the crowbar, tap when they're right on you." : "Out of shells.")
        case .turned(let side):
            audio.playHere("step_player", volume: 0.35)
            var text = fight == .night ? side.windowName.capitalizedFirst : ""
            if let bars = b.barricades, bars[side.rawValue] < 100 { text += ", \(bars[side.rawValue])" }
            let n = b.zombies(on: side).count
            if fight != .night { text = n == 0 ? "Clear" : "" }
            if !text.isEmpty { narrator.speak(text) }
            updateBattleText()
        case .switched(let w):
            audio.playHere("switch_weapon")
            narrator.speak("\(w.name). \(b.clip) loaded.")
        case .barricadeHit(let side, let left):
            audio.play("barricade_hit", angle: angle(side, b), distance: 2)
            if left <= 35 && !warnedWindows.contains(side) {
                warnedWindows.insert(side)
                narrator.speak("The \(side.windowName) is breaking!")
            }
        case .barricadeBroken(let side):
            audio.play("barricade_break", angle: angle(side, b), distance: 2)
            Haptics.heavy()
            narrator.speak("The \(side.windowName) is broken! They're coming in.")
        case .repairStarted(let side):
            for i in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.6) { [weak self] in
                    guard let self, let bb = self.battle, bb.repairing > 0 else { return }
                    self.audio.play("hammer", angle: self.angle(side, bb), distance: 1.2)
                }
            }
        case .repaired(let side, let now):
            warnedWindows.remove(side)
            narrator.speak("Fixed, \(now).")
        case .noPlanks:
            narrator.speak("No planks left.")
        case .barricadeFull:
            narrator.speak("This window's solid.")
        case .hurt(let z, let health):
            audio.play("\(z.kind.rawValue)_groan", angle: angle(z.side, b), distance: 0.6)
            audio.playHere("hurt")
            Haptics.hurt()
            if lastHealthSpoken - health >= 20 || health <= 25 && lastHealthSpoken > 25 {
                lastHealthSpoken = health
                narrator.speak("Health \(health)!")
            }
            updateBattleText()
        case .scream(let z):
            audio.play("screamer_scream", angle: angle(z.side, b), distance: z.distance)
            narrator.speak("It screamed. More are coming.")
        case .helperShot(_, let z, let killed):
            audio.play("pistol_shot", angle: angle(z.side, b) + .pi, distance: 3, volume: 0.6)
            if killed { audio.play("zombie_die", angle: angle(z.side, b), distance: z.distance, volume: 0.8) }
        case .helperRepaired(_, let side):
            audio.play("hammer", angle: angle(side, b), distance: 1.5, volume: 0.6)
        case .firstMeeting(let kind):
            walt(Story.meet(kind))
        case .won:
            narrator.stop()
            Haptics.good()
        case .lost:
            narrator.stop()
            audio.playHere("hurt")
        }
    }

    func updateBattleText() {
        guard let b = battle else { return }
        var parts = ["Health \(b.loadout.health)", "\(b.weapon.name) \(b.clip)/\(b.reserve)"]
        if let bars = b.barricades { parts.append("\(b.facing.windowName.capitalizedFirst) \(bars[b.facing.rawValue])") }
        parts.append("\(b.remaining) left")
        battleText = parts.joined(separator: " · ")
    }

    private func finishFight(_ b: Battle) {
        stopLoop()
        battle = nil
        paused = false
        switch fight {
        case .training:
            trainingDone = true
            screen = .menu
            audio.playAmbience(nil)
            audio.playMusic("menu")
            if b.won { walt(Story.tutorial.last!) } else { tell("Training over. Try again any time.") }
        case .encounter:
            guard var g = game else { return }
            g.finishEncounter(b)
            game = g
            save()
            if g.phase == .dead { die() } else {
                screen = .scavenge
                audio.playMusic(nil)
                tell("They're down. You're still in \(g.run?.here.name ?? "the room"). Health \(g.health).")
            }
        case .night:
            guard var g = game else { return }
            let report = g.finishNight(b)
            game = g
            if g.mode == .survival { recordBest(g.nightsSurvived) }
            save()
            switch g.phase {
            case .dead: die()
            case .rescued:
                screen = .end
                audio.playAmbience(nil)
                audio.playMusic("rescued")
                walt(Story.rescued)
            default:
                screen = .shelter
                audio.playAmbience(nil)
                audio.playMusic("day")
                message = report
                walt(Story.survived)
                let morning = g.mode == .story ? Story.mornings[g.day] : nil
                narrator.onFinished = { [weak self] in
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.narrator.onFinished = nil
                        self.narrator.speak(report, interrupt: false)
                        if let morning { self.narrator.say(morning, interrupt: false) }
                    }
                }
            }
        }
    }

    private func die() {
        screen = .end
        audio.playAmbience(nil)
        audio.playMusic("dead")
        if let g = game, g.mode == .survival { recordBest(g.nightsSurvived) }
        walt(Story.died)
        save()
    }

    private func recordBest(_ nights: Int) {
        if nights > bestNights {
            bestNights = nights
            UserDefaults.standard.set(nights, forKey: "bestNights")
        }
    }
}

/// CADisplayLink holds its target strongly, so it gets this small object instead of the store.
final class LinkTarget: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func fire() { action() }
}
