import AVFAudio
import FluidAudio
import Foundation
import Testing

@testable import ScrawlParakeet

@Test func preservesCuesAndClampsEndPadding() {
  let words = buildWordTimings(from: [
    TokenTiming(token: " Look", tokenId: 1, startTime: 0.321, endTime: 0.4, confidence: 1),
    TokenTiming(token: " here", tokenId: 2, startTime: 0.91, endTime: 1.0, confidence: 1),
    TokenTiming(token: ".", tokenId: 3, startTime: 1.0, endTime: 1.08, confidence: 1),
  ])
  let output = Transcript(text: "Look here.", timings: words, durationMS: 1010)
  #expect(!output.estimated)
  #expect(
    output.words == [
      .init(t0: 321, t1: 400, text: "Look"),
      .init(t0: 910, t1: 1010, text: "here."),
    ])
}

@Test func badAlignmentNeverTruncatesThePaste() {
  let first = WordTiming(word: "Don't", startTime: 0, endTime: 0.2)
  for words in [[first], [first, WordTiming(word: "delete.", startTime: 0.2, endTime: .nan)]] {
    let output = Transcript(text: "Don't delete.", timings: words, durationMS: 800)
    #expect(output.text == "Don't delete.")
    #expect(output.words.isEmpty)
    #expect(output.estimated)
  }
}

@Test func aMutedMicrophoneDoesNotInventWords() async throws {
  let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".wav")
  defer { try? FileManager.default.removeItem(at: url) }
  let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
  let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 3200))
  buffer.frameLength = 3200
  let channel = try #require(buffer.floatChannelData?[0])
  channel.update(repeating: 0, count: 3200)
  try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
  let output = try await Parakeet.transcribe(url)
  #expect(output.text.isEmpty)
  #expect(output.words.isEmpty)
}
