# Bandroom Studio 3.0.0 validation

18 December 2026 · Mac mini, Apple M4, macOS 27.3, Xcode 27.2 · [Cases](Verification.md) · [Release history](../RELEASE_NOTES.md)

## Checks run during development

| Case | Observed result |
| --- | --- |
| [Insert a Stage take](Take-Transfer.md) | 25 recovery and insertion checks, including a microphone fixture at 82 BPM. The first run caught a one-frame rounding error. Using decoded sample counts fixed it. Reject a stale take and an overlong insert without altering the session. |
| [Counterpoint](../Tests/Counterpoint.strudel) | Canon and the 18-track fixture produced 56 and 732 note events. Both note exports matched the independently run Strudel 1.3.0 reference. The maximum timing difference was under 4 × 10⁻¹⁵ beats. The extra runtime is only used for development. |
| [Agent contract](Agent-Capabilities.md) | 20 workflows, 39 JavaScript methods, 26 full-control actions, 13 edits and two invitation actions. One four-way offline comparison measured −30.8 LUFS per clip with an independent meter. The result does not predict other mixes. |
| [Device checks](../Tests/Devices3Test.swift) | M4 and KeyLab 49 inputs connected and disconnected with recording and monitoring off. The stopped engine routed to four M4 outputs. Both players advanced while sending silence to M4. The first 256 or more Stage frames arrived 102 ms after setup began in one trial. This includes startup and is not round-trip latency. Apple delay and reverb processed synthetic input offline. |
| [Project I/O](../Tests/project-bench.sh) | Four 180-second mono clips produced an 84.7 MB project. Median save and rotation across five warm edits measured 173 ms, with a 138–335 ms range. Preview 4's earlier median on this machine was 219 ms. Disk load varied. An experimental file clone was slower and was discarded. |
| [Lifecycle test](../Tests/Mobile/StageLifecycle.swift) | The first iPhone Air run on iOS 26.5 passed recording, rotation and resume. Frame review caught an abbreviated bar number and a cropped landscape capture. The follow-up uses a numeric fallback and captures the full screen. The local Mac has the SDK only. See the simulator job for runtime evidence. |

## Repeat and inspect

Run the [full verification](Verification.md#before-merging) at the release tag and compare against `v3.0.0-preview.4`. Inspect the generated frames in both languages. Never enter customer material in a fixture. Keep machine-specific logs and generated packages outside Git.

To repeat the hardware test, first confirm the names and pick an idle interface. The command connects to the two specified MIDI inputs and explicitly starts a silent output stream. It does not record, change the system output or test the microphone. The ordinary suite uses simulated input.

```sh
bash Tests/check-modules.sh --hardware --apple-au \
  --probe-midi 'KL Essential 49 mk3MIDI' --probe-midi M4 --silent-output M4
bash Tests/project-bench.sh > /tmp/bandroom-io.csv
```

The save queue stays independent of playback. The writer hashes already validated data and checks disk bytes before backup rotation. Unexpected bytes require full validation. A queued save cannot supersede a newer synchronous flush. The queue and a corrupt-current-file scenario are exercised by [StudioCheck](../Tests/StudioCheck.swift). Keep the existing app targets until further measurements show that additional Swift packages improve incremental builds.

## Checks that need a person

- Record a four-bar performance, insert it, compare two alternatives, accept one and undo. Repeat with reduced motion and VoiceOver. Record completion time, incorrect taps and any unintended changes. Verify focus across octaves, identical pedals and connections.
- With consent, compare fixed and on-demand practice hints across octaves. Measure unaided accuracy, missed releases and unintended edits. Repeat the arrangement requests with rules and an available on-device classifier. Track clarification, cancellation, time to first audition and retained edits. The model was unavailable on this host.
- Measure audible input, physical pedal behavior, DIN and USB hot-plugging and loopback latency on a wired setup. Test multi-touch on an actual phone. No pass is claimed for these checks.

## Distribution

The Mac ZIP targets Apple silicon and Intel, without Developer ID signing or notarization. The arm64 Simulator ZIP cannot run on an iPhone. A GitHub release does not provide TestFlight or App Store distribution. See the [finite Strudel boundary](Strudel-Live-Decision.md) for the live runtime decision.

## Timing and navigation

The [MIDI clock prototype](MIDI-Clock.md) used an in-memory receiver. It delivered 258,000 pulses across 1,000 loops. It does not drive hardware. Control selection in the pedal editor was checked in both languages at 320 × 540 and 667 × 318 points. The 13 cables joining 12 identical pedals and the endpoints each have distinct names.
