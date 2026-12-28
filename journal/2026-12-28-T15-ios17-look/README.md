# The iOS 17 look is checked: the Dictation keyboard matches Apple's on iOS 17.5 in the Simulator, light and dark

T14 could not run iOS 17. This check does. iOS 17.5 (21F79) now starts in the Simulator on this desktop (iPhone 15 Pro
model). The Dictation keyboard matches Apple's keyboard there, in light and dark, at rest and with "?", space and Delete
pressed. No app code changed.

The clearest difference is the balloon of a pressed mark when a light app asks for a dark keyboard. It is 107 of 255 on ours and 148 on Apple's.
This is B3, filed from T14. T14 had not captured Apple's balloon there. This check did, and the note is on B3.

## Pictures

Ours is on the left and Apple's on the right.

- [light.png](light.png) and [dark.png](dark.png): at rest, then the "?" key, space and Delete pressed.
- [dark-in-light.png](dark-in-light.png): a dark keyboard in a light app. Rows: at rest, "?", space, Delete.
- [languages.png](languages.png): our language list.
- [measures.txt](measures.txt): the output of T14's measure.py on iOS 17.5, then the values for a dark keyboard in
  a light app. The iOS 18.5 values are in T14's journal.

## What I found

iOS 17.5 and iOS 18.5 give the same values in measure.py. Colours are within 4 of 255. Positions and sizes are identical:
key height, corners, gaps, symbol and word sizes.

Dark keyboard in a light app (colour values are out of 255):

- Background 102 on both. Key 148 on both.
- Delete 119 ours, Return 114 Apple's.
- Pressed space 119 ours, 114 Apple's.
- Pressed Delete 148 ours, 131 to 136 Apple's.
- Balloon of a pressed mark: 107 ours, 148 Apple's. Apple's balloon is the same as its keys. In a dark app both are 107.

The app also opened on iOS 17.5: the first page of Setup, the Home screen and the language list. One dictation was not
made.

## What I changed

No app code. The pictures, scripts and measures in this folder are the record of the check.

Why T14's attempt crashed, and the fixes. Each was made in a scratch copy. x86sim 0.22.2 ran in its own X86SIM_DATA and
X86SIM_CACHE folders, so the shared Simulator install was not touched.

1. iOS 17.5's dyld_sim (dyld-1162) calls dyld_all_image_infos.notification after loading images. A Mac fills that in;
   x86sim leaves it 0. patch-dyld-sim.py makes the three calls no-ops.
2. x86sim's cache builder (dyld-1323) makes a cache that dyld-1162 refuses: a read-only data mapping. The runtime holds
   Apple's matching builder, Contents/Resources/update_dyld_sim_shared_cache, a Mac program. Take it from the dmg again.
   It runs under x86sim's Darling, about 45 s, on rycs as T14 did, because this desktop's runners end a process over 8 GB:
   `darling-prefix/bin/darling shell /Volumes/SystemRoot/PATH/update_dyld_sim_shared_cache -arch arm64 -root ROOT -cache_dir OUT -force`
   with DPREFIX (an empty folder) and X86SIM_SCRATCH set.
3. That builder reads libsystem_kernel, _platform and _pthread for arm64 from the host's /usr/lib/system. Darling's are
   Intel only. host-libs.cpp writes arm64 ones with x86sim's linux/dsc-builder/hostdylib.cpp. Build x86sim's
   build/dsc-builder.sh first, then compile host-libs.cpp with the same flags and link its dyld-1323 objects without
   update_dyld_sim_shared_cache. Arguments: OUT 7. X86SIM_DSC_HOST_LIBS_DIR is Darling's usr/lib/system. llvm-lipo joins
   each with Darling's Intel one, and the result replaces it in the Darling tree, before its prefix is first started.
4. The second cache file is called .01.dylddata. x86sim looks for .01, so make a link. Then run T14's inodes.py. Delete
   CACHE/jc-21F79 after every change to the cache: stale stub files send calls to the wrong functions.
5. x86sim's built-in malloc lacks malloc_type_zone_malloc_with_options_np, which iOS 17's libobjc needs. patch-malloc.py
   gives an entry that iOS 17 does not use that name and argument order. Its offsets are for 0.22.2's libarm64jit.so only.

## How to repeat

1. Download as in T14's "Tried that failed" (cookie from developerservices2.apple.com). Unpack and thin as in T14's
   steps 4 to 7, into X86SIM_DATA/runtimes/ios-17.5-21F79-arm64.
2. Apply the five fixes above.
3. `x86sim device create --model "iPhone 15 Pro" owl-ios17`. Start it with the AppImage as in T14's step 10.
4. Install the test app (ios/build.sh --device). Run `keyboard hardware disconnect`.
5. In Settings, add the keyboard and turn on Full Access, by taps.
6. Run `X86SIM=... PHONE=owl-ios17 looks.sh OUT light dark dark-in-light`, then T14's measure.py and
   measure-dark-in-light.py here.

Hold iFizBox's simulator lock while you do this, as T14 did. Keep the path of X86SIM_CACHE short: a socket path is limited
to 107 bytes.

## Tried that failed

- Raising maxProt in the dyld-1323 cache's header. The cache then mapped, but boot still stopped at the malloc problem.
  It was replaced by Apple's builder before that was found, so it was not tried with the malloc fix.
- GUEST_MALLOC=1. iOS 17's own malloc stops: it wants executable_boothash from the kernel.
- A 0.6 s hold for pressed keys. Apple's long-press menu and trackpad mode come first. 0.35 s is right.

## Oddities

Spotlight's searchd crashes over and over in this Simulator. Not looked into; not needed here.

## Clean-up

The device, runtime, engine copy and downloads are deleted here and on rycs. The simulator lock is free. The shared
x86sim is as it was.

Machines looked at: the Test iPhone is on iOS 27.0.1. The iPhone 7 and iPhone 4S are offline and cannot run iOS 17 at
all. The MacBook is off limits (ACCESS.md). The NAS and the Windows VM
cannot run iOS. So the Simulator was the way.

## Not verified

- A real iPhone on iOS 17. This was the Simulator. No person is asked to look: the Simulator runs Apple's own iOS 17.5
  and keyboard, and nobody here has such an iPhone.
- Pressed Return on iOS 17: looks.sh does not take it. T14 has Apple's on iOS 18.5; ours was not taken there either.
- iOS versions between 17.5 and 18.5, and before 17.5. The app's minimum is 17.0; only 17.5 was run.
- A dictation on iOS 17: the listening waveform and the text after it. There are no models or speech in the Simulator.
- The fixes were not offered to x86sim upstream.
