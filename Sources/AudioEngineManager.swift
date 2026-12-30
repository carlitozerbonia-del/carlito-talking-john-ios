import Foundation
import AVFoundation

final class AudioEngineManager: ObservableObject {
    @Published var micMeter: Float = 0.0
    @Published var mouthOpen: Float = 0.0
    @Published var isSpeaking: Bool = false
    @Published var autoListenEnabled: Bool = true
    @Published var statusText: String = "Auto-Listen ON: Speak anytime (up to 3 min)!"
    @Published var pitchIndex: Int = 0

    let pitchValues: [Float] = [1.45, 1.75, 0.72, 0.58, 2.05]
    let pitchLabels: [String] = [
        "PITCH: DOG (1.45x)",
        "PITCH: CHIPMUNK (1.75x)",
        "PITCH: DEEP BOSS (0.72x)",
        "PITCH: SLOW-MO (0.58x)",
        "PITCH: HYPER (2.05x)"
    ]

    var onSelfTalk: ((String, String) -> Void)?

    private let engine = AVAudioEngine()
    private let voicePlayer = AVAudioPlayerNode()
    private let sfxPlayer = AVAudioPlayerNode()
    private let varispeed = AVAudioUnitVarispeed()

    private let sfxSampleRate: Double = 22050.0
    private var inputSampleRate: Double = 44100.0
    private var isEngineRunning = false
    private var gamePaused = false

    private var capturedSamples: [Float] = []
    private var isCapturing = false
    private var lastVoiceTime: Date = Date()
    private var lastIdleTime: Date = Date()
    private let maxRecordSeconds: Double = 180.0 // 3 minutes max
    private let silenceStopSeconds: TimeInterval = 0.9
    private let idleSelfTalkSeconds: TimeInterval = 20.0
    private let voiceStartRMS: Float = 0.032
    private let voiceKeepRMS: Float = 0.022

    private var mouthTimer: Timer?
    private let audioQueue = DispatchQueue(label: "com.carlito.talkingjohn.audio")

    init() {
        setupAndStart()
    }

    func cyclePitch() {
        pitchIndex = (pitchIndex + 1) % pitchValues.count
    }

    func setGamePaused(_ paused: Bool) {
        gamePaused = paused
        if paused {
            audioQueue.async {
                self.isCapturing = false
                self.capturedSamples.removeAll(keepingCapacity: false)
            }
            DispatchQueue.main.async {
                self.micMeter = 0
                self.statusText = "BONE CATCH: Drag John left/right! Avoid peppers!"
            }
        } else {
            audioQueue.async {
                self.lastIdleTime = Date()
            }
            DispatchQueue.main.async {
                self.statusText = self.autoListenEnabled
                    ? "Auto-Listen ON: Speak anytime (up to 3 min)!"
                    : "Auto-Listen PAUSED. Tap button to resume."
            }
        }
    }

    func toggleAutoListen() {
        autoListenEnabled.toggle()
        if autoListenEnabled {
            audioQueue.async {
                self.lastIdleTime = Date()
                self.isCapturing = false
                self.capturedSamples.removeAll(keepingCapacity: false)
            }
            statusText = "Auto-Listen ON: Speak anytime (up to 3 min)!"
        } else {
            audioQueue.async {
                self.isCapturing = false
                self.capturedSamples.removeAll(keepingCapacity: false)
            }
            micMeter = 0
            statusText = "Auto-Listen PAUSED. Tap button to resume."
        }
    }

    private func setupAndStart() {
        let session = AVAudioSession.sharedInstance()
        session.requestRecordPermission { [weak self] granted in
            guard let self = self else { return }
            if !granted {
                DispatchQueue.main.async {
                    self.statusText = "Enable Microphone in iOS Settings for Auto-Listen!"
                }
                return
            }
            self.startAudioEngine()
        }
    }

