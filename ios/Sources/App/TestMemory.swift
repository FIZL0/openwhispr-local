import Foundation

/// Too little memory on request, for tests on the test iPhone (docs/device-testing.md). `-testFreeMemory MB` (test
/// builds only) fills the app's memory at launch until iOS allows it only that much more, and keeps it filled.
@MainActor
enum TestMemory {
  private static let megabyte = 1_048_576
  private static let sampler = PeakSampler()
  private static var lowest = UInt64.max

  static func fillIfAsked() {
    let args = ProcessInfo.processInfo.arguments
    guard TestInput.isTestBuild, let i = args.firstIndex(of: "-testFreeMemory"), i + 1 < args.count,
          let megabytes = Int(args[i + 1]), megabytes > 0 else { return }
    let size = 8 * megabyte
    // Random, so that iOS can't make it smaller by compressing it.
    var noise = [UInt8](repeating: 0, count: size)
    arc4random_buf(&noise, size)
    var filled = 0
    while MemoryProbe.availableBytes() > UInt64(megabytes * megabyte + size) {
      // Never freed: it has to stay full until the app is closed.
      UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 16_384).copyMemory(from: noise, byteCount: size)
      filled += size
    }
    AppLog.shared.add("test: filled \(filled / megabyte) MB, \(MemoryProbe.availableBytes() / UInt64(megabyte)) MB free")
    sampler.start()
    lowest = MemoryProbe.availableBytes()
    Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated { noteLowest() } }
  }

  /// How close the app came to its limit, each time it came at least 20 MB closer.
  private static func noteLowest() {
    let now = sampler.minAvailable
    guard now + UInt64(20 * megabyte) <= lowest else { return }
    lowest = now
    AppLog.shared.add("test: \(now / UInt64(megabyte)) MB free at the least")
  }
}
