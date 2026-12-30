import Foundation

/// Spike (R5a): the app's half. Takes what was pushed into Documents (models, config, set) into the App Group, and
/// keeps copying the keyboard's log and scores back to Documents.
enum SpikeSetup {
  static func run() {
    guard let group = AppGroup.folder else { return }
    let files = FileManager.default
    let documents = files.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let spike = group.appendingPathComponent("spike", isDirectory: true)
    let models = group.appendingPathComponent("Models", isDirectory: true)
    try? files.createDirectory(at: spike, withIntermediateDirectories: true)
    try? files.createDirectory(at: models, withIntermediateDirectories: true)
    let sample = Bundle.main.url(forResource: "ribbon-sample", withExtension: "wav")
    if let sample { try? files.removeItem(at: spike.appendingPathComponent("sample.wav")); try? files.copyItem(at: sample, to: spike.appendingPathComponent("sample.wav")) }
    // fsync cannot push folders: a model package comes as flat files, "a.mlpackage~Data~...~weight.bin".
    for name in (try? files.contentsOfDirectory(atPath: documents.path)) ?? [] where name.contains("~") {
      let to = documents.appendingPathComponent(name.replacingOccurrences(of: "~", with: "/"))
      try? files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? files.removeItem(at: to)
      try? files.moveItem(at: documents.appendingPathComponent(name), to: to)
    }
    for name in (try? files.contentsOfDirectory(atPath: documents.path)) ?? [] {
      let from = documents.appendingPathComponent(name)
      var to: URL?
      if name.hasSuffix(".gguf") || name.hasSuffix(".mlmodelc") || name.hasSuffix(".bin") { to = models.appendingPathComponent(name) }
      if name == "config.json" || name == "set.tsv" { to = spike.appendingPathComponent(name) }
      if name.hasSuffix(".mlpackage") {
        Task.detached { compile(from, into: models) }
        continue
      }
      if let to {
        try? files.removeItem(at: to)
        try? files.moveItem(at: from, to: to)
        note("took \(name)")
      }
    }
    Task {
      while true {
        for name in (try? files.contentsOfDirectory(atPath: spike.path)) ?? [] where name.hasPrefix("scores-") || name == "spike-log.txt" {
          if let data = try? Data(contentsOf: spike.appendingPathComponent(name)) { try? data.write(to: documents.appendingPathComponent(name)) }
        }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
      }
    }
  }

  private static let lock = NSLock()
  static func note(_ text: String) {
    lock.lock()
    defer { lock.unlock() }
    let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let url = documents.appendingPathComponent("spike-app.txt")
    let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    try? (old + text + "\n").write(to: url, atomically: true, encoding: .utf8)
  }

  private static func compile(_ package: URL, into models: URL) {
    let name = package.deletingPathExtension().lastPathComponent + ".mlmodelc"
    note("compiling \(package.lastPathComponent)")
    do {
      let start = Date()
      let compiled = try MLModelCompile.compile(package)
      let to = models.appendingPathComponent(name)
      try? FileManager.default.removeItem(at: to)
      try FileManager.default.moveItem(at: compiled, to: to)
      try? FileManager.default.removeItem(at: package)
      note("compiled \(name) in \(-start.timeIntervalSinceNow) s")
    } catch { note("compile failed: \(error)") }
  }
}
