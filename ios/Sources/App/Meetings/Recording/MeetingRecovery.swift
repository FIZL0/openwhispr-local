// What an interrupted meeting becomes follows OpenWhispr, openwhispr-mobile/src/lib/meetingRecovery.ts (commit
// 41454d8), rewritten for the files kept here. MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import Foundation

/// Puts the meetings right that the last run of the app left unfinished: iOS ended it, it crashed, or the phone died.
enum MeetingRecovery {
  /// After this many launches that got no further, a transcription is no longer started by itself: it may be what
  /// ends the app.
  static let mostResumes = 3

  /// Call once at launch, before a meeting can start. Returns the meetings whose transcription has to go on.
  static func recover(_ store: MeetingStore) -> [UUID] {
    var unfinished: [UUID] = []
    for meeting in store.all {
      let id = meeting.id
      switch meeting.status {
      case .recording:
        if MeetingAudio.isKnownEmpty(store.audio(id)), store.chunks(id).isEmpty {
          // It ended before any sound was kept.
          try? store.delete(id)
          continue
        }
        // The recording's header is behind what was written. Where that can't be put right the sound is still there,
        // and the transcription goes by the file's size.
        _ = MeetingRecordingWriter.repairHeader(at: store.audio(id))
        store.update(id) {
          $0.wasCutOff = true
          $0.duration = MeetingAudio.seconds(of: store.audio(id))
        }
      case .transcribing: break
      case .waiting:
        unfinished.append(id)
        continue
      case .done, .failed: continue
      }
      let isStuck = meeting.resumes >= mostResumes
      store.update(id) {
        $0.status = isStuck ? .failed : .transcribing
        $0.resumes += 1
      }
      if !isStuck { unfinished.append(id) }
    }
    return unfinished
  }
}
