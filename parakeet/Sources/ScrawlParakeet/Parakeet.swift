import AVFAudio
import FluidAudio
import Foundation

/// Scrawl's command protocol uses whole milliseconds on the original WAV clock.
struct Transcript: Encodable {
  struct Span: Encodable, Equatable {
    let t0: Int
    let t1: Int
    let text: String
  }

  let version = 1
  let model = Parakeet.model
  let text: String
  let words: [Span]
  let estimated: Bool

  /// Parakeet can emit a period seconds after the speaker stops. Keep it in
  /// the word without making clicks during that pause inherit the sentence.
  static func wordTimings(from tokens: [TokenTiming]) -> [WordTiming] {
    var spokenEnd: TimeInterval?
    let aligned = tokens.map { timing in
      let piece = timing.token
      guard !piece.isEmpty, piece != "<blank>", piece != "<pad>" else { return timing }
      if isWordBoundary(piece) { spokenEnd = nil }
      guard stripWordBoundaryPrefix(piece).allSatisfy(\.isPunctuation) else {
        spokenEnd = timing.endTime
        return timing
      }
      guard let end = spokenEnd else { return timing }
      return TokenTiming(
        token: piece, tokenId: timing.tokenId, startTime: end, endTime: end,
        confidence: timing.confidence)
    }
    return buildWordTimings(from: aligned)
  }

  init(text: String, timings: [WordTiming], durationMS: Int) {
    self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    // Scrawl takes the words in preference to text for the paste. Never let an
    // incomplete alignment silently drop part of the narration.
    var spans = [Span]()
    let tokens = self.text.split(whereSeparator: \.isWhitespace)
    for (token, timing) in zip(tokens, timings) {
      let start = timing.startTime * 1000
      let end = timing.endTime * 1000
      guard token == timing.word, start >= 0, start <= end, end <= Double(durationMS) + 500,
        start.rounded() >= Double(spans.last?.t0 ?? 0)
      else { break }
      spans.append(
        Span(
          t0: min(Int(start.rounded()), durationMS),
          t1: min(Int(end.rounded()), durationMS), text: timing.word))
    }
    words = spans.count == tokens.count && spans.count == timings.count ? spans : []
    estimated = words.isEmpty && !tokens.isEmpty
  }
}

@main
enum Parakeet {
  enum Failure: Error { case usage, missingModel, invalidAudio }

  static let model = "parakeet-tdt-0.6b-v2"

  static func load() throws -> AsrModels {
    for root in ["scrawl/Models", "FluidAudio/Models"] {
      let url = URL.applicationSupportDirectory.appending(path: root).appending(path: model)
      if let models = try? AsrModels.loadLocal(from: url, version: .v2) {
        return models
      }
    }
    throw Failure.missingModel
  }

  static func transcribe(_ url: URL) async throws -> Transcript {
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    let minimum = ASRConstants.minimumRequiredSamples(forSampleRate: ASRConstants.sampleRate)
    guard format.sampleRate == 16_000, format.channelCount == 1, file.length >= 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(minimum)),
      let channel = buffer.floatChannelData?[0]
    else { throw Failure.invalidAudio }
    let duration = Int(file.length / 16)

    // A muted input can produce spurious words, especially when padded. Stop
    // scanning at the first nonzero sample, without trimming the recording.
    while true {
      if file.framePosition >= file.length {
        return Transcript(text: "", timings: [], durationMS: duration)
      }
      try file.read(into: buffer)
      guard buffer.frameLength > 0 else { throw Failure.invalidAudio }
      let block = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
      if block.contains(where: { $0 != 0 }) { break }
    }

    let manager = AsrManager(models: try load())
    var state = try TdtDecoderState(decoderLayers: AsrModelVersion.v2.decoderLayers)
    let result: ASRResult
    if file.length < minimum {
      var samples = [Float](repeating: 0, count: minimum)
      samples.replaceSubrange(
        0..<Int(buffer.frameLength),
        with: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
      result = try await manager.transcribe(samples, decoderState: &state)
    } else {
      result = try await manager.transcribe(url, decoderState: &state)
    }
    return Transcript(
      text: result.text, timings: Transcript.wordTimings(from: result.tokenTimings ?? []),
      durationMS: duration)
  }

  static func main() async {
    AppLogger.minimumLevel = .error
    AppLogger.mirrorsToConsole = false
    do {
      guard CommandLine.arguments.count == 2 else { throw Failure.usage }
      let transcript = try await transcribe(URL(filePath: CommandLine.arguments[1]))
      try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(transcript))
    } catch {
      let reason =
        switch error {
        case Failure.usage: "usage: scrawl-parakeet AUDIO.wav"
        case Failure.missingModel: "No compatible local Parakeet model found."
        default: "Parakeet could not transcribe this recording."
        }
      FileHandle.standardError.write(Data((reason + "\n").utf8))
      exit(1)
    }
  }
}
