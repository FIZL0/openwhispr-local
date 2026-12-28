# Before iOS 26, the balloon over a pressed mark matches Apple's: grey 148 on a light iPhone, 107 on a dark one

This is the follow-up to T14. Only the balloon changed. I measured it in the Simulator (iPhone 15 Pro model, iOS 18.5)
with Apple's keyboard and ours side by side. The keys are not changed here. Their new look comes from F33a, on the same
branch.

## The problem

Before iOS 26, when a light app asks for a dark Dictation keyboard, the balloon above a pressed mark was a fixed grey 107
on a background of 101. It was hard to see.

## What Apple does

I pressed "(" on Apple's keyboard. It has no alternatives, so no list opens. (A held "?" opens Apple's list of
alternatives. My first try showed that, so I used "(".)

- Light iPhone: the balloon is grey 148 to 150 on a background of 102.
- Dark iPhone: the balloon is grey 106 to 107 on a background of 43.

In both cases the balloon is the colour of Apple's keys. Nothing shows through it.

## What I changed

- `ios/Sources/Keyboard/KeyboardKey.swift`: before iOS 26, the dark balloon is grey 148 (0.58) when the iPhone is light,
  and stays grey 107 (0.42) when it is dark. iOS 26 and later are unchanged.
- The code reads the iPhone's look from `UIScreen.main.traitCollection`. I first tried the keyboard window's trait
  collection. That did not work: iOS gives the window the look the field asks for, so the balloon stayed at 107.

## Why not see-through white like the keys

The strip with the waveform lies below the balloon. Its dots would show through the mark. So the balloon is solid grey.

## Checked

Picture: [balloon.png](balloon.png). Top row: ours before, ours after, then Apple's, on a light iPhone with the
`-testDarkKeyboard` field. Bottom row: ours, then Apple's, on a dark iPhone.

Our keys differ from Apple's on purpose (F33a), so only the balloon is matched.

- The white mark on grey 148 is about 3:1 contrast, the same as Apple's. The mark is 38 pt.

## Limit

An app that is always dark, on a light iPhone, gets the lighter balloon (148) on a dark background. It is clearly
visible, but lighter than Apple's.

## How to repeat

Corrections to the steps in T14:

- x86sim's own `ipsw` and `7zz` are in `~/.local/share/x86sim/app/0.18.0/bin`. Nothing needs installing.
- The folder for `ipsw fw aea -o` must exist first.
- The dyld cache builder needs `-host_libs_dir` pointing to a copy of
  `~/.local/share/x86sim/darling-prefix/libexec/darling/usr/lib/system`. Without it, it stops at
  "Symbol not found: _ffsll".
- Command: `x86sim-dsc-builder-1323 -arch arm64 -host_libs_dir HOSTLIBS -root ROOT -cache_dir CACHE -force`. It took
  43 s on the machine with more memory.
- Copy only the Mach-O files and links to ROOT (4.8 GB), not the whole runtime. Use `rsync -a`, so the times stay the same.
- Open the Test app once with `-testPage -testReset`. Without `-testPage`, the first-run setup shows.
- After a model download was started in the Test app, it crashed again and again on this Simulator, with the same
  memory-warning crash as in T14. `-testReset` cleared it.

Hold the simulator lock (`tools/ui-sim.sh lock`) while you do this.

## Clean-up

The Simulator device, the runtime, the downloads and the folder on the other machine are to be deleted at the end of
F33a, which uses the same Simulator.

## Not verified

- iOS 17. Its Simulator does not start here (see T14).
- A real iPhone before iOS 26. It is not the Test iPhone, and none is here.
- iOS 26 and later were not run again. Only the values before iOS 26 changed, which I read in the code.
