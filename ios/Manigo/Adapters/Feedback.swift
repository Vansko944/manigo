import AVFoundation
import UIKit

/// Sons synthétisés (timbres du jeu web d'origine) et vibrations. Le bouton silence de l'iPhone est respecté.
@MainActor
final class Feedback {
    static let shared = Feedback()

    enum Cue { case alert, innocents, saboteurs, neutral }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var connected = false

    func play(_ cue: Cue) {
        let h = UINotificationFeedbackGenerator()
        switch cue {
        case .alert: h.notificationOccurred(.warning)
        case .innocents: h.notificationOccurred(.success)
        case .saboteurs: h.notificationOccurred(.error)
        case .neutral: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        sound(notes(cue))
    }

    func thud() { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }

    /// (fréquence, début, durée, volume, attaque)
    private typealias Note = (f: Double, at: Double, d: Double, v: Double, a: Double)

    private func notes(_ cue: Cue) -> [Note] {
        func mallet(_ f: Double, _ t: Double, _ d: Double) -> [Note] { [(f, t, d, 0.16, 0.006), (f * 4, t, d * 0.18, 0.03, 0.003)] }
        func bell(_ f: Double, _ t: Double, _ d: Double) -> [Note] { [(f, t, d, 0.14, 0.008), (f * 2.76, t, d * 0.45, 0.04, 0.005)] }
        func pad(_ f: Double, _ t: Double, _ d: Double) -> [Note] { [(f, t, d, 0.14, 0.12), (f * 1.004, t, d, 0.1, 0.12)] }
        switch cue {
        case .alert: return bell(659, 0, 0.9) + bell(523, 0.28, 1.2)
        case .innocents: return mallet(523, 0, 0.7) + mallet(659, 0.14, 0.7) + mallet(784, 0.28, 0.8) + bell(1047, 0.44, 1.8)
        case .saboteurs: return pad(147, 0, 1.1) + pad(175, 0, 1.1) + pad(110, 0.6, 2) + pad(131, 0.6, 2)
        case .neutral: return mallet(392, 0, 0.8) + mallet(330, 0.28, 1)
        }
    }

    private func sound(_ notes: [Note]) {
        let rate = format.sampleRate
        let length = notes.map { $0.at + $0.d }.max() ?? 0
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length * rate)),
              let out = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = buffer.frameCapacity
        for i in 0..<Int(buffer.frameLength) { out[i] = 0 }
        for n in notes {
            let start = Int(n.at * rate)
            for i in 0..<min(Int(n.d * rate), Int(buffer.frameLength) - start) {
                let t = Double(i) / rate
                let envelope = t < n.a ? t / n.a : exp(-6 * (t - n.a) / n.d)
                out[start + i] += Float(n.v * envelope * sin(2 * .pi * n.f * t))
            }
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient)
            if !connected {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                connected = true
            }
            if !engine.isRunning { try engine.start() }
            player.scheduleBuffer(buffer, at: nil, options: .interrupts)
            player.play()
        } catch { /* le jeu reste jouable sans son */ }
    }
}
