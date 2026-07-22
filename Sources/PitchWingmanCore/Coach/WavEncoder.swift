import Foundation

/// Wraps raw mono Int16 little-endian PCM in a canonical 44-byte WAV header.
/// Hume's streaming prosody model wants a self-describing container, so we
/// build a minimal `RIFF/WAVE/fmt /data` file around the samples we already have.
enum WavEncoder {
    /// - Parameters:
    ///   - pcm16: interleaved mono Int16 LE samples (exactly what `AudioChunk.pcm16` carries).
    ///   - sampleRate: samples per second for the chunk.
    /// - Returns: a complete WAV file as `Data` (44-byte header + samples).
    static func wav(fromPCM16 pcm: Data, sampleRate: Double) -> Data {
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let sr = UInt32(max(1, sampleRate))
        let bytesPerSample = UInt32(bitsPerSample / 8)
        let byteRate = sr * UInt32(channels) * bytesPerSample
        let blockAlign = channels * UInt16(bytesPerSample)
        let dataLen = UInt32(pcm.count)
        let riffChunkSize = 36 + dataLen

        var out = Data(capacity: 44 + pcm.count)

        func ascii(_ s: String) { out.append(contentsOf: s.utf8) }
        func le32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { out.append(contentsOf: $0) } }
        func le16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { out.append(contentsOf: $0) } }

        // RIFF header
        ascii("RIFF"); le32(riffChunkSize); ascii("WAVE")
        // fmt sub-chunk (PCM, 16 bytes)
        ascii("fmt "); le32(16); le16(1) /* PCM */; le16(channels)
        le32(sr); le32(byteRate); le16(blockAlign); le16(bitsPerSample)
        // data sub-chunk
        ascii("data"); le32(dataLen)
        out.append(pcm)

        return out
    }
}
