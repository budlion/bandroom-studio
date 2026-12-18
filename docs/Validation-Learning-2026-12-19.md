# Studio learning and extensions verification

19 December 2026 · macOS 27.3 arm64 · Xcode 27.2 (27B52)

Tested `76143c6a6d9e7ddbf6abbab65141a55a07141f9c` against `47f7d3efc5a825a7394f1b26b01588d948e45bc5`. The [merge procedure and manual cases](Verification.md) apply to both language settings. See also the [architecture review](Architecture-Review-2026-12-19.md).

## Reproduction

```sh
BANDROOM_GATE_VERSION=3.1.0-dev.1 bash scripts/merge-gate.sh 47f7d3e
```

| Area | Observed result |
| --- | --- |
| Repository and documentation | Checked 294 tracked files, 286 local links, qpdf, the documentation diff and both rule self-tests. |
| Release verification | Mac arm64 and generic iOS Simulator builds, CLI, simulated MIDI, render, transactions, recovery, editor and isolated live-control tests passed in 581 seconds. |
| Guided practice | [Lesson tests](../Tests/LearningCheck.swift) checked each of 16 starting states, goal transitions, fresh retries and a separate desk. The tests simulate the playback clock. A stopped cursor in bar 2, both tracks soloed, an extra note in the wrong bar, pan left, a master-only rig change and an arbitrary note edit all failed their corresponding goals. |
| Arrangement recipes | [Library and host tests](../Tests/PluginCheck.swift) exercised import, duplicate IDs, disable and re-enable, invalid files, audition, removal, stale proposals and one-step undo. The extracted practice score had 15 piano and 8 guitar notes. Chamber Pulse changed 11 notes on the selected piano track. Original and variant WAVs each had 423,360 stereo frames at 44.1 kHz. |
| Context and recording | Rig A/B checked level matching, preservation of audio and surrounding scenes, stale inputs and undo. Strudel covered 66 CLI calls, solo, original and ensemble renders. Four-bar capture covered count-in, timestamp conversion, sustain, limits, interruption, review and undo. |
| Load and repeatability | The CLI rendered 96 tracks with 8,640 notes and rejected 56 invalid cases. JSON, MIDI and MusicXML round-tripped 13 tracks, 57 bars and 1,249 notes. Six writers competed for one destination and exactly one succeeded. Sixteen WAV renders of the same 184.1-second project had identical SHA-256, taking 2.471 to 2.877 seconds each. |
| DSP | 5,475 key checks across 118 variants reported zero faults. There were 1,000 edit operations and 161 tempo sweeps. Offline scheduling and fill timing recorded zero over-budget blocks in 132,898 samples. Device I/O was off. |
| Appearance | The palette run passed in 111 seconds. Reviewed the default purple layout, compact colors, Chinese and English learning views, narrow Strudel, blueprint and comparison panels, portrait, landscape and panoramic layouts. The 13-track desktop fixture showed the full last row and legible dock labels. |
| Packaging | Passed in 179 seconds. Universal Mac, arm64 iOS Simulator and docs + Skill ZIPs passed architecture, asset and archive checks. All three checksums verified. The extracted launcher rendered the demo, round-tripped Canon.strudel and produced and validated a Chamber Pulse proposal. |

The local gate passed in 872 seconds. It saved 63 theme images, the learning and editor snapshots, logs, stress reports and unsigned packages outside Git. This record is a documentation-only follow-up to the tested commit.

## Native interaction case

Use the English Candy skin, a 1,370 by 860 point Mac content view, and the four-bar exercise as a disposable working score. These coordinates are a reference for that size only. The test window used an isolated preferences suite.

1. Click Learn at (48, 88). In the 570 by 640 point sheet choose Hear the guitar alone at (70, 337). Click Guitar at (60, 327) and S at (139, 328). Expect one completed lesson.
2. Close at (520, 33). Open Learn again. The check must remain. Choose Add a note at (72, 390), then click the C4 row at (315, 371). Expect two completed lessons.
3. Close again. Check the original score, revision and undo stack throughout. No changes are expected. Also try Show hint, Undo, Next lesson and Restart in a separate practice run.

The book entry opened at 320 and 390 points in the Mac test host. Earlier direct synthetic event dispatch missed some gestures. The repeat used the AppKit event queue, separate down and up events and a layout wait. Both goals completed. During integration, the contact callback changed from two to three parameters. The corrected recording surface releases contacts when geometry changes. The full test used that correction.

## Remaining checks

The local machine had no bootable iOS runtime. Simulator compilation does not exercise an iPhone. Run rotation, multi-touch and VoiceOver checks on target devices. Real MIDI timing, MOTU M4 routing and disconnect recovery, audible levels and first-time learner comprehension require separate observation. No signing, notarization or release publication was tested.
