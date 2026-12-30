# openwhispr-local glossary

The words for each thing in openwhispr-local: what the person says, what the app shows and what the code calls it, with
a plain definition and the words to avoid. Kept by `agent-runner glossary` (add, show, forget); no implementation
detail. (Format after mattpocock/skills domain-modeling, MIT.)

## Language

**Test app**:
An unfinished build used only by the agents to check something. It is never sent to the person.
_Said_: the test app
_In code_: ios/Sources/App/SpikeApp.swift
_Avoid_: spike, IPA

**Finished app**:
The build that passed every check and is handed to the person.
_Said_: a finished app
_On screen_: OpenWhispr Local
_Avoid_: release candidate

**Test iPhone**:
The iPhone 15 Pro connected to the desktop, which the agents drive themselves. Not the person's own iPhone 18 Pro.
_Said_: the iPhone
_Avoid_: rig, 15-pro

**Simulator**:
The simulated iPhone on the desktop, used to check layout.
_Said_: the simulator
_Avoid_: simbox, x86sim

**Dictation keyboard**:
The keyboard you switch to in any app to dictate text.
_Said_: the keyboard
_On screen_: OpenWhispr Local
_In code_: ios/Sources/Keyboard
_Avoid_: appex, extension

**Raw**:
Dictation mode that inserts the words as they were heard.
_On screen_: Raw
_Avoid_: verbatim

**Polished**:
Dictation mode that cleans up the text before inserting it.
_Said_: cleanup
_On screen_: Polished
_Avoid_: enhanced

**Meeting mode**:
Records a long meeting and gives a transcript with speakers and a summary.
_Said_: meeting mode
_On screen_: Meetings
_In code_: ios/Sources/App/Meetings
_Avoid_: long recording

**Text pass**:
The fixed rules a transcript goes through before it is inserted or cleaned up: spoken punctuation, the word list, filler words and stutters.
_Said_: word rules
_In code_: ios/Sources/Core/TextPass.swift
_Avoid_: post-processing, filter

**Recent**:
The dictations whose text was never confirmed as inserted, kept so none is lost.
_Said_: recent dictations
_On screen_: Recent
_In code_: ios/Sources/Core/PendingResult.swift
_Avoid_: history, rescued, pending

**Word list**:
The names and terms a person wants spelled their way in dictated text.
_Said_: custom words
_On screen_: Word list
_In code_: AppSettings.wordList, WordListView
_Avoid_: dictionary, vocabulary

**Summary model**:
An optional model on the phone that writes the summary of a meeting. Not one of the cleanup models.
_Said_: meeting model
_On screen_: Meeting summaries
_In code_: ios/Sources/Core/SummaryModel.swift
_Avoid_: summarizer, LLM

**Session**:
The time the app keeps the microphone ready so the dictation keyboard can start and stop dictations. It ends by itself after a while without one.
_Said_: session
_On screen_: Session
_In code_: ios/Sources/App/Session, SessionController, DictationSession
_Avoid_: warm mic, background mode

**Debug screen**:
The screen that shows how long each step of the last dictations took, and the app's log. Never the dictated text.
_Said_: debug
_On screen_: Debug
_In code_: DebugView, AppLog, DictationTimings
_Avoid_: diagnostics, console

**Discard**:
Ends a recording and throws it away: it is not turned into text and is not kept in Recent.
_Said_: throw it away
_On screen_: Discard
_In code_: DictationRemote.discard, StopDictation.isDiscarded
_Avoid_: cancel, delete

**Undo**:
For 10 seconds (longer with VoiceOver on) after a dictation is inserted with words that differ from what was heard, puts the words exactly as they were heard in place of the inserted text.
_Said_: undo
_On screen_: Undo
_In code_: DictationStateMachine.undo
_Avoid_: revert, restore

**Live Activity**:
The card on the Lock Screen and in the Dynamic Island that shows how long a meeting has been recorded, with an End button.
_Said_: the lock screen timer
_On screen_: Recording meeting
_In code_: ios/Sources/LiveActivity, MeetingActivity
_Avoid_: widget, banner, pill

**Chunk**:
A stretch of a meeting of at most 15 seconds, cut in a pause, that is transcribed in one go.
_Said_: a part of the meeting
_In code_: MeetingChunk, MeetingChunker
_Avoid_: segment, window

**Speaker**:
One of the voices told apart in a meeting, numbered in the order they are first heard. The person can give each a name, for that meeting only.
_Said_: who is talking
_On screen_: Speaker 1
_In code_: SpeakerTurn, MeetingSpeakers, SpeakerFinder
_Avoid_: participant, voice profile, attendee

**Speaker labels**:
The optional download that tells the speakers of a meeting apart.
_Said_: who said what
_On screen_: Speaker labels
_In code_: ModelItem.speakers
_Avoid_: diarization model, diarizer

**Go back by itself**:
After the dictation keyboard has opened the app to turn the microphone on, the app opens the app the person was dictating in again.
_Said_: return to the app I was in
_On screen_: Go back by itself
_In code_: ReturnToHost, HostFinder, AppSettings.returnsToHost
_Avoid_: auto-return, handoff

**Swipe screen**:
What the app shows when it cannot go back by itself: that the microphone is on, and to swipe up from the home bar and to the right, with a drawn iPhone that shows it.
_Said_: the swipe back screen
_On screen_: The microphone is on
_In code_: SwipeBackView, SwipeBackPicture
_Avoid_: overlay, handoff screen

**Free memory after**:
How long the cleanup model stays in memory with no dictation. It loads again when the next one starts.
_Said_: unload the model
_On screen_: Free memory after
_In code_: AppSettings.cleanupIdleTimeout, ModelResidency
_Avoid_: keep-alive, eviction

