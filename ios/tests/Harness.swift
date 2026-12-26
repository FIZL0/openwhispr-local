import Foundation

// A few lines in place of XCTest, which needs SwiftPM to find its tests on Linux. ios/check.sh builds each
// ios/tests/*Tests.swift with this file and Sources/Core into a program of its own, and runs it.

/// A test file's `@main` calls `test` for each case, then `finish`.
enum Harness {
  nonisolated(unsafe) static var failures = 0
  nonisolated(unsafe) static var count = 0

  static func test(_ name: String, _ body: () async throws -> Void) async {
    count += 1
    let before = failures
    do { try await body() } catch { failures += 1; print("  threw \(error)") }
    if failures > before { print("FAILED: \(name)") }
  }

  static func finish(_ suite: String) -> Never {
    print(failures == 0 ? "\(suite) ok (\(count) tests)" : "\(suite): \(failures) failures in \(count) tests")
    exit(failures == 0 ? 0 : 1)
  }
}

func expect(_ ok: Bool, _ what: String = "", line: Int = #line) {
  if !ok { Harness.failures += 1; print("  line \(line): expected \(what.isEmpty ? "true" : what)") }
}

func expectEqual<T: Equatable>(_ got: T, _ want: T, line: Int = #line) {
  if got != want { Harness.failures += 1; print("  line \(line): got \(got)\n    want \(want)") }
}

func expectThrows<E: Error & Equatable>(_ want: E, line: Int = #line, _ body: () async throws -> Void) async {
  do {
    try await body()
    expect(false, "to throw \(want)", line: line)
  } catch let error as E { expectEqual(error, want, line: line) } catch { expect(false, "\(want), threw \(error)", line: line) }
}
