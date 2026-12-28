// sources: Sources/App/Settings/ModelItem.swift Sources/App/Settings/PartStore.swift
import Foundation

@main
struct ModelDownloadTests {
  static let root = FileManager.default.temporaryDirectory.appendingPathComponent("owl-parts-\(UUID().uuidString)")

  /// A model of two files, 10 and 3 bytes, in parts of 4.
  static let contents = ["0123456789", "abc"]
  static let item = ModelItem(
    id: "test", title: "Test",
    files: contents.enumerated().map {
      .init(url: URL(string: "https://example.com/\($0)")!, bytes: Int64($1.count), sha256: "", path: "m/\($0)")
    })

  static func store(_ name: String) throws -> PartStore {
    let store = PartStore(item, in: root.appendingPathComponent(name), partBytes: 4)
    try store.begin()
    return store
  }

  /// Puts a part where URLSession would, and hands it over.
  static func land(_ part: PartStore.Part, in store: PartStore, text: String? = nil) throws {
    let all = Array(contents[part.file].utf8)
    let bytes = text.map { Array($0.utf8) } ?? Array(all[Int(part.range.lowerBound)..<Int(part.range.upperBound)])
    let temporary = root.appendingPathComponent(UUID().uuidString)
    try Data(bytes).write(to: temporary)
    try store.add(part, from: temporary)
  }

  static func read(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "none" }

