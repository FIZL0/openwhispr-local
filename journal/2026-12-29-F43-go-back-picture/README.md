# F43: the go-back screen shows the real gesture

"The microphone is on" and "Your text is ready" now show a large drawn iPhone on a loop: a finger goes from the home bar
up a little and on to the right, our card follows it, and the app before comes in with its keyboard up. The text is
"To go back, swipe the bar up, then right."; VoiceOver says the stroke in full. The drawn stroke goes back to Notes on the Test iPhone.

## The stroke, tried on the Test iPhone (`strokes.py`, `iphone.sh`)

Points on a screen 852 high, each stroke twice, from Settings back to Notes.

| Stroke | Ends in |
|---|---|
| Up 26 to 60 points and right, in one curve, begun at 846 or 849 | Notes |
| The same with 60 points, begun at 843 | nothing happens |
| The same with 60 points, begun at 846, over 0.9 s | Notes once, the Home Screen once |
| Up 116 points and right | the Home Screen |
| Flat along the bottom, begun at 846 or 849 | Notes |
| Straight up | the Home Screen |

- So the drawn stroke begins at 846, on the lower edge of the home bar, and rises 42 points.
- From our own app, on both screens, in 0.35 s and in 0.9 s (as long as in the picture, at an even pace): back to Notes 8 times of 8.
- The old text (flat along the bottom edge) was not wrong. The new one is what the person asked to see.

## Looked at, on the Test iPhone (`iphone-pictures.sh`)

- `loop.jpg`: 4 moments of the loop, in light and dark.
- `others.jpg`: "Your text is ready", the Back button, the largest text in light and dark, and Reduce Motion twice, 0.7 s
  apart: the same picture.
- `small.jpg`, in the Simulator: an iPhone 11 Pro (375 x 812), and the Home button's text in 375 x 667 points. The last
  two are an iPhone 13 mini, which the Simulator letterboxes to that size with no home bar (T16 saw it too).
- The Simulator was too slow for the rest, so they were taken on the iPhone. Its light/dark and Reduce Motion are as they
  were, and the app is off it.

## Tried and wrong

- The first drawn stroke began at 843 and did nothing.
- The first runs said that a flat stroke does nothing. They sent it in one step, which iOS does not take for a swipe
  from the edge. In six steps it goes back.
- The hand's place was set with alignment guides, which moved the arrow off the home bar. It is an offset now.
- The Simulator stopped answering while memory was low. New devices showed a black screen for most pictures, also with
  the app running. An iPhone SE never showed the app.

## Decisions

- The symbol (microphone, tick) moved from above the title onto the drawn screen, to leave the room to the iPhone.
- With the largest texts the picture comes first and the page scrolls, else the text pushes it off the screen.
- `-testTripMoment SECONDS` holds the loop still, for pictures.

## Not verified

- A small iPhone in dark, with the Back button, or with the largest text: the Simulator gave black pictures, three times
  over. The iPhone 11 Pro in light has room to spare for the button.
- VoiceOver reading the longer sentence: it is an accessibility label, not listened to.
- The stroke with a real finger: WebDriverAgent sent the touches.
- An iPhone 18 Pro with the final version: seen there in light before the arrow was moved and the text changed.
