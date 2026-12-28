import Foundation
import os

/// Spike (R4): one line per event, in the App Group, synced at once so that a killed keyboard keeps it.
enum SpikeLog {
  static var url: URL { (AppGroup.folder ?? URL.temporaryDirectory).appendingPathComponent("spike.log") }

  static var footprint: Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let ok = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return ok == KERN_SUCCESS ? Int(info.phys_footprint) / 1_048_576 : -1
  }

  static func write(_ text: String) {
    let who = Bundle.main.bundlePath.hasSuffix(".appex") ? "kb " : "app"
    let time = String(format: "%.3f", Date().timeIntervalSince1970)
    let line = "\(time) \(who) pid \(getpid()) [mem \(footprint) MB, free \(os_proc_available_memory() / 1_048_576) MB] \(text)\n"
    NSLog("OWLSPIKE %@", line)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    if let handle = try? FileHandle(forWritingTo: url) {
      _ = try? handle.seekToEnd()
      try? handle.write(contentsOf: Data(line.utf8))
      try? handle.synchronize()
      try? handle.close()
    } else {
      try? Data(line.utf8).write(to: url)
    }
  }
}
