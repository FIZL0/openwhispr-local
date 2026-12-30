import AVFoundation

/// A wav in place of the microphone, for the device tests (`TestInput.keyboardWav`). It takes the time the sound takes.
/// The microphone's page runs beside it, unheard, so that the keyboard's memory is that of a real take.
@MainActor
final class KeyboardTestCapture: TakeCapture {
  var onEvent: ((TakeEvent) -> Void)?
  private let wav: URL
  private let page: TakeCapture
  private var playing: Task<Void, Never>?

  init(wav: URL, beside page: TakeCapture) {
    self.wav = wav
    self.page = page
  }

  func start() {
    page.start()
    playing = Task { [weak self, wav] in
      guard let sound = try? TestInput.buffers(of: wav), let file = try? AVAudioFile(forReading: wav) else {
        self?.onEvent?(.failed("the test wav can't be read"))
        return
      }
      self?.onEvent?(.started(sampleRate: file.processingFormat.sampleRate))
      for await buffer in sound {
        guard !Task.isCancelled, let samples = buffer.floatChannelData?[0] else { return }
        let whole = (0..<Int(buffer.frameLength)).map { Int16(max(-1, min(1, samples[$0])) * 32767) }
        self?.onEvent?(.samples(whole.withUnsafeBytes { Data($0) }))
      }
      // Silence after its end, as a room gives it.
      while !Task.isCancelled {
        self?.onEvent?(.samples(Data(count: 2048)))
        try? await Task.sleep(nanoseconds: 64_000_000)
      }
    }
  }

  func stop() {
    page.stop()
    playing?.cancel()
    playing = nil
    onEvent?(.stopped)
  }

  func close() {
    page.close()
    onEvent = nil
    playing?.cancel()
    playing = nil
  }
}

/// A microphone that never opens (`TestInput.keyboardMicrophoneIsShut`).
@MainActor
final class KeyboardShutMicrophone: TakeCapture {
  var onEvent: ((TakeEvent) -> Void)?
  func start() {}
  func stop() {}
  func close() { onEvent = nil }
}
