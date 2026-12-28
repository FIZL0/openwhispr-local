# R3: why "Go ahead." and "Good." are missing from a meeting transcript

**Answer: Ribbon 1 leaves them out. Our code drops nothing, so no fix task is filed.**

Run on the Test iPhone with the F6 two-speaker wav (made again with `make-wav.py`, 147.4 s), through a real meeting.
Temporary logging (not committed) recorded each **Chunk**'s raw Ribbon text, its timed words, what was kept, and
extra Ribbon calls on parts of each Chunk. Full output: `r3-probe.txt` here.

In all 13 Chunks the word count of the raw text, of the timed words and of the kept text is the same.

## "Go ahead." (Chunk 12.40-25.84 s)

Raw output, 33 words:

> I have been worried about it since last week. What is the problem? The new checkout page is not ready. The design is
> finished, but the payment tests still fail on older phones.

The same audio with other input (times are inside the Chunk):

- the Chunk with 1 s of silence in front: "... last week. **Go ahead,** what is the problem? ..."
- 3.46-5.04 s alone: "**Go ahead.** What is the problem?"
- 3.46 s to the end: "**Though a hat,** what is the problem? ..."
- again, and with language auto: missing as before

So the words are in the audio, and whether Ribbon writes them depends on what surrounds them.

## "Good." (Chunk 121.20-133.36 s)

Raw output, 35 words:

> Fair enough, I will call them tomorrow morning and ask for a written explanation. Thank you, and I will collect three
> other offers so that we can compare them in April. Is there anything else?

It is missing in every variant, also 10.72-12.02 s alone ("Is there anything else?"). The voice makes "Good." only
0.24 s long and `make-wav.py` joins it to the next sentence with no gap (checked by synthesizing the line again).

## Not about Chunk edges

Both sentences are well inside their Chunks (F6a took 51 s and 114 s for the edges; a Chunk is at most 15 s).

## A possible workaround (not done)

One second of silence in front of the Chunk brought "Go ahead" back, but not "Good.". This is one case. Before using it,
it needs a word-by-word comparison over many recordings, since it could lose other words.

## Tried

The first device run failed: `device-test.sh` waits 90 s for the app to take in the test wav, and this one is 147 s.
`OWL_INPUT_WAIT=220` fixes it.

## Not verified

- Real voices, and a very short sentence with a pause after it. Only the two synthetic voices were tried.
- Whether "Good." can be heard by ear in the wav: nobody listened.
