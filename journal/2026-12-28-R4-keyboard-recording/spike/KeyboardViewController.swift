import AVFAudio
import CoreML
import FluidAudio
import UIKit
import WebKit

/// Spike (R4): one button for each measurement. Everything goes to spike.log in the App Group.
@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
  private static var capture: KeyboardWebCapture?
  private let status = UILabel()
  private var pcm: FileHandle?
  private var rate = 16000.0
  private var bytes = 0
  private var chunks = 0
  private var peak: Float = 0
  private var pressedAt = Date()
  private var recording = false
  private var ticker: Timer?
  private var timeline: CaptureTimeline?

  override func viewDidLoad() {
    super.viewDidLoad()
    SpikeLog.write("viewDidLoad")
    let names = [["Rec", "Cold", "Stop", "Mem", "Hand"], ["Speech", "SpeechRec", "SpeechDL", "FM"], ["Ribbon", "TE08", "TE08small", "TE08gpu"], ["TE2", "Next", "Info", "Clear"]]
    let stack = UIStackView()
    stack.axis = .vertical
    stack.spacing = 4
    stack.distribution = .fillEqually
    status.font = .systemFont(ofSize: 11)
    status.text = "spike"
    stack.addArrangedSubview(status)
    for line in names {
      let row = UIStackView()
      row.spacing = 4
      row.distribution = .fillEqually
      for name in line {
        let button = UIButton(configuration: .gray(), primaryAction: nil)
        button.setTitle(name, for: .normal)
        button.accessibilityLabel = name
        button.addAction(UIAction { [weak self] _ in self?.pressedAt = Date() }, for: .touchDown)
        button.addAction(UIAction { [weak self] _ in self?.tap(name) }, for: .touchUpInside)
        row.addArrangedSubview(button)
      }
      stack.addArrangedSubview(row)
    }
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    let height = view.heightAnchor.constraint(equalToConstant: 260)
    height.priority = .init(999)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
      stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4),
      height,
    ])
    for name in [NSNotification.Name.NSExtensionHostWillResignActive, .NSExtensionHostDidEnterBackground,
                 .NSExtensionHostWillEnterForeground, .NSExtensionHostDidBecomeActive, AVAudioSession.interruptionNotification] {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in
        SpikeLog.write("notification \(name.rawValue) \(note.userInfo?.description ?? "")")
      }
    }
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    SpikeLog.write("appear: fullAccess=\(hasFullAccess) micPermission=\(AVAudioApplication.shared.recordPermission.rawValue)")
    if hasFullAccess {
      if Self.capture == nil {
        let start = Date()
        Self.capture = KeyboardWebCapture(host: view)
        Self.capture?.onEvent = { event in
          if case .loaded = event { SpikeLog.write("web view prepared, page loaded in \(SpikeModels.seconds(start))") }
          if case .capability(let c) = event { SpikeLog.write("web capability mic=\(c.hasGetUserMedia) audio=\(c.hasAudioContext)") }
        }
      } else {
        Self.capture?.attach(to: view)
      }
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    SpikeLog.write("viewWillDisappear recording=\(recording) chunks=\(chunks)")
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    SpikeLog.write("viewDidDisappear recording=\(recording) chunks=\(chunks)")
  }

  override func didReceiveMemoryWarning() {
    super.didReceiveMemoryWarning()
    SpikeLog.write("MEMORY WARNING")
  }

  private func say(_ text: String) {
    status.text = text
    SpikeLog.write(text)
  }

  private func tap(_ name: String) {
    switch name {
    case "Rec": record(cold: false)
    case "Cold": record(cold: true)
    case "Stop": stop()
    case "Mem": say("mem")
    case "Hand": handOver()
    case "Next": advanceToNextInputMode()
    case "Clear": try? FileManager.default.removeItem(at: SpikeLog.url); say("cleared")
    case "Speech":
      if #available(iOS 26.0, *) { Task { say("speech…"); await SpikeModels.speechStatus(); await SpikeModels.speech(SpikeModels.sampleWav); say("speech done") } }
    case "SpeechRec":
      if #available(iOS 26.0, *) { Task { say("speech rec…"); await SpikeModels.speech(SpikeModels.recording); say("speech rec done") } }
    case "SpeechDL":
      if #available(iOS 26.0, *) { Task { say("speech dl…"); await SpikeModels.speechDownload("de-DE"); await SpikeModels.speechStatus(); say("speech dl done") } }
    case "FM": Task { say("fm…"); await SpikeModels.foundation(); say("fm done") }
    case "Ribbon": Task { await ribbon() }
    case "TE08": textEdit(SpikeModels.small, gpu: false, context: 4096, batch: 512, guess: 12, label: "TE08")
    case "TE08small": textEdit(SpikeModels.small, gpu: false, context: 1024, batch: 64, guess: 0, label: "TE08small")
    case "TE08gpu": textEdit(SpikeModels.small, gpu: true, context: 1024, batch: 64, guess: 0, label: "TE08gpu")
    case "TE2": textEdit(SpikeModels.big, gpu: false, context: 1024, batch: 64, guess: 0, label: "TE2")
    case "Info": say("pid \(getpid()) limit=\(SpikeLog.footprint + os_proc_available_memory() / 1_048_576) MB ram=\(ProcessInfo.processInfo.physicalMemory / 1_048_576) MB")
    default: break
    }
  }

  private func handOver() {
    var responder: UIResponder? = self
    while let current = responder, !(current is UIApplication) { responder = current.next }
    guard let application = responder as? UIApplication,
          let url = URL(string: "openwhisprlocal://spikeclean?at=\(pressedAt.timeIntervalSince1970)") else { return say("hand: no application") }
    say("hand over…")
    application.open(url, options: [:]) { didOpen in SpikeLog.write("hand: open returned \(didOpen)") }
  }

  private func textEdit(_ model: String, gpu: Bool, context: Int, batch: Int, guess: Int, label: String) {
    say("\(label)…")
    let frameworks = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Frameworks").path
    Task.detached(priority: .userInitiated) {
      SpikeModels.textEdit(model, gpu: gpu, context: context, batch: batch, guess: guess, frameworks: frameworks, label: label)
      await MainActor.run { self.say("\(label) done") }
    }
  }

  // MARK: - Recording (Hex's KeyboardWebCapture)

  private func record(cold: Bool) {
    if cold || Self.capture == nil {
      Self.capture?.tearDown()
      Self.capture = KeyboardWebCapture(host: view)
    }
    guard let capture = Self.capture else { return }
    try? FileManager.default.createDirectory(at: AppGroup.folder!, withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: SpikeModels.recording.path, contents: nil)
    pcm = try? FileHandle(forWritingTo: SpikeModels.recording)
    bytes = 0; chunks = 0; peak = 0; recording = true
    let pressed = pressedAt.timeIntervalSince1970
    timeline = CaptureTimeline(pressedAt: pressed, requestedAt: Date().timeIntervalSince1970)
    capture.onEvent = { [weak self] event in self?.handle(event) }
    say("rec \(cold ? "cold" : "prepared") micPermission=\(AVAudioApplication.shared.recordPermission.rawValue)")
    capture.start(microphone: nil, builtInFallback: true, voiceIsolation: false)
    ticker?.invalidate()
    ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      guard let self else { return }
      SpikeLog.write("tick: chunks=\(self.chunks) audio=\(String(format: "%.1f", Double(self.bytes) / 2 / self.rate)) s peak=\(self.peak) inWindow=\(self.view.window != nil)")
    }
  }

  private func handle(_ event: KeyboardWebCapture.Event) {
    switch event {
    case .started(let sampleRate, let frames, let device, let steps):
      rate = sampleRate
      timeline?.noteStarted(capture: Self.capture!, steps: steps, sampleRate: sampleRate, bufferFrames: frames)
      say("capture started rate=\(Int(sampleRate)) frames=\(Int(frames)) device=\(device)")
      header()
    case .samples(let data, let level):
      if chunks == 0, let timeline { SpikeLog.write(timeline.firstBuffer(at: Date().timeIntervalSince1970)) }
      chunks += 1
      peak = max(peak, level)
      _ = try? pcm?.seekToEnd()
      try? pcm?.write(contentsOf: data)
      bytes += data.count
      header()
    case .state(let s): SpikeLog.write("page state cause=\(s.cause) context=\(s.context) muted=\(s.muted) ended=\(s.ended)")
    case .failed(let message): say("capture FAILED: \(message)")
    case .processTerminated: say("web content process TERMINATED")
    case .stopped: say("capture stopped")
    case .capability(let c): SpikeLog.write("web capability mic=\(c.hasGetUserMedia) audio=\(c.hasAudioContext)")
    case .loaded: SpikeLog.write("page loaded")
    }
  }

  /// The wav header, rewritten with each chunk, so the file is whole whenever the keyboard dies.
  private func header() {
    var data = Data("RIFF".utf8)
    func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    put(UInt32(36 + bytes)); data.append(contentsOf: "WAVEfmt ".utf8)
    put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
    data.append(contentsOf: "data".utf8); put(UInt32(bytes))
    try? pcm?.seek(toOffset: 0)
    try? pcm?.write(contentsOf: data)
  }

  private func stop() {
    Self.capture?.stop()
    recording = false
    ticker?.invalidate()
    say("stop: \(String(format: "%.1f", Double(bytes) / 2 / rate)) s, \(chunks) chunks, peak \(peak)")
  }

  // MARK: - Ribbon 1

  private func ribbon() async {
    say("ribbon…")
    let folder = SpikeModels.model("openwhispr-ribbon-1")
    var start = Date()
    do {
      let manager = try await Task.detached(priority: .userInitiated) {
        func load(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
          let configuration = AsrModels.defaultConfiguration()
          configuration.computeUnits = units
          let t = Date()
          SpikeLog.write("ribbon loading \(name)")
          let model = try MLModel(contentsOf: folder.appendingPathComponent(name), configuration: configuration)
          SpikeLog.write("ribbon loaded \(name) in \(SpikeModels.seconds(t))")
          return model
        }
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent(ModelNames.ASR.vocabularyFile)))
        var vocabulary: [Int: String] = [:]
        for (id, word) in json as! [String: String] { if let id = Int(id) { vocabulary[id] = word } }
        let models = AsrModels(
          encoder: try load(ModelNames.ASR.encoderFile, .cpuAndNeuralEngine),
          preprocessor: try load(ModelNames.ASR.preprocessorFile, .cpuOnly),
          decoder: try load(ModelNames.ASR.decoderFile, .cpuAndNeuralEngine),
          joint: try load(ModelNames.ASR.jointV3File, .cpuAndNeuralEngine),
          configuration: AsrModels.defaultConfiguration(), vocabulary: vocabulary, version: .v3)
        let blank = (vocabulary.keys.max() ?? -1) + 1
        let manager = AsrManager(config: ASRConfig(tdtConfig: TdtConfig(blankId: blank), parallelChunkConcurrency: 1))
        try await manager.loadModels(models)
        return manager
      }.value
      say("ribbon loaded in \(SpikeModels.seconds(start))")
      for url in [SpikeModels.sampleWav, SpikeModels.sampleWav] {
        start = Date()
        var state = TdtDecoderState.make(decoderLayers: AsrModelVersion.v3.decoderLayers)
        let result = try await manager.transcribe(url, decoderState: &state)
        say("ribbon \(url.lastPathComponent) in \(SpikeModels.seconds(start)): \(result.text)")
      }
    } catch { say("ribbon FAILED: \(error)") }
  }
}
