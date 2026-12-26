import Foundation

/// The meetings on the phone: `index.json` lists them, and each has a folder of its own with `audio.wav` and
/// `transcript.jsonl`, one chunk on each line. A line is added as soon as its chunk is transcribed, so the transcript
/// also says how far the transcription got.
///
/// Call it from any thread.
final class MeetingStore: @unchecked Sendable {
  let directory: URL
  private let lock = NSLock()
  private var meetings: [Meeting] = []

  init(directory: URL) {
    self.directory = directory
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    meetings = readIndex()
  }

  // MARK: - The index

  /// Newest first.
  var all: [Meeting] { lock.withLock { meetings } }

  func meeting(_ id: UUID) -> Meeting? { all.first { $0.id == id } }

  /// Adds a new meeting and makes its folder.
  func add(_ meeting: Meeting) throws {
    try FileManager.default.createDirectory(at: folder(meeting.id), withIntermediateDirectories: true)
    try lock.withLock {
      meetings.insert(meeting, at: 0)
      try writeIndex()
    }
  }

  /// Changes a meeting that is still there. One that cannot be written stays changed in memory; `recover` works the
  /// rest out from the files.
  func update(_ id: UUID, _ change: (inout Meeting) -> Void) {
    lock.withLock {
      guard let at = meetings.firstIndex(where: { $0.id == id }) else { return }
      let before = meetings[at]
      change(&meetings[at])
      if meetings[at] != before { try? writeIndex() }
    }
  }

  /// Deletes the recording, the transcript and the entry.
  func delete(_ id: UUID) throws {
    try lock.withLock {
      do { try FileManager.default.removeItem(at: folder(id)) } catch CocoaError.fileNoSuchFile {}
      meetings.removeAll { $0.id == id }
      try writeIndex()
    }
  }

  private var index: URL { directory.appendingPathComponent("index.json") }

  private func writeIndex() throws { try JSONEncoder().encode(meetings).write(to: index, options: .atomic) }

  /// The index, put right by the folders: a meeting without one is gone, and a folder the index lacks (it was lost or
  /// can't be read) is a meeting all the same.
  private func readIndex() -> [Meeting] {
    let listed = (try? JSONDecoder().decode([Meeting].self, from: Data(contentsOf: index))) ?? []
    let fm = FileManager.default
    let folders = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    let ids = Set(folders.compactMap { UUID(uuidString: $0.lastPathComponent) })
    let known = Set(listed.map(\.id))
    let found = ids.subtracting(known).map { id -> Meeting in
      let made = (try? fm.attributesOfItem(atPath: folder(id).path))?[.creationDate] as? Date
      // As one that was cut off: recovery then looks at what it has.
      return Meeting(id: id, startedAt: made ?? Date())
    }
    return (listed.filter { ids.contains($0.id) } + found).sorted { $0.startedAt > $1.startedAt }
  }

  // MARK: - A meeting's files

  func folder(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString, isDirectory: true) }
  func audio(_ id: UUID) -> URL { folder(id).appendingPathComponent("audio.wav") }
  private func transcript(_ id: UUID) -> URL { folder(id).appendingPathComponent("transcript.jsonl") }

  /// The transcript so far. A line the app was killed in the middle of is left out: its chunk is transcribed again.
  func chunks(_ id: UUID) -> [MeetingChunk] {
    guard let data = try? Data(contentsOf: transcript(id)) else { return [] }
    return data.split(separator: UInt8(ascii: "\n")).compactMap { try? JSONDecoder().decode(MeetingChunk.self, from: $0) }
  }

  func append(_ chunk: MeetingChunk, to id: UUID) throws {
    let file = transcript(id)
    var line = try JSONEncoder().encode(chunk)
    line.append(UInt8(ascii: "\n"))
    guard FileManager.default.fileExists(atPath: file.path) else { return try line.write(to: file) }
    let handle = try FileHandle(forUpdating: file)
    defer { try? handle.close() }
    let end = try handle.seekToEnd()
    if end > 0 {
      try handle.seek(toOffset: end - 1)
      let last = try handle.read(upToCount: 1)
      // Half a line from an app that was killed: end it, or this line would be lost with it.
      if last != Data([UInt8(ascii: "\n")]) { line.insert(UInt8(ascii: "\n"), at: 0) }
    }
    try handle.write(contentsOf: line)
  }
}

#if os(iOS)
extension MeetingStore {
  /// In the app's own container, not the App Group: iOS deletes it with the app, and the keyboard never needs it.
  static let shared = MeetingStore(
    directory: URL.applicationSupportDirectory.appendingPathComponent("Meetings", isDirectory: true))
}
#endif