**Getting ready**:
What Ribbon 1 does once after its download, for some seconds, so that the first dictation does not have to wait for it.
_Said_: the first load
_On screen_: Getting ready…
_In code_: RibbonReadiness, RibbonFirstLoad
_Avoid_: warm-up, compiling, preparing

**Clean up while I talk**:
A setting, off by default: each stretch of speech that ends in a pause is turned into text, and in Polished cleaned up, during the recording, so the text comes sooner after Done.
_Said_: clean up while I talk
_On screen_: Clean up while I talk
_In code_: LiveChunks, AppSettings.cleansWhileTalking
_Avoid_: streaming, live transcription, partial text

**Home screen**:
The app's first screen: what is still missing, whether the microphone is on, how to dictate, and the way to the other screens.
_Said_: the first screen
_On screen_: OpenWhispr Local
_In code_: ios/Sources/App/Home, HomeView
_Avoid_: main menu, dashboard

**Setup**:
The steps the app shows first, one full screen each: download the models, allow the microphone, add the keyboard, and dictate once. It can be left early and opened again.
_Said_: first-run setup
_On screen_: Go through setup again
_In code_: ios/Sources/App/Onboarding, Setup, SetupStep
_Avoid_: onboarding, wizard, tutorial

**Dots**:
The field of small dots in the dictation keyboard that lies still at rest, follows the voice while you speak and flows while the text is made. Taken from Hex.
_Said_: the waveform
_In code_: DictationDots, DotScope
_Avoid_: waveform, bars, visualizer

**Kept recording**:
A dictation's sound that could not be turned into text. It is in Recent, to try again or delete.
_Said_: the recording
_On screen_: Not turned into text yet
_In code_: KeptRecordings, KeptRecordingsSection, SessionController.retry
_Avoid_: failed dictation, audio backup

**Take**:
One recording of a dictation, from the tap on Dictate until it ends.
_Said_: the recording
_In code_: KeyboardDictation, KeyboardTake
_Avoid_: clip, capture

**Top row**:
The row above the strip: the app's glyph, then the status (Starting…, the running time, or a message), and at the right the language and the mode. Undo shows here too after an insertion.
_Said_: top row
_In code_: KeyboardSurface.swift topBar
_Avoid_: toolbar, header

**Strip**:
The capsule under the top row, with the dots and the large button: Dictate, Done, Retry or Open Settings, and nothing but the dots while processing.
_Said_: strip
_In code_: KeyboardSurface.swift primaryStage
_Avoid_: well, stage

**Cancel**:
Stops waiting for a dictation that is being processed: nothing is inserted, and what was said stays in Recent.
_Said_: cancel
_On screen_: Cancel
_In code_: DictationRemote.cancel, StopDictation.isCancelled
_Avoid_: discard, abort

**Full keyboard**:
The dictation keyboard with letter keys, autocorrect and suggestions; a setting that is off by default
_Said_: full letter keyboard
_On screen_: Full keyboard
_In code_: FullKeyboard, usesFullKeyboard
_Avoid_: Hex keyboard, letter mode

**Dictation strip**:
The one row over the full keyboard's suggestions that shows a dictation, its messages, and the language and mode
_Said_: the row while dictating
_In code_: dictationStrip, isStrip
_Avoid_: overlay, banner

**Swipe typing**:
Typing a word in the full keyboard by sliding one finger over its letters and lifting it
_Said_: sliding over the letters
_In code_: SwipeTyping, syncSwipeTyping
_Avoid_: glide typing, QuickPath, gesture typing

**Emoji panel**:
The emoji that take the place of the full keyboard's letters after a tap on its emoji key
_Said_: the emoji screen
_On screen_: the emoji key
_In code_: EmojiPanelView, openEmojiPanel
_Avoid_: emoji picker, emoji keyboard

**Emoji search**:
Typing with the full keyboard's letters to find an emoji, with the results above them; nothing goes into the text field until an emoji is tapped
_Said_: searching for an emoji
_On screen_: Search emoji
_In code_: EmojiRoutedTarget, beginEmojiSearch
_Avoid_: emoji filter

**Keys' language**:
The language of the full keyboard's letters, autocorrect and suggestions. It follows the dictation language
_Said_: the keys' language
_On screen_: the name on the space bar
_In code_: KeysLanguages, syncLanguage
_Avoid_: keyboard locale, layout language

**With the app closed**:
Where Polished text is cleaned up when the dictation keyboard recorded the take with the app closed: in the keyboard by Text Edit 0.8B where it is downloaded and fits, else by Apple's model; or in the app, by Text Edit.
_Said_: how Polished is cleaned
_On screen_: With the app closed
_In code_: PolishedCleanup, AppSettings.polishedCleanup
_Avoid_: background cleanup, handover, offline mode

**Apple's speech files**:
What Apple's own speech recognition needs on the iPhone to hear one language. Downloaded from Apple on a tap in Models; the dictation keyboard uses them while Ribbon 1 gets ready.
_Said_: Apple's files for the language
_On screen_: Apple's speech files
_In code_: AppleSpeechFiles, AppleSpeechRow, KeyboardAppleSpeech
_Avoid_: assets, language pack, Apple model

**Space trackpad**:
The space bar held still: the keys go blank and the cursor follows the finger until it lifts
_Said_: holding space moves the cursor
_In code_: SpaceTrackpad, TrackpadCursor, SpaceTrackpadFeedback
_Avoid_: cursor mode, joystick

**Stay ready for**:
How long the app keeps running after it was opened to clean up a dictation, so that the next ones are cleaned up without opening it. The microphone stays off.
_Said_: keep the app running after a cleanup
_On screen_: Stay ready for
_In code_: StayReady, SilentSound, ReadyUntil, AppSettings.staysReadyFor
_Avoid_: keep-alive, background mode, warm app
