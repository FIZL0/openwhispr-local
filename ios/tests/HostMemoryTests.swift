import Foundation
// sources: Sources/Keyboard/HostMemory.swift

@main
struct HostMemoryTests {
  static func main() async {
    let start = Date(timeIntervalSince1970: 1_800_000_000), now = start.addingTimeInterval(5000)
    func rig(_ body: (UserDefaults) -> Void) {
      let suite = "HostMemoryTests-\(UUID().uuidString)"
      let defaults = UserDefaults(suiteName: suite)!
      body(defaults)
      defaults.removePersistentDomain(forName: suite)
    }
    await Harness.test("the next keyboard still knows the app of a process") {
      rig { defaults in
        HostMemory(defaults: defaults, startedAt: start).note("com.apple.mobilenotes", process: 14016, now: now)
        HostMemory(defaults: defaults, startedAt: start).note("com.apple.MobileSMS", process: 14020, now: now)
        let next = HostMemory(defaults: defaults, startedAt: start.addingTimeInterval(1))
        expectEqual(next.bundle(of: 14016, now: now.addingTimeInterval(3600)), "com.apple.mobilenotes")
        expectEqual(next.bundle(of: 14020, now: now), "com.apple.MobileSMS")
        expectEqual(next.bundle(of: 14017, now: now), nil)
      }
    }
    await Harness.test("a process ID that can belong to another app by now has no name") {
      rig { defaults in
        let memory = HostMemory(defaults: defaults, startedAt: start)
        memory.note("com.apple.mobilenotes", process: 501, now: now)
        expectEqual(memory.bundle(of: 501, now: now.addingTimeInterval(HostMemory.longest)), nil)
        expectEqual(memory.bundle(of: 501, now: now.addingTimeInterval(-60)), nil)
        let restarted = HostMemory(defaults: defaults, startedAt: start.addingTimeInterval(4000))
        expectEqual(restarted.bundle(of: 501, now: now), nil)
        expectEqual(HostMemory(defaults: defaults, startedAt: nil).bundle(of: 501, now: now), nil)
        memory.note("com.apple.MobileSMS", process: 501, now: now)
        expectEqual(memory.bundle(of: 501, now: now), "com.apple.MobileSMS")
      }
    }
    await Harness.test("only the last 20 are kept, and no empty ones") {
      rig { defaults in
        let memory = HostMemory(defaults: defaults, startedAt: start)
        for process in 1...25 { memory.note("app\(process)", process: process, now: now) }
        expectEqual(memory.bundle(of: 5, now: now), nil)
        expectEqual(memory.bundle(of: 6, now: now), "app6")
        memory.note("", process: 30, now: now)
        memory.note("app", process: 0, now: now)
        expect(memory.bundle(of: 30, now: now) == nil && memory.bundle(of: 0, now: now) == nil)
      }
    }
    Harness.finish("HostMemoryTests")
  }
}
