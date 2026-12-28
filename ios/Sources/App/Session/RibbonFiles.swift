// Follows Dictus (https://github.com/getdictus/dictus-ios), DictusApp/Models/ParakeetCacheRepair.swift and
// DictusCore/Sources/DictusCore/ParakeetModelRepository.swift, DeviceCapabilities.swift and
// DeviceCapabilities+Parakeet.swift (commit caae337). MIT License, Copyright (c) 2026 PIVI Solutions. See NOTICE.
import Foundation

/// Whether the unpacked Ribbon 1 is whole. Core ML only says that a damaged model did not load.
enum RibbonFiles {
  /// What each compiled Core ML model has to hold. A folder can be there without them.
  static let needed = ["coremldata.bin", "model.mil", "weights/weight.bin"]

  /// The models in `folder` that are damaged or gone, and the vocabulary when it is. Empty when all is well.
  static func missing(in folder: URL, models: [String], vocabulary: String) -> [String] {
    models.filter { model in !needed.allSatisfy { isFile(folder.appendingPathComponent(model + "/" + $0)) } }
      + (isFile(folder.appendingPathComponent(vocabulary)) ? [] : [vocabulary])
  }

  private static func isFile(_ url: URL) -> Bool {
    var isFolder: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && !isFolder.boolValue
  }
}

/// The parts of the phone's chip that Ribbon 1 runs on.
enum RibbonUnits {
  /// The Neural Engine and the CPU.
  case neuralEngine
  /// Before the A14 (iPhone 11 and older): there Dictus saw loading for the Neural Engine take 2.7 GB, and iOS end the
  /// app, where the CPU took about 500 MB. Measured on an A12X iPad only.
  case cpuOnly

  /// `machine` is the phone's model identifier, such as "iPhone16,1".
  init(machine: String) {
    for device in ["iPhone", "iPad"] where machine.hasPrefix(device) {
      let number = machine.dropFirst(device.count).prefix { $0 != "," }
      if machine.contains(","), let family = Int(number), family < 13 { self = .cpuOnly; return }
    }
    self = .neuralEngine
  }

  static let current: RibbonUnits = {
    if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return .init(machine: simulated) }
    var system = utsname()
    uname(&system)
    let machine = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    return .init(machine: machine)
  }()
}
