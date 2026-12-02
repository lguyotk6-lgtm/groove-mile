import AVFoundation

struct LoadedAudio: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    let bpm: Double?
}

enum AudioLoader {
    static func load(url: URL) async throws -> LoadedAudio {
        try await Task.detached(priority: .userInitiated) { try read(url) }.value
    }

    private static func read(_ url: URL) throws -> LoadedAudio {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try file.read(into: buffer)
        return LoadedAudio(buffer: buffer, bpm: estimateBPM(buffer))
    }

    /// Onset-envelope autocorrelation over the first minute of audio.
    static func estimateBPM(_ buffer: AVAudioPCMBuffer) -> Double? {
        guard let data = buffer.floatChannelData else { return nil }
        let sr = buffer.format.sampleRate
        let channels = Int(buffer.format.channelCount)
        let envRate = 200.0
        let hop = Int(sr / envRate)
        let count = min(Int(buffer.frameLength), Int(sr * 60)) / hop
        guard count > Int(envRate * 5) else { return nil }

        var envelope = [Float](repeating: 0, count: count)
        for i in 0..<count {
            var energy: Float = 0
            for c in 0..<channels {
                let p = data[c] + i * hop
                for j in 0..<hop { energy += p[j] * p[j] }
            }
            envelope[i] = sqrt(energy)
        }
        var onset = [Float](repeating: 0, count: count)
        for i in 1..<count { onset[i] = max(0, envelope[i] - envelope[i - 1]) }

        var bestLag = 0
        var best: Float = 0
        for lag in Int(envRate * 60 / 190)...Int(envRate * 60 / 70) {
            var score: Float = 0
            for i in lag..<count { score += onset[i] * onset[i - lag] }
            if score > best { best = score; bestLag = lag }
        }
        guard bestLag > 0 else { return nil }
        var bpm = envRate * 60 / Double(bestLag)
        while bpm < 80 { bpm *= 2 }
        while bpm > 190 { bpm /= 2 }
        return bpm.rounded()
    }
}
