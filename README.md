# Outbreak 97

An audio zombie survival game for iPhone, made for VoiceOver and headphones. Blind and sighted players play the same game.

Millbrook, October 1997. The dead are walking. Walt, an old radio man, talks to you over a walkie-talkie: the army will send a
helicopter in ten days. By day you scavenge the town room by room, quietly, because noise brings zombies. By night you hold your
shelter: zombies come at the four windows in 3D sound, and you turn, shoot, reload and nail planks over the windows they're breaking.

- **Story**: ten nights, then the helicopter. **Survival**: no rescue, how long can you last. **Training**: learn the controls.
- Zombies: walkers, runners, crawlers, screamers (call more zombies) and brutes.
- People you rescue help: mechanic, medic, marksman, scavenger.

## Layout

- `Outbreak97/Core`: the game rules (fights, scavenging, days, story text). Pure Swift, no sound or screen code, so it runs
  and is tested on Linux too. A robot player plays every night and the whole story to check the balance: `swift test`.
- `Outbreak97/App` and `Outbreak97/Views`: the iPhone app (SwiftUI screens, 3D sound with AVAudioEngine, the narrator, haptics).
- `Outbreak97/Audio`: sounds, music and Walt's recorded lines. `tools/make_audio.py` makes the sounds and music.
- `project.yml`: XcodeGen spec. The Xcode project is generated, not committed.

## Builds

GitHub Actions runs the tests and an unsigned iPhone build on every push (`build-check.yml`).
**TestFlight**: Actions tab, *TestFlight*, *Run workflow*. It needs the same repository secrets as the other games:
`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `MATCH_PASSWORD`, `CERTS_REPO_TOKEN`. The first run registers the bundle ID
`com.leoproductions.outbreak97`; then create the app in App Store Connect with that bundle ID and run it again.
