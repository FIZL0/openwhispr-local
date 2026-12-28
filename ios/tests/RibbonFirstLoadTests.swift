// sources: Sources/App/Session/RibbonFirstLoad.swift
import Foundation

@main
struct RibbonFirstLoadTests {
  static func main() async {
    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let mark = folder.appendingPathComponent("ribbon/.unpacked")
    func load(_ system: String = "iOS 27.1, 100") -> RibbonFirstLoad {
      RibbonFirstLoad(note: folder.appendingPathComponent("Caches/ribbon-1-loaded"), unpackedMark: mark, system: system)
    }
    func unpack(at seconds: TimeInterval) throws {
      try files.createDirectory(at: mark.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data().write(to: mark)
      try files.setAttributes([.modificationDate: Date(timeIntervalSince1970: seconds)], ofItemAtPath: mark.path)
    }
    defer { try? files.removeItem(at: folder) }

    await Harness.test("without Ribbon 1 nothing is noted") {
      load().done()
      expect(!load().isDone)
      try unpack(at: 1_800_000_000)
      expect(!load().isDone)
    }
    await Harness.test("one load counts from then on") {
      load().done()
      expect(load().isDone)
    }
    await Harness.test("another iOS or build of the app needs it again") {
      expect(!load("iOS 27.2, 100").isDone)
      expect(!load("iOS 27.1, 101").isDone)
      expect(load().isDone)
    }
    await Harness.test("so does another download, and a deleted one is not ready") {
      try files.removeItem(at: mark)
      expect(!load().isDone)
      try unpack(at: 1_800_000_500)
      expect(!load().isDone)
      load().done()
      expect(load().isDone)
    }
    Harness.finish("RibbonFirstLoadTests")
  }
}