  static func main() async throws {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

    await Harness.test("parts cover each file once") {
      let store = try store("cover")
      expectEqual(store.parts(of: 0).map(\.range), [0..<4, 4..<8, 8..<10])
      expectEqual(store.parts(of: 1).map(\.range), [0..<3])
      expectEqual(store.missing().count, 4)
      expectEqual(store.bytesHere(), 0)
      expect(store.part(file: 0, index: 3) == nil)
      expect(store.part(file: 2, index: 0) == nil)
    }
    await Harness.test("parts that land out of order make the file") {
      let store = try store("order")
      for part in store.missing().reversed() { try land(part, in: store) }
      expectEqual(store.missing(), [])
      expectEqual(store.bytesHere(), 13)
      expectEqual(read(store.joined(0)), contents[0])
      expectEqual(read(store.joined(1)), contents[1])
      expectEqual(try FileManager.default.contentsOfDirectory(atPath: store.folder.path).sorted(), ["0", "1"])
    }
    await Harness.test("a download goes on from the parts that are there") {
      let first = try store("resume")
      let parts = first.parts(of: 0)
      try land(parts[0], in: first)
      try land(parts[2], in: first)
      let later = PartStore(item, in: first.folder, partBytes: 4)
      expect(later.isStarted)
      expectEqual(later.bytesHere(), 6)
      expectEqual(later.missing(), [parts[1]] + later.parts(of: 1))
      try land(parts[1], in: later)
      expectEqual(read(later.joined(0)), contents[0])
    }
    await Harness.test("parts under way count, but never twice and never as more than they are") {
      let store = try store("under-way")
      let parts = store.parts(of: 0)
      try land(parts[0], in: store)
      expectEqual(store.bytesHere(with: [:]), 4)
      expectEqual(store.bytesHere(with: [parts[1]: 3]), 7)
      expectEqual(store.bytesHere(with: [parts[0]: 4, parts[1]: 9, parts[2]: -1]), 8)
    }
    await Harness.test("a stop is remembered until the download goes on") {
      let store = try store("stopped")
      expect(!store.isStopped)
      store.stop()
      try land(store.parts(of: 0)[0], in: store)
      expect(PartStore(item, in: store.folder, partBytes: 4).isStopped)
      try store.begin()
      expect(!store.isStopped)
      expectEqual(store.bytesHere(), 4)
      store.stop()
      try store.discard()
      store.stop()  // nothing to stop
      expect(!store.isStarted)
    }
    await Harness.test("a join that was cut off is done again") {
      let store = try store("torn")
      let parts = store.parts(of: 0)
      try land(parts[0], in: store)
      // Killed while part 1 was being added: half of it is in the file, and the part is still there.
      try Data("012345".utf8).write(to: store.joined(0))
      try Data("4567".utf8).write(to: store.folder.appendingPathComponent("0.1"))
      expectEqual(store.bytesHere(), 8)
      try land(parts[2], in: store)
      expectEqual(read(store.joined(0)), contents[0])
    }
    await Harness.test("a last join that was cut off can be done with every part here") {
      let store = try store("last")
      for part in store.missing() { try land(part, in: store) }
      // As if killed while the last part was being added.
      try Data("012345678".utf8).write(to: store.joined(0))
      try Data("89".utf8).write(to: store.folder.appendingPathComponent("0.2"))
      expectEqual(store.missing(), [])
      try store.join(0)
      expectEqual(read(store.joined(0)), contents[0])
      try store.join(0)
      expectEqual(read(store.joined(0)), contents[0])
    }
    await Harness.test("a part of the wrong size is refused, one after a cancel is dropped") {
      let store = try store("wrong")
      let part = store.parts(of: 0)[0]
      await expectThrows(CocoaError(.fileReadCorruptFile)) { try land(part, in: store, text: "404 page") }
      expectEqual(store.bytesHere(), 0)
      try store.discard()
      try land(part, in: store)
      expect(!store.isStarted)
    }
    await Harness.test("a model counts as installed only when all of it is there") {
      let folder = root.appendingPathComponent("installed")
      try FileManager.default.createDirectory(at: folder.appendingPathComponent("m"), withIntermediateDirectories: true)
      try Data(contents[0].utf8).write(to: folder.appendingPathComponent("m/0"))
      expect(!item.isInstalled(in: folder))
      try Data(contents[1].utf8).write(to: folder.appendingPathComponent("m/1"))
      expect(item.isInstalled(in: folder))
      expectEqual(item.installedNames, ["m"])
    }
    await Harness.test("the models on offer") {
      expectEqual(Set(ModelItem.all.map(\.id)).count, ModelItem.all.count)
      expectEqual(ModelItem.ribbon.installedNames, ["openwhispr-ribbon-1", "silero-vad-unified-256ms-v6.2.1.mlmodelc"])
      for file in ModelItem.all.flatMap(\.files) {
        expectEqual(file.url.host, "huggingface.co")
        expectEqual(file.sha256.count, 64)
        let revision = file.url.pathComponents.drop { $0 != "resolve" }.dropFirst().first ?? ""
        expectEqual(revision.count, 40)  // pinned: a commit, never "main"
      }
    }
    await Harness.test("summary models follow the cleanup models' tiers") {
      let gib = 1_073_741_824.0
      expectEqual(SummaryModel.recommended(memoryBytes: UInt64(5.6 * gib)), .qwen08B)
      expectEqual(SummaryModel.recommended(memoryBytes: UInt64(7.5 * gib)), .qwen2B)
      expectEqual(SummaryModel.recommended(memoryBytes: UInt64(11.2 * gib)), .qwen2B)
      expect(!SummaryModel.qwen4B.fits(memoryBytes: UInt64(7.5 * gib)))
      expect(SummaryModel.qwen4B.fits(memoryBytes: UInt64(11.2 * gib)))
      expectEqual(SummaryModel.choose(picked: .qwen08B, downloaded: [.qwen08B, .qwen2B], memoryBytes: UInt64(7.5 * gib)), .qwen08B)
      expectEqual(SummaryModel.choose(picked: nil, downloaded: [.qwen08B, .qwen2B], memoryBytes: UInt64(7.5 * gib)), .qwen2B)
      expectEqual(SummaryModel.choose(picked: nil, downloaded: [], memoryBytes: 0), nil)
    }
    try? FileManager.default.removeItem(at: root)
    Harness.finish("ModelDownloadTests")
  }
}
