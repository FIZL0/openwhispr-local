# R5a: Text Edit inside the keyboard

The findings are in `docs/research/text-edit-in-keyboard.md`. The answer: build it, as F46.

## What I did

I made a scratch copy of `ios/` with the model code added to the keyboard. The copy was never in `ios/` in this repo.

- The keyboard compiles LlamaEngine and Guesser and links llama.framework.
- LlamaEngine got micro-batch and max-outputs settings.
- llama.sh built llama.cpp without Metal registration.
- The full keyboard framework was left out of the spike, because compiling it ran out of memory on the build machine.
- A runner script drove one try per keyboard launch.

## Files

`spike/` holds the test code. It has no model files.

- Python: `te.py`, `convert.py`, `run_torch.py`, `run_fake.py`, `run_half.py`, `inspect_gguf.py`, `flat.py`.
- Shell: `drive.sh`.
- Swift: `Spike.swift`, `SpikeCoreML.swift`, `SpikeSetup.swift`, `SpikeProbe.swift`.

`results/` holds the logs and scores of the runs.

- `log-A-to-D.txt`: the log for tries A to D.
- `log-E-to-G.txt`: the log for tries E to G.
- `log-H.txt`: the log for try H.
- `log-I.txt`: the log for try I.
- `log-J.txt`: the log for try J.
- `log-K-L.txt`: the log for tries K and L.
- `probe-coreml.txt`: the Core ML probe.
- `desktop-precision.txt`: the converted model's precision checked on the build machine.
- `scores-D-q4-c512-b16-o1.txt`: the three sentences of try D.
- `scores-E-q8-nometal-c1024-b16.txt`: the score run for try E.
- `scores-F-q4-nometal-c1024-b16.txt`: the score run for try F.
- `scores-H-coreml-ane-stateless.txt`: the score run for try H.
- `scores-J-q4-long-c1024.txt`: the score run for try J.
- `scores-K-q4-c1024-repeat.txt`: the score run for try K.
- `scores-L-q4-c1024-wait.txt`: the score run for try L.

## What failed

- Builds stopped for low memory. I waited and ran them again.
- The phone file tool cannot push folders. The model packages went as flat names, and the app put them together.
- The Neural Engine refused the stateful Core ML parts.
- One phone run hung, waiting for a log line that two threads writing at once lost. I stopped it by its pid and fixed it with a lock.
- Removing the test app left its sample sound file in the phone's shared folder, which would have failed later phone
  tests. A build that only deletes that folder removed it, and a last run of `device-test.sh` passed: app, keyboard and
  models are gone. A file `owl-aside/Models/fake.bin` in that shared folder is not from this task and was left.

## Not verified

The iPhone 18 Pro, other iPhones and iOS versions. Full keyboard on (about 4 MB more). Takes recorded through the microphone with the model loaded, since the spike transcribed a sound file. Q8 without Metal more than once. The cause of the memory jump. Heat, Low Power Mode, memory warnings, and use inside other apps than the test screen. Whether real long takes lose words.
