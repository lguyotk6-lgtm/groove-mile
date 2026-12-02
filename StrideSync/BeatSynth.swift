import AVFoundation

/// A 16-step pattern description used to synthesize a seamless loop for a built-in track.
struct BeatStyle {
    var kick: String
    var snare: String
    var hat: String
    var bass: String
    /// Bass root frequency in Hz.
    var root: Double
    /// Semitone offset of each bar's chord; one entry per bar.
    var progression: [Int]
    var minor: Bool
    var pad: Float
    var arp: Bool
}

enum BeatSynth {
    static func render(_ style: BeatStyle, bpm: Double, sampleRate sr: Double = 44_100) -> AVAudioPCMBuffer {
        let bars = style.progression.count
        let step = 60.0 / bpm / 4.0
        let n = Int((Double(bars * 16) * step * sr).rounded())
        let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n))!
        buffer.frameLength = AVAudioFrameCount(n)
        let left = buffer.floatChannelData![0]
        let right = buffer.floatChannelData![1]
        left.update(repeating: 0, count: n)
        right.update(repeating: 0, count: n)

        var seed: UInt32 = 0x1234_5678
        func noise() -> Float {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Float(seed >> 8) / Float(1 << 23) - 1
        }

        // Writes wrap around the end of the buffer so the loop is seamless.
        func add(_ start: Int, seconds: Double, pan: Float = 0, _ voice: (Double) -> Float) {
            let len = Int(seconds * sr)
            let gl = min(1, 1 - pan), gr = min(1, 1 + pan)
            for j in 0..<len {
                let s = voice(Double(j) / sr)
                let i = (start + j) % n
                left[i] += s * gl
                right[i] += s * gr
            }
        }

        func pattern(_ p: String) -> [Bool] { p.map { $0 != "." } }
        let kick = pattern(style.kick), snare = pattern(style.snare)
        let hat = pattern(style.hat), bass = pattern(style.bass)
        let third = style.minor ? 3.0 : 4.0
        let arpNotes = [0.0, third, 7.0, 12.0]

        for bar in 0..<bars {
            let rootHz = style.root * pow(2, Double(style.progression[bar]) / 12)
            let barStart = Double(bar * 16) * step

            for s in 0..<16 {
                let start = Int(((barStart + Double(s) * step) * sr).rounded())
                if kick[s] {
                    var phase = 0.0
                    add(start, seconds: 0.4) { t in
                        phase += 2 * .pi * (45 + 110 * exp(-t * 28)) / sr
                        return Float(sin(phase) * exp(-t * 7) * 0.9)
                    }
                }
                if snare[s] {
                    add(start, seconds: 0.25, pan: -0.05) { t in
                        Float(exp(-t * 18)) * noise() * 0.32 + Float(sin(2 * .pi * 185 * t) * exp(-t * 30) * 0.22)
                    }
                }
                if hat[s] {
                    var prev: Float = 0
                    let accent: Float = s % 4 == 2 ? 1 : 0.6
                    add(start, seconds: 0.07, pan: 0.35) { t in
                        let x = noise()
                        defer { prev = x }
                        return (x - prev) * Float(exp(-t * 70)) * 0.12 * accent
                    }
                }
                if bass[s] {
                    add(start, seconds: step * 1.7) { t in
                        let env = min(1, t / 0.005) * exp(-t * 5)
                        let ph = 2 * Double.pi * rootHz * t
                        return Float((sin(ph) + 0.35 * sin(2 * ph) + 0.15 * sin(3 * ph)) * env * 0.28)
                    }
                }
                if style.arp && s % 2 == 0 {
                    let f = rootHz * 4 * pow(2, arpNotes[(s / 2) % 4] / 12)
                    add(start, seconds: step * 2, pan: s % 4 == 0 ? -0.4 : 0.4) { t in
                        let ph = 2 * Double.pi * f * t
                        return Float((sin(ph) + 0.4 * sin(2 * ph)) * min(1, t / 0.003) * exp(-t * 14) * 0.07)
                    }
                }
            }

            if style.pad > 0 {
                let start = Int((barStart * sr).rounded())
                let barLen = 16 * step
                for (k, interval) in [0.0, third, 7.0].enumerated() {
                    let f = rootHz * 2 * pow(2, interval / 12)
                    add(start, seconds: barLen, pan: [-0.4, 0, 0.4][k]) { t in
                        let env = min(1, t / 0.15) * min(1, (barLen - t) / 0.1)
                        return Float((sin(2 * .pi * f * t) + 0.5 * sin(2 * .pi * f * 1.003 * t)) * env) * style.pad
                    }
                }
            }
        }

        for i in 0..<n {
            left[i] = tanhf(left[i])
            right[i] = tanhf(right[i])
        }
        return buffer
    }
}