    private func startAudioEngine() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)

            let inputNode = engine.inputNode
            let inputFormat = inputNode.outputFormat(forBus: 0)
            inputSampleRate = inputFormat.sampleRate > 0 ? inputFormat.sampleRate : 44100.0

            engine.attach(voicePlayer)
            engine.attach(sfxPlayer)
            engine.attach(varispeed)

            let monoVoiceFmt = AVAudioFormat(standardFormatWithSampleRate: inputSampleRate, channels: 1)
            let monoSfxFmt = AVAudioFormat(standardFormatWithSampleRate: sfxSampleRate, channels: 1)

            engine.connect(voicePlayer, to: varispeed, format: monoVoiceFmt)
            engine.connect(varispeed, to: engine.mainMixerNode, format: monoVoiceFmt)
            engine.connect(sfxPlayer, to: engine.mainMixerNode, format: monoSfxFmt)

            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
                self?.processMicBuffer(buffer)
            }

            engine.prepare()
            try engine.start()
            isEngineRunning = true
        } catch {
            DispatchQueue.main.async {
                self.statusText = "Audio setup error: \(error.localizedDescription)"
            }
        }
    }

    private func processMicBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }
        let ptr = channelData[0]

        var sumSq: Float = 0
        for i in 0..<frameCount {
            let s = ptr[i]
            sumSq += s * s
        }
        let rms = sqrt(sumSq / Float(frameCount))
        let meterVal = min(1.0, rms / 0.14)

        audioQueue.async {
            guard self.autoListenEnabled, !self.gamePaused, !self.isSpeaking else {
                DispatchQueue.main.async { self.micMeter = 0 }
                return
            }

            DispatchQueue.main.async { self.micMeter = meterVal }
            let now = Date()

            if !self.isCapturing {
                if rms >= self.voiceStartRMS {
                    self.isCapturing = true
                    self.lastVoiceTime = now
                    self.capturedSamples.removeAll(keepingCapacity: true)
                    for i in 0..<frameCount { self.capturedSamples.append(ptr[i]) }
                    DispatchQueue.main.async {
                        self.statusText = "John hears you! Listening (max 3:00)..."
                    }
                } else if now.timeIntervalSince(self.lastIdleTime) >= self.idleSelfTalkSeconds {
                    self.lastIdleTime = now
                    self.triggerSelfTalk()
                }
            } else {
                for i in 0..<frameCount { self.capturedSamples.append(ptr[i]) }
                if rms >= self.voiceKeepRMS {
                    self.lastVoiceTime = now
                }
                let maxSamples = Int(self.inputSampleRate * self.maxRecordSeconds)
                if self.capturedSamples.count >= maxSamples {
                    let clip = self.capturedSamples
                    self.capturedSamples.removeAll(keepingCapacity: false)
                    self.isCapturing = false
                    DispatchQueue.main.async {
                        self.statusText = "3-minute limit reached! Repeating..."
                    }
                    self.playVoiceClip(clip)
                } else if now.timeIntervalSince(self.lastVoiceTime) >= self.silenceStopSeconds {
                    let clip = self.capturedSamples
                    self.capturedSamples.removeAll(keepingCapacity: false)
                    self.isCapturing = false
                    if clip.count >= Int(self.inputSampleRate * 0.15) {
                        self.playVoiceClip(clip)
                    } else {
                        DispatchQueue.main.async {
                            self.statusText = "Auto-Listen ON: Speak anytime (up to 3 min)!"
                        }
                    }
                }
            }
        }
    }

    private func playVoiceClip(_ samples: [Float]) {
        guard isEngineRunning, !samples.isEmpty else { return }
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: inputSampleRate, channels: 1),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        if let dst = buf.floatChannelData?[0] {
            for i in 0..<samples.count { dst[i] = samples[i] }
        }

        let rate = pitchValues[pitchIndex]
        DispatchQueue.main.async {
            self.isSpeaking = true
            self.statusText = "John is repeating at \(rate)x!"
            self.startMouthAnimation(duration: Double(samples.count) / (self.inputSampleRate * Double(rate)))
        }

        varispeed.rate = rate
        voicePlayer.stop()
        voicePlayer.scheduleBuffer(buf, at: nil, options: []) { [weak self] in
            self?.audioQueue.async {
                self?.lastIdleTime = Date()
            }
            DispatchQueue.main.async {
                self?.isSpeaking = false
                self?.mouthOpen = 0
                if let self = self, self.autoListenEnabled, !self.gamePaused {
                    self.statusText = "Auto-Listen ON: Speak anytime (up to 3 min)!"
                }
            }
        }
        voicePlayer.play()
    }

    private func startMouthAnimation(duration: Double) {
        mouthTimer?.invalidate()
        let start = Date()
        mouthTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            let elapsed = Date().timeIntervalSince(start)
            if elapsed >= duration || !self.isSpeaking {
                self.mouthOpen = 0
                t.invalidate()
                return
            }
            self.mouthOpen = Float(0.35 + 0.55 * abs(sin(elapsed * 22.0)))
        }
    }

    private func triggerSelfTalk() {
        let pick = Int.random(in: 0..<5)
        DispatchQueue.main.async {
            switch pick {
            case 0:
                self.onSelfTalk?("bark", "John: WOOF! Anybody there?")
                self.playBark()
            case 1:
                self.onSelfTalk?("bark", "John: AWOOOOO! Talk to me!")
                self.playHowl()
            case 2:
                self.onSelfTalk?("giggle", "John: Hehe! *squeak*")
                self.playSqueak()
            case 3:
                self.onSelfTalk?("bone", "John: *chomp chomp* Want a bone?")
                self.playChomp()
            default:
                self.onSelfTalk?("dance", "John: Let's dance!")
                self.playDiscoBeat()
            }
        }
    }

    private func playSfxSamples(_ samples: [Float]) {
        guard isEngineRunning, !samples.isEmpty else { return }
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sfxSampleRate, channels: 1),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        if let dst = buf.floatChannelData?[0] {
            for i in 0..<samples.count { dst[i] = samples[i] }
        }
        DispatchQueue.main.async {
            self.isSpeaking = true
        }
        sfxPlayer.stop()
        sfxPlayer.scheduleBuffer(buf, at: nil, options: []) { [weak self] in
            self?.audioQueue.async {
                self?.lastIdleTime = Date()
            }
            DispatchQueue.main.async {
                self?.isSpeaking = false
            }
        }
        sfxPlayer.play()
    }

    // MARK: - Procedural Soundboard SFX

    func playBark() {
        let n = Int(sfxSampleRate * 0.52)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let local = (t < 0.24) ? t : (t >= 0.27 ? t - 0.27 : -1.0)
            if local < 0 || local > 0.20 { continue }
            let f1 = 440.0 * exp(-local * 7.5) + 140.0
            let f2 = f1 * 2.15
            let env = sin(min(1.0, local / 0.025) * .pi * 0.5) * exp(-local * 11.0)
            let wave = sin(2.0 * .pi * f1 * t) * 0.65 + sin(2.0 * .pi * f2 * t) * 0.25
            out[i] = Float(wave * env * 0.65)
        }
        playSfxSamples(out)
    }

    func playHowl() {
        let n = Int(sfxSampleRate * 1.15)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let vib = sin(2.0 * .pi * 5.8 * t) * 14.0
            let f = 290.0 + sin(.pi * t / 1.15) * 310.0 + vib
            let env = sin(.pi * t / 1.15)
            let wave = sin(2.0 * .pi * f * t) * 0.72 + sin(2.0 * .pi * f * 2.0 * t) * 0.28
            out[i] = Float(wave * env * 0.55)
        }
        playSfxSamples(out)
    }

    func playSqueak() {
        let n = Int(sfxSampleRate * 0.30)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let f = 1400.0 + sin(t * 40.0) * 350.0
            let env = 1.0 - (t / 0.30)
            out[i] = Float(sin(2.0 * .pi * f * t) * env * 0.45)
        }
        playSfxSamples(out)
    }

    func playChomp() {
        let n = Int(sfxSampleRate * 0.50)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let mod = t.truncatingRemainder(dividingBy: 0.16)
            let gate = mod < 0.08 ? 1.0 : 0.0
            let f = 260.0 + (mod * 1200.0)
            out[i] = Float(sin(2.0 * .pi * f * t) * gate * 0.50)
        }
        playSfxSamples(out)
    }

    func playSnowSplat() {
        let n = Int(sfxSampleRate * 0.42)
        var out = [Float](repeating: 0, count: n)
        var lp = 0.0
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let noise = Double.random(in: -1.0...1.0)
            lp = lp * 0.78 + noise * 0.22
            let thump = sin(2.0 * .pi * (180.0 * exp(-t * 14.0) + 55.0) * t)
            let env = exp(-t * 8.5)
            out[i] = Float((lp * 0.65 + thump * 0.45) * env * 0.60)
        }
        playSfxSamples(out)
    }

    func playDiscoBeat() {
        let n = Int(sfxSampleRate * 0.88)
        var out = [Float](repeating: 0, count: n)
        let notes = [261.63, 329.63, 392.00, 523.25]
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let step = min(3, Int(t / 0.22))
            let lt = t - Double(step) * 0.22
            let f = notes[step]
            let env = exp(-lt * 6.5)
            let bass = sin(2.0 * .pi * (f * 0.5) * t) * 0.45
            let lead = sin(2.0 * .pi * f * t) * 0.45 + sin(2.0 * .pi * f * 2.0 * t) * 0.15
            out[i] = Float((bass + lead) * env * 0.55)
        }
        playSfxSamples(out)
    }

    func playBurp() {
        let n = Int(sfxSampleRate * 0.68)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let f = 78.0 + sin(t * 26.0) * 16.0 - t * 22.0
            let pulse = sin(2.0 * .pi * f * t) + 0.5 * sin(2.0 * .pi * f * 2.0 * t)
            let env = sin(min(1.0, t / 0.08) * .pi * 0.5) * exp(-max(0.0, t - 0.18) * 3.8)
            let noise = Double.random(in: -0.2...0.2)
            out[i] = Float((pulse * 0.55 + noise) * env * 0.55)
        }
        playSfxSamples(out)
    }

    func playYelp() {
        let n = Int(sfxSampleRate * 0.55)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let f = 500.0 + t * 1400.0
            let env = 1.0 - (t / 0.55)
            out[i] = Float(sin(2.0 * .pi * f * t) * env * 0.55)
        }
        playSfxSamples(out)
    }

    func playFart() {
        let n = Int(sfxSampleRate * 0.55)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sfxSampleRate
            let f = 95.0 - t * 40.0
            let sq = sin(2.0 * .pi * f * t) > 0 ? 1.0 : -1.0
            let env = 1.0 - (t / 0.55)
            let noise = Double.random(in: -0.5...0.5)
            out[i] = Float((sq * 0.7 + noise * 0.5) * env * 0.50)
        }
        playSfxSamples(out)
    }
}
