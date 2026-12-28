# The waveform is a still grid of dots, and two soft curves drift through it

On the Test iPhone (iPhone 15 Pro) the waveform of the Dictation keyboard is now a still grid of small dots.
Two soft curves drift through the grid, like Hex. Loudness only makes them swell. While processing, a low slow
wave runs through the dots. At rest, one dim row shows.

## Pictures

- [beside.png](beside.png): the Hex reference beside the recording: resting, listening, Stop to processing, and
  Reduce Motion.
- [light.png](light.png): the light look, in the test app's field.
- [frame-times.txt](frame-times.txt): the frame times of the runs below.

beside.png and light.png were taken before the late-frame line was added to the log. The drawing did not change after.

## What I built

- `ios/Sources/Keyboard/WaveformMotion.swift` is rewritten. It says how bright each dot is at any moment. Loudness
  rises in about 0.1 s and falls in about 0.6 s, then is smoothed. It holds no UIKit.
- `ios/Sources/Keyboard/WaveformView.swift` draws one pixel per dot in a tiny picture. The system enlarges it, and
  it is seen through a fixed mask of round holes. The same picture, smoothed, is the glow.
- 12 tests. Calls from the keyboard's screen are unchanged.

## Decisions

1. The dots are 3.33 pt apart at 3x, on whole pixels, so they all look alike.
2. There are 9 rows in the 32 pt height the layout gives. Hex has 11. The height is not changed, since F33 is
   about the layout.
3. A change between states takes 0.5 s, not 0.35 s.
4. The display link runs all through listening, since the curves drift even in a pause.
5. The dots use the text colour, in light and dark.

## Why F26b's tests missed it

F26b's tests limited only how much a bar's height changed per frame, to 0.2 of the full height. At 60 frames a
second that allows 12 full heights a second. They used test levels only between 0.3 and 0.8, and never compared
neighbours.

`old-bars.swift` reads the old bars as dots, with the new speech-like levels. It finds a 0.86 change in one frame
(new limit 0.18), 0.90 beside (limit 0.4), and 14,512 changes over the limit in 8 s. Even the bar height changed
0.29 in a frame, over F26b's own limit.

The new motion in a test dictation, measured before the last small brightness tweak to the grid: about 0.14 per
frame, 0.31 beside and 0.60 above. The limit between a dot and the one above it is 0.7, since a thin curve on a
dark grid needs that contrast.

## Frame times

- The first run allowed 30 to 60 frames a second, and iOS sometimes ran at 48 (gaps of 20.9 ms). It is now fixed
  at 60.
- Four dictations with nothing recording: 2,621 frames, 0 late, longest gap 16.7 ms, about 0.37 ms of work each
  (`frames.sh`).
- In runs that recorded the screen or took pictures, 3 of 3,528 frames were late, up to 50 ms. The cause of those
  three was not found.
- The measure is the display link in the keyboard. The system's own drawing after it is not in it.

## Found, not this task

In Safari, left running while the iPhone changes from dark to light, the whole keyboard keeps white words and keys
on a light background. It is filed as B4. So the light pictures come from the test app's field.

## Review

A fresh spec review found no bug. It pointed out one line the task did not ask for, `isUserInteractionEnabled`:
removed.

## How to repeat

`dots.sh`, `light.sh` and `frames.sh` have their commands at the top. `beside.py` makes `beside.png`.

## Process

Some source edits were made with a script in the shell, not with the edit tool the runner asks for. The diff, the
tests and the phone checked the result.

## Clean-up

Every run was without `--keep`, so the test app, its keyboard and the models are gone from the Test iPhone. The look
is dark again and Reduce Motion is off.

## Not verified

- Smoothness by eye at 60 frames a second. The recording gives about 15 a second.
- The real microphone. A test wav was fed in.
- Processing in the light. It ended before the first picture.
- Battery use.
- The person's iPhone 18 Pro.
