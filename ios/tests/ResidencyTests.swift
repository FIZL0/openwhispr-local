// sources: Sources/App/Session/ModelResidency.swift Sources/App/Session/MemoryBudget.swift Sources/App/Session/RibbonFiles.swift
import Foundation

@main
struct ResidencyTests {
  static let start = Date(timeIntervalSince1970: 1_800_000_000)

  static func main() async {
    await Harness.test("a memory warning drops an idle model at once") {
      var residency = ModelResidency()
      expect(!residency.isCoolingDown(now: start))
      expect(residency.memoryWarning(now: start))
    }
    await Harness.test("a model in use is dropped when its last use ends, once") {
      var residency = ModelResidency()
      residency.useBegan()
      residency.useBegan()
      expect(!residency.memoryWarning(now: start))
      expect(!residency.useEnded(), "the other use goes on")
      expect(residency.useEnded())
      residency.useBegan()
      expect(!residency.useEnded(), "no new warning")
      expect(!residency.useEnded(), "one end too many does no harm")
      expect(residency.memoryWarning(now: start))
    }
    await Harness.test("nothing loads ahead of its use for a minute after the last warning") {
      var residency = ModelResidency()
      _ = residency.memoryWarning(now: start)
      expect(residency.isCoolingDown(now: start))
      expect(residency.isCoolingDown(now: start + 59))
      expect(!residency.isCoolingDown(now: start + 60))
      _ = residency.memoryWarning(now: start + 50)
      expect(residency.isCoolingDown(now: start + 100))
      expect(!residency.isCoolingDown(now: start - 3600), "the clock was set back")
    }
    await Harness.test("an idle model is unloaded once for each use, never while in use") {
      var residency = ModelResidency()
      func due(_ after: TimeInterval, use: Date = start) -> Bool {
        residency.isIdleUnloadDue(lastUse: use, now: start + after, limit: 120)
      }
      expect(!due(119))
      residency.useBegan()
      expect(!due(121))
      _ = residency.useEnded()
      expect(due(121))
      expect(!due(122))
      expect(!due(200, use: start + 100))
      expect(due(220, use: start + 100))
    }

    await Harness.test("after a warning only a smaller cleanup model may load, until it has cooled down") {
      let residency = CleanupResidency()
      expect(residency.memoryWarning(now: start))
      expect(residency.mayLoad(.textEdit4B, now: start), "nothing was loaded")
      residency.didDrop(.textEdit2B)
      expect(!residency.mayLoad(.textEdit4B, now: start + 1))
      expect(!residency.mayLoad(.textEdit2B, now: start + 1))
      expect(residency.mayLoad(.textEdit08B, now: start + 1))
      expect(residency.mayLoad(.textEdit2B, now: start + 60))
      expect(residency.memoryWarning(now: start + 200))
      expect(residency.mayLoad(.textEdit2B, now: start + 201), "this warning found nothing loaded")
    }
    await Harness.test("a second warning while cooling down keeps the first one's model out") {
      let residency = CleanupResidency()
      _ = residency.memoryWarning(now: start)
      residency.didDrop(.textEdit2B)
      _ = residency.memoryWarning(now: start + 30)
      expect(!residency.mayLoad(.textEdit2B, now: start + 80))
      expect(residency.mayLoad(.textEdit2B, now: start + 90))
    }

    let megabyte: UInt64 = 1_048_576
    await Harness.test("the budget for Ribbon 1 depends on what it runs on and on what iOS counts") {
      expect(MemoryBudget.allowsRibbon(available: 1000 * megabyte, countsNeuralEngine: true))
      expect(!MemoryBudget.allowsRibbon(available: 999 * megabyte, countsNeuralEngine: true))
      expect(MemoryBudget.allowsRibbon(available: 500 * megabyte, countsNeuralEngine: false))
      expect(!MemoryBudget.allowsRibbon(available: 799 * megabyte, countsNeuralEngine: false, onCPU: true))
      expect(MemoryBudget.allowsRibbon(available: 800 * megabyte, countsNeuralEngine: true, onCPU: true))
      func allows08B(onCPU: Bool) -> Bool {
        MemoryBudget.allows(
          .textEdit08B, available: 900 * megabyte, ribbonLoaded: false, countsNeuralEngine: false, ribbonOnCPU: onCPU)
      }
      expect(allows08B(onCPU: false))
      expect(!allows08B(onCPU: true))
    }

    await Harness.test("chips before the A14 run Ribbon 1 on the CPU") {
      for old in ["iPhone11,8", "iPhone12,1", "iPhone12,8", "iPad8,1", "iPad11,6"] {
        expectEqual(RibbonUnits(machine: old), .cpuOnly)
      }
      for new in ["iPhone13,2", "iPhone16,1", "iPhone19,1", "iPad13,1", "arm64", "x86_64", "iPhone", "iPhone1", ""] {
        expectEqual(RibbonUnits(machine: new), .neuralEngine)
      }
    }

    await Harness.test("a damaged Ribbon 1 is found by the files it lacks") {
      let files = FileManager.default
      let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? files.removeItem(at: folder) }
      let models = ["Encoder.mlmodelc", "Decoder.mlmodelc"]
      func missing() -> [String] { RibbonFiles.missing(in: folder, models: models, vocabulary: "vocab.json") }
      expectEqual(missing(), models + ["vocab.json"])
      for model in models {
        try files.createDirectory(at: folder.appendingPathComponent(model + "/weights"), withIntermediateDirectories: true)
        for file in RibbonFiles.needed { try Data("x".utf8).write(to: folder.appendingPathComponent(model + "/" + file)) }
      }
      try Data("{}".utf8).write(to: folder.appendingPathComponent("vocab.json"))
      expectEqual(missing(), [])
      let weights = folder.appendingPathComponent("Encoder.mlmodelc/weights/weight.bin")
      try files.removeItem(at: weights)
      expectEqual(missing(), ["Encoder.mlmodelc"])
      try files.createDirectory(at: weights, withIntermediateDirectories: true)
      expectEqual(missing(), ["Encoder.mlmodelc"])
    }
    Harness.finish("ResidencyTests")
  }
}
