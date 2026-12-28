import Foundation

/// The unfinished download of one model. Its files come in parts, each a request of its own, so a download that is
/// paused, cut off or outlives the app goes on from the parts that are there. Parts are joined in order as they land.
/// What is on disk is the whole state: nothing else has to be remembered.
struct PartStore {
  struct Part: Hashable {
    let file: Int
    let index: Int
    /// The bytes of the file it holds.
    let range: Range<Int64>
    var bytes: Int64 { range.upperBound - range.lowerBound }
  }

  static let partBytes: Int64 = 16 * 1_048_576

  let files: [ModelItem.File]
  let folder: URL
  let partBytes: Int64

  init(_ item: ModelItem, in folder: URL, partBytes: Int64 = PartStore.partBytes) {
    files = item.files
    self.folder = folder
    self.partBytes = partBytes
  }

  /// Whether a download was begun and not finished or thrown away.
  var isStarted: Bool { FileManager.default.fileExists(atPath: folder.path) }

  /// Begins it, or goes on with it after a stop.
  func begin() throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    if isStopped { try FileManager.default.removeItem(at: stopMark) }
  }

  /// Whether it waits for the person: they paused it, or it failed. One that was only cut off, as when iOS closes the
  /// app and cancels its downloads, goes on at the next launch.
  var isStopped: Bool { FileManager.default.fileExists(atPath: stopMark.path) }

  func stop() { if isStarted { try? Data().write(to: stopMark) } }

  private var stopMark: URL { folder.appendingPathComponent("stopped") }

  func discard() throws { if isStarted { try FileManager.default.removeItem(at: folder) } }

  func parts(of file: Int) -> [Part] {
    let bytes = files[file].bytes
    return stride(from: 0, to: bytes, by: Int64.Stride(partBytes)).enumerated().map { index, start in
      Part(file: file, index: index, range: start..<min(start + partBytes, bytes))
    }
  }

  func part(file: Int, index: Int) -> Part? {
    guard files.indices.contains(file), index >= 0 else { return nil }
    let parts = parts(of: file)
    return index < parts.count ? parts[index] : nil
  }

  /// The parts still to fetch, in order.
  func missing() -> [Part] {
    files.indices.flatMap { file in
      parts(of: file).dropFirst(joinedCount(file)).filter { ModelItem.size(of: place(of: $0)) != $0.bytes }
    }
  }

  /// How much of the model is here.
  func bytesHere() -> Int64 { files.reduce(0) { $0 + $1.bytes } - missing().reduce(0) { $0 + $1.bytes } }

  /// The same with what has come of the parts under way. One that is here already is not counted twice: after a restart
  /// iOS can still name it as under way.
  func bytesHere(with received: [Part: Int64]) -> Int64 {
    let missing = missing()
    return files.reduce(0) { $0 + $1.bytes } - missing.reduce(0) { $0 + $1.bytes - min($1.bytes, max(0, received[$1] ?? 0)) }
  }

  /// Takes a part that has landed at `temporary`. One of the wrong size is refused.
  func add(_ part: Part, from temporary: URL) throws {
    guard ModelItem.size(of: temporary) == part.bytes else { throw CocoaError(.fileReadCorruptFile) }
    guard isStarted, part.index >= joinedCount(part.file) else { return }  // thrown away meanwhile, or here already
    let place = place(of: part)
    try? FileManager.default.removeItem(at: place)
    try FileManager.default.moveItem(at: temporary, to: place)
    try join(part.file)
  }

  /// The file so far; the whole of it once no part is missing.
  func joined(_ file: Int) -> URL { folder.appendingPathComponent("\(file)") }

  private func place(of part: Part) -> URL { folder.appendingPathComponent("\(part.file).\(part.index)") }

  /// How many parts the joined file holds whole. A join that was cut off leaves a piece after them, which is not
  /// counted: its part is still there, and the next join writes over the piece.
  private func joinedCount(_ file: Int) -> Int {
    let size = ModelItem.size(of: joined(file)) ?? 0
    return size >= files[file].bytes ? parts(of: file).count : Int(size / partBytes)
  }

  /// Moves the parts that come next into the joined file. A part is deleted only once it is in there.
  func join(_ file: Int) throws {
    let parts = parts(of: file)
    var next = joinedCount(file)
    guard next < parts.count, ModelItem.size(of: place(of: parts[next])) == parts[next].bytes else { return }
    if !FileManager.default.fileExists(atPath: joined(file).path) {
      try Data().write(to: joined(file))
    }
    let out = try FileHandle(forWritingTo: joined(file))
    defer { try? out.close() }
    try out.truncate(atOffset: UInt64(parts[next].range.lowerBound))
    try out.seek(toOffset: UInt64(parts[next].range.lowerBound))
    while next < parts.count, ModelItem.size(of: place(of: parts[next])) == parts[next].bytes {
      let source = try FileHandle(forReadingFrom: place(of: parts[next]))
      while case let data = try source.read(upToCount: 1 << 20) ?? Data(), !data.isEmpty { try out.write(contentsOf: data) }
      try source.close()
      try out.synchronize()
      try FileManager.default.removeItem(at: place(of: parts[next]))
      next += 1
    }
  }
}
