import AVFoundation

/// Plays everything: 3D sound effects placed around you (best with headphones), ambience loops and music.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private let environment = AVAudioEnvironmentNode()
    private var pool: [AVAudioPlayerNode] = []
    private var next = 0
    private let ambience = AVAudioPlayerNode()
    private let music = AVAudioPlayerNode()
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var variants: [String: [String]] = [:]
    private var musicName: String?
    private var ambienceName: String?
    private let monoFormat = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!

    var effectsVolume: Float = 1 { didSet { environment.outputVolume = effectsVolume } }
    var musicVolume: Float = 0.6 { didSet { music.volume = musicVolume } }

    init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        engine.attach(environment)
        engine.connect(environment, to: engine.mainMixerNode, format: nil)
        environment.renderingAlgorithm = .HRTFHQ
        environment.distanceAttenuationParameters.distanceAttenuationModel = .inverse
        environment.distanceAttenuationParameters.referenceDistance = 1.5
        environment.distanceAttenuationParameters.maximumDistance = 40
        environment.distanceAttenuationParameters.rolloffFactor = 0.9
        environment.reverbParameters.enable = true
        environment.reverbParameters.loadFactoryReverbPreset(.mediumRoom)
        environment.reverbParameters.level = -14
        environment.listenerPosition = AVAudio3DPoint(x: 0, y: 0, z: 0)

        for _ in 0..<24 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: environment, format: monoFormat)
            p.renderingAlgorithm = .HRTFHQ
            p.reverbBlend = 0.15
            pool.append(p)
        }
        for p in [ambience, music] {
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: stereoFormat)
        }
        ambience.volume = 0.5
        music.volume = musicVolume
        loadAll()
        start()
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.start()
        }
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.start()
        }
    }

    func start() {
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
        for p in pool + [ambience, music] where !p.isPlaying { p.play() }
        if let m = musicName { musicName = nil; playMusic(m) }
        if let a = ambienceName { ambienceName = nil; playAmbience(a) }
    }

    private func loadAll() {
        for folder in ["Sounds", "Music"] {
            guard let urls = Bundle.main.urls(forResourcesWithExtension: "m4a", subdirectory: folder) else { continue }
            for url in urls {
                let name = url.deletingPathExtension().lastPathComponent
                if folder == "Music" { continue }  // music is read when it's needed
                if let b = read(url, format: name.hasPrefix("amb_") ? stereoFormat : monoFormat) { buffers[name] = b }
            }
        }
        // "walker_groan_3" belongs to the group "walker_groan", so a random one can be picked.
        for name in buffers.keys {
            if let r = name.range(of: "_[0-9]+$", options: .regularExpression) {
                variants[String(name[..<r.lowerBound]), default: []].append(name)
            } else {
                variants[name, default: []].append(name)
            }
        }
    }

    private func read(_ url: URL, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let frames = AVAudioFrameCount(file.length)
        guard let raw = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else { return nil }
        try? file.read(into: raw)
        if file.processingFormat == format { return raw }
        // Convert to the format the players use.
        guard let converter = AVAudioConverter(from: file.processingFormat, to: format) else { return nil }
        let ratio = format.sampleRate / file.processingFormat.sampleRate
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(frames) * ratio) + 1024) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return raw
        }
        return error == nil ? out : nil
    }

    /// Plays a sound (a random one from its group) at a place around you.
    /// `angle` is in radians, clockwise from straight ahead; `distance` is in meters.
    func play(_ group: String, angle: Double = 0, distance: Double = 1, volume: Float = 1, rate: Float = 1) {
        guard let name = variants[group]?.randomElement() ?? (buffers[group] != nil ? group : nil),
              let buffer = buffers[name] else { return }
        start()
        let player = pool[next]
        next = (next + 1) % pool.count
        let d = max(0.4, distance)
        player.position = AVAudio3DPoint(x: Float(sin(angle) * d), y: 0, z: Float(-cos(angle) * d))
        player.volume = volume
        player.rate = rate
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
    }

    /// Plays a sound right on top of you (your own gun, your footsteps).
    func playHere(_ group: String, volume: Float = 1) { play(group, angle: 0, distance: 0.4, volume: volume) }

    func playAmbience(_ name: String?) {
        guard name != ambienceName else { return }
        ambienceName = name
        ambience.stop()
        guard let name, let b = buffers[name] else { return }
        start()
        ambience.scheduleBuffer(b, at: nil, options: [.loops], completionHandler: nil)
        ambience.play()
    }

    func playMusic(_ name: String?) {
        guard name != musicName else { return }
        musicName = name
        music.stop()
        guard let name, let url = Bundle.main.url(forResource: name, withExtension: "m4a", subdirectory: "Music"),
              let b = read(url, format: stereoFormat) else { return }
        start()
        music.scheduleBuffer(b, at: nil, options: [.loops], completionHandler: nil)
        music.volume = musicVolume
        music.play()
    }

    /// Music quieter while something important is being said or a fight is on.
    func duckMusic(_ on: Bool) { music.volume = on ? musicVolume * 0.4 : musicVolume }
}
