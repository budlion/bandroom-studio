# MIDI clock and loop boundaries

This offline experiment for [issue 9](https://github.com/budlion/bandroom-studio/issues/9) checks a possible timing algorithm for Studio loops. The test executable sends timestamped bytes to a Swift value in its own process. It never opens a MIDI port or changes a project. Bandroom 3.0.0 does not expose this experimental sender as a hardware output.

## Reproduce on a Mac

Run the command from the repository with Xcode selected. It compiles the test against the application sources. The test prints JSON to standard output and fails on any violated invariant. Run twice to compare deterministic results.

```sh
bash Tests/midi-clock-bench.sh
```

The [test](../Tests/MIDIClockBench.swift) calls `Opus.tempoRamp` and [BeatClock3](../Sources/Opus.swift) to schedule a 73 → 177 → 73 BPM phrase. The selection skips a pickup and covers 3/4, 7/8, 5/16 and 6/8. With 24 clocks per quarter note, these bars receive 72, 84, 30 and 72 pulses. A wrap belongs only to the next pass. Each pulse has an integer nanosecond deadline calculated directly from the original epoch.

An independent integral of the two linear ramps gives the musical duration. A 44.1 kHz audio cache has to use whole frames. The test cuts a silent cache using [BarLoop3.slice](../Sources/Desk3.swift) and scales each deadline within that precise frame duration. This keeps the tempo curve and the count of clock pulses aligned with the repeated audio. It avoids accumulating a fraction of a sample at each wrap.

The receiver decodes Start, Stop, Clock, channel-one note on/off, damper pedal, All Notes Off and All Sound Off. The event definitions follow the MIDI Association's [message summary](https://midi.org/summary-of-midi-1-0-messages) and [control change table](https://midi.org/midi-1-0-control-change-messages). A separate test exercises the pedal threshold, a held note, disconnection with a sounding note and Stop during disconnection. Reconnection clears the old receiver state and waits for an explicit Start. The sender drops queued events carrying an expired generation, including pulses scheduled before a disconnect.

## Results on Apple M4

Two runs produced identical JSON on 18 December 2026.

| Check | Observed |
| --- | ---: |
| Scheduled passes | 1,000 |
| Received pulses | 258,000 |
| Simulated timeline | 5,492.993 s |
| Maximum clock error at an audio wrap | 0.497 ns |
| Largest inverse-mapped beat error | 1.48 × 10⁻⁹ quarter notes |
| Stop, sustain, disconnect and reconnect checks | Pass |

The ideal ramp lasts 5.492983057 seconds. The sample-aligned loop occupies 242,241 frames, or 5.492993197 seconds. Repeating the musical duration independently would put the clock about 10.14 ms ahead of the audio after 1,000 passes. The sub-nanosecond figure above describes only the rounding error of the computed timestamp relative to the cached audio boundary.

## Interpretation

The clock is relative to the beginning of the selected loop. The experiment does not implement song position, external seek or Continue. A disconnected physical device cannot receive cleanup messages while unplugged. Before enabling real output, measure scheduling jitter, endpoint identity, transport recovery and actual audio alignment with wired devices. These calculations cannot establish real-time latency or guarantee that a hardware synth honors controller resets.
