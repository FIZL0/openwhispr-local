// After Hex (https://github.com/anomalyco/hex), ios/HEXShared/KeyboardSurface+ViewModel.swift (commit 00ff25e).
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
// Hex's names for what its surface reads, over our DictationStateMachine in place of Hex's bridge to its app. Left out:
// routes, translation, live words, emoji, Paste dictation, the time the session has left.
import Combine
import SwiftUI
import UIKit

/// The dictation bar's state: its phase, the style and language trays, the message, and the clock
/// the surface reads. Kept beside the surface view.
@MainActor
final class KeyboardViewModel: ObservableObject {
    enum PickerTray: Equatable {
        case none
        case style
        case language
        /// More languages…: every other language, in place of the keys.
        case moreLanguages
    }

    enum StagePhase: Equatable {
        case idle
        case starting
        case recording
        case transcribing
        case failed
    }

    /// Mutually exclusive status shown in the dictation bar's leading slot.
    enum StatusSlot: Equatable {
        case none
        case noAccess(String)
        case starting
        case recording
        case message(String, isFailure: Bool)
    }

    /// All that follows from the state machine, so that one change of state is one animation.
    private struct Look: Equatable {
        var stagePhase = StagePhase.idle
        var statusSlot = StatusSlot.none
        var mainButton: DictationStateMachine.Button? = .dictate
        var sideButton: DictationStateMachine.Button?
        var spoken: String?
        var undoHint: String?
        var canPick = true
        /// The full keyboard: this takes the place of its suggestions.
        var coversSuggestions = false
    }

    let clock = KeyboardClockModel()
    let dots = DictationDots()

    @Published private var look = Look()
    var stagePhase: StagePhase { look.stagePhase }
    var statusSlot: StatusSlot { look.statusSlot }
    var mainButton: DictationStateMachine.Button? { look.mainButton }
    var sideButton: DictationStateMachine.Button? { look.sideButton }
    /// What VoiceOver says of the Done button.
    var spoken: String? { look.spoken }
    var undoHint: String? { look.undoHint }
    /// The language and the mode stay as they are during a dictation.
    var canPick: Bool { look.canPick }

    var coversSuggestions: Bool { look.coversSuggestions || showsPickers }
    /// The full keyboard shows the language and the mode in place of its suggestions.
    @Published var showsPickers = false

    /// iOS keeps a keyboard running after it goes: no dots move then.
    @Published var isOnScreen = false
    @Published var needsGlobeKey = true
    /// The bar's return key for the field's type, and whether it's on.
    @Published var returnKey = ReturnKeyStyle(.default)
    @Published var returnKeyEnabled = true

    @Published var style: DictationMode = .polished
    @Published var activeTray: PickerTray = .none
    /// The dictation language (nil to detect it), and the languages the quick switch offers.
    @Published var dictationLanguage: String?
    @Published var languageChoices: [String] = []
    /// Every other language, for More languages….
    @Published var moreLanguages: [String] = []
    /// The language a long press on its chip offered to remove: Remove shows beside it.
    @Published var removingLanguage: String?

    /// Dictate, Retry or Open Settings, as `mainButton` says.
    var onDictateTap: (() -> Void)?
    var onStopTap: (() -> Void)?
    var onCancelTap: (() -> Void)?
    var onUndoTap: (() -> Void)?
    /// The full keyboard: Undo went away under VoiceOver's cursor.
    var onUndoLeftCursor: (() -> Void)?
    /// The full keyboard: back to its suggestions.
    var onCloseStrip: (() -> Void)?
    /// Whether a dictation starts without leaving the app one is in.
    var dictatesInPlace: (() -> Bool)?
    var onOpenApp: (() -> Void)?
    var onStyleSelected: ((DictationMode) -> Void)?
    /// A language picked in the keyboard's switch; nil detects it.
    var onLanguageSelected: ((String?) -> Void)?
    /// A language taken off the keyboard's switch (a long press on it, then Remove).
    var onLanguageRemoved: ((String) -> Void)?
    var onSpace: (() -> Void)?
    /// The space bar slid as a trackpad: move the cursor by this many characters.
    var onMoveCursor: ((Int) -> Void)?
    /// A punctuation key.
    var onInsertText: ((String) -> Void)?
    var onDelete: (() -> Void)?
    var onReturn: (() -> Void)?
    weak var inputViewController: UIInputViewController?

    var dotScopePhase: DotScopePhase {
        switch stagePhase {
        case .idle: .idle
        case .starting: .starting
        case .recording: .recording
        case .transcribing: .processing
        case .failed: .failed
        }
    }

    /// Push-to-talk is available when idle or after a failure and dictation stays in-place.
    var canPushToTalk: Bool {
        (mainButton == .dictate || mainButton == .retry) && dictatesInPlace?() == true
    }

    func setActiveTray(_ tray: PickerTray, reduceMotion: Bool) {
        guard activeTray != tray else { return }
        withAnimation(HexMotion.trayAnimation(reduceMotion: reduceMotion)) {
            activeTray = tray
            removingLanguage = nil
        }
    }

    func follow(_ machine: DictationStateMachine, now: Date, animated: Bool) {
        clock.update(recordingElapsed: machine.listened(until: now))
        let next = Self.look(of: machine)
        guard next != look else { return }
        if next.stagePhase != look.stagePhase { dots.phaseEnds(look.stagePhase, next: next.stagePhase) }
        let commit = {
            self.look = next
            // The pickers take no taps now, and More languages covers the Done button.
            if !next.canPick {
                self.activeTray = .none
                self.showsPickers = false
            }
        }
        if animated {
            withAnimation(HexMotion.stageAnimation(reduceMotion: UIAccessibility.isReduceMotionEnabled), commit)
        } else {
            commit()
        }
    }

    private static func look(of machine: DictationStateMachine) -> Look {
        var look = Look(
            mainButton: machine.mainButton, sideButton: machine.sideButton, spoken: machine.spoken,
            canPick: machine.canPick)
        switch machine.dots {
        case .resting: look.stagePhase = .idle
        case .starting: look.stagePhase = .starting
        case .listening: look.stagePhase = .recording
        case .processing: look.stagePhase = .transcribing
        }
        switch machine.state {
        // Without Full Access, Dictate opens Settings.
        case .ready, .needsFullAccess: break
        default: look.coversSuggestions = true
        }
        switch machine.state {
        case .starting: look.statusSlot = .starting
        case .listening: look.statusSlot = .recording
        case .canUndo: look.undoHint = machine.message
        case .needsFullAccess: look.statusSlot = .noAccess(machine.message ?? "")
        case .microphoneDenied, .microphoneBusy:
            look.stagePhase = .failed
            look.statusSlot = .message(machine.message ?? "", isFailure: true)
        case .ready, .processing, .hint:
            if let message = machine.message { look.statusSlot = .message(message, isFailure: false) }
        }
        return look
    }
}
