import SwiftUI
import UIKit

struct BattleView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ZStack {
            BattleTouchArea(
                onTap: { store.act { $0.shoot() } },
                onSwipe: { dir in
                    switch dir {
                    case .left: store.act { $0.turn(-1) }
                    case .right: store.act { $0.turn(1) }
                    case .down: store.act { $0.reload() }
                    case .up: store.status()
                    default: break
                    }
                },
                onHold: { store.act { $0.startRepair() } },
                onTwoFingerTap: { store.act { $0.switchWeapon() } },
                onPause: { store.pause(true) }
            )
            .ignoresSafeArea()

            VStack {
                Text(store.battleText)
                    .font(.system(.headline, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 20)
                    .accessibilityHidden(true)
                Spacer()
                Text("Swipe left or right to turn · Tap to shoot · Swipe down to reload · Swipe up for status · Hold to fix a window · Two-finger swipe up to pause")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.45))
                    .padding()
                    .accessibilityHidden(true)
            }
            .allowsHitTesting(false)

            if store.paused { PauseOverlay() }
        }
    }
}

struct PauseOverlay: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Header(title: "Paused")
                    BigButton(title: "Resume") { store.pause(false) }
                    Text(HowToPlayView.controls)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if store.fight == .encounter {
                        BigButton(title: "Run for it", hint: "Back to the shelter, dropping half of what you found") {
                            store.paused = false
                            store.flee()
                        }
                    }
                    BigButton(title: "Quit to menu",
                              hint: store.fight == .night ? "The night starts over when you come back" : nil,
                              role: .destructive) { store.toMenu() }
                }
                .padding()
            }
        }
        .accessibilityAddTraits(.isModal)
    }
}

/// The whole screen as one touch area. With VoiceOver on it lets touches through (direct interaction),
/// so swipes and taps go to the game.
struct BattleTouchArea: UIViewRepresentable {
    var onTap: () -> Void
    var onSwipe: (UISwipeGestureRecognizer.Direction) -> Void
    var onHold: () -> Void
    var onTwoFingerTap: () -> Void
    var onPause: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.coordinator = context.coordinator
        return v
    }

    func updateUIView(_ v: TouchView, context: Context) { context.coordinator.parent = self }
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject {
        var parent: BattleTouchArea
        init(parent: BattleTouchArea) { self.parent = parent }
        @objc func tap() { parent.onTap() }
        @objc func twoTap() { parent.onTwoFingerTap() }
        @objc func swipe(_ g: UISwipeGestureRecognizer) { parent.onSwipe(g.direction) }
        @objc func pause() { parent.onPause() }
        @objc func hold(_ g: UILongPressGestureRecognizer) { if g.state == .began { parent.onHold() } }
    }

    final class TouchView: UIView {
        weak var coordinator: Coordinator? { didSet { setUp() } }

        func setUp() {
            guard let c = coordinator, gestureRecognizers?.isEmpty ?? true else { return }
            backgroundColor = .black
            isMultipleTouchEnabled = true
            isAccessibilityElement = true
            accessibilityLabel = "Fight"
            accessibilityHint = "Swipe left or right to turn. Tap to shoot. Swipe down to reload. Swipe up to hear how you're doing. Hold a finger down to fix a window. Two-finger swipe up to pause."
            accessibilityTraits = [.allowsDirectInteraction]

            for d: UISwipeGestureRecognizer.Direction in [.left, .right, .up, .down] {
                let s = UISwipeGestureRecognizer(target: c, action: #selector(Coordinator.swipe(_:)))
                s.direction = d
                addGestureRecognizer(s)
            }
            let pause = UISwipeGestureRecognizer(target: c, action: #selector(Coordinator.pause))
            pause.direction = .up
            pause.numberOfTouchesRequired = 2
            addGestureRecognizer(pause)

            let twoTap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.twoTap))
            twoTap.numberOfTouchesRequired = 2
            addGestureRecognizer(twoTap)

            let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap))
            tap.require(toFail: twoTap)
            addGestureRecognizer(tap)

            let hold = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold(_:)))
            hold.minimumPressDuration = 0.6
            addGestureRecognizer(hold)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    UIAccessibility.post(notification: .screenChanged, argument: self)
                }
            }
        }

        /// The VoiceOver magic tap (two-finger double tap) pauses too.
        override func accessibilityPerformMagicTap() -> Bool {
            coordinator?.pause()
            return true
        }
    }
}
