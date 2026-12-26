import Foundation

/// Downloads one model file from Hugging Face on the user's tap, with progress, into `destination`. A file already
/// there with the expected size is kept, so a second tap of a test button skips the download.
final class ModelDownload: NSObject, URLSessionDownloadDelegate {
  private let destination: URL
  private let onProgress: @Sendable (String) -> Void
  private var continuation: CheckedContinuation<URL, Error>?
  private var lastReport = Date.distantPast

  private init(destination: URL, onProgress: @escaping @Sendable (String) -> Void) {
    self.destination = destination
    self.onProgress = onProgress
  }

  static func fetch(_ url: URL, to destination: URL, expectedBytes: Int64,
                    onProgress: @escaping @Sendable (String) -> Void) async throws -> URL {
    if let size = (try? FileManager.default.attributesOfItem(atPath: destination.path))?[.size] as? NSNumber,
       size.int64Value == expectedBytes {
      return destination
    }
    let job = ModelDownload(destination: destination, onProgress: onProgress)
    let session = URLSession(configuration: .default, delegate: job, delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    return try await withCheckedThrowingContinuation { c in
      job.continuation = c
      session.downloadTask(with: url).resume()
    }
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                  totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
    guard Date().timeIntervalSince(lastReport) > 0.5 else { return }
    lastReport = Date()
    let pct = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) * 100 : 0
    onProgress(String(format: "Downloading %@: %.0f%% of %@", destination.lastPathComponent, pct,
                      Spike.mb(UInt64(max(totalBytesExpectedToWrite, 0)))))
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
    do {
      if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
        throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
      }
      try? FileManager.default.removeItem(at: destination)
      try FileManager.default.moveItem(at: location, to: destination)
      continuation?.resume(returning: destination)
    } catch {
      continuation?.resume(throwing: error)
    }
    continuation = nil
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if let error {
      continuation?.resume(throwing: error)
      continuation = nil
    }
  }
}
