# Strudel workspace verification

19 December 2026 · macOS 27.3 arm64 · Xcode 27.2 (27B52)

Compared `1ef189afd77cf14493ae5364ef72650e05521d4b` to `0ffb33d50d37c287106e82fbcbc321e6bb2487ae`. The [design record](https://github.com/budlion/bandroom-studio/issues/11) explains why the workspace ships with Studio. The [supported grammar](Strudel.md) remains bounded. The editor never runs imported text as JavaScript.

## Reproduction

Run these commands at the tested revision. The switch check activates a temporary application window in a logged-in Mac session. Use a display with room to enlarge a 710 × 515 content area.

```sh
BANDROOM_GATE_VERSION=3.1.0-dev.3 bash scripts/merge-gate.sh 0ffb33d
bash Tests/workspace-switch.sh
bash Tests/ios-smoke.sh "$(mktemp -d)" --build-only
```

See [IDE-01 through IDE-03](Verification.md#manual-checks) and the [navigation verification](Validation-Navigation-2026-12-19.md). The iOS UI test build also requires XcodeGen.

| Area | Evidence |
| --- | --- |
| Workspace | [Native Mac commands](../Tests/WorkspaceSwitch.swift) passed 46 checks. After a text edit, 20 complete round trips retained the source, track selection, Mixer, score and revision. A small window expanded on entry and returned to its prior frame on exit. The underlying directory command was disabled while editing. |
| Text | [AppKit checks](../Tests/NativeCodeCheck.swift) covered UTF-16 navigation, search wrapping, line numbers, scroll position, selection, input method composition and native undo. [Editor tests](../Tests/EditorCheck.swift) rendered the workspace at 1380 × 900, 1024 × 768, 834 × 1194, 390 × 700 and 667 × 320 plus a two-tab example in both languages. |
| Drafts | [Draft tests](../Tests/StrudelDraftCheck.swift) covered Unicode, incomplete text, project isolation, a full eight-file shelf, deleted and damaged files, save failure and export fallback. Moving the cursor changed the index without rewriting the text body. |
| Score | [Link tests](../Tests/LinkedPatternCheck.swift) checked 3/4 placement, track order, UUID preservation, sidechains, mixing, duplicate notes, outside notes, a full 96-track project, legacy scores, conflicts and one-step undo and redo. A change to either source or revision invalidated a prepared take. |
| Interchange | [CLI checks](../Tests/StrudelCheck.py) passed 66 invocations, including the 56-note Canon, 732-note Counterpoint, byte-preserving export, projection round trips, malformed input and tempo conflicts. |
| Stress | A separate 96-track, 8,640-note fixture rendered 16.72 seconds of music in 1.62 seconds. Its audio-only run took 1.27 seconds. Timings describe this machine. |
| Tablet | The generic iOS Simulator application and UI test bundle built. A Mac SwiftUI host at 834 × 1112 showed separate project and inspector drawers. Closing the project drawer and returning to the arrangement preserved the score and revision. The local system had no bootable iOS runtime. |
| Repeatability | All 16 renders of a 57-bar, 1,249-note score had identical WAV digests. The offline DSP harness reported zero blocks over budget across 132,898 blocks. It did not open a physical device. |
| Local merge gate | All seven stages passed in 931 seconds. Verification took 611 seconds, themes 123 and packaging 195. The two app archives and documentation bundle passed checksum checks. The macOS package includes arm64 and x86_64. The iOS package targets arm64 Simulator. Both are unsigned previews. |

## A musician’s round trip

In separate Chinese and English runs, a native SwiftUI test host opened an eight-bar practice score at 88 BPM. It contained piano, cello and pipa with Chamber on send A. The 58 notes came from a separate arrangement of the Canon. The host changed the first pipa F♯5 to A5, previewed the edited phrase and applied **Update linked**. Preview left the entire project and revision unchanged. Applying preserved all three track IDs, the piano and the cello. Only the pipa notes and committed source changed. One undo restored the original project.

Exported source matched the original bytes. Reimporting the note projection reproduced instrument, pitch, velocity, onset and duration for all 58 notes. The stereo mix lasted 24.82 seconds including a three-second tail, at 44.1 kHz and 24 bits. It measured −20.34 LUFS and −5.88 dBTP. Project JSON retains the associated mix and source.

## Reruns and limits

- The first shortcut probe supplied an uppercase key for the event’s unmodified character. The retained case uses the native menu, an uppercase character and a lowercase unmodified key. A parallel build during a source edit was discarded and the saved switch test rerun against the committed source.
- An additional screenshot harness timed out when driven with extra launch arguments. Its main thread was idle in the AppKit event loop. The same app launched and captured the score without those arguments. The bilingual edit runs used a separate hosting window. These checks do not diagnose every launch configuration.
- The physical iPad keyboard, touch gestures, rotation under load, external MIDI, audio hardware and subjective listening remain manual checks. Run `bash Tests/ios-smoke.sh "$(mktemp -d)" --ipad` on a Mac with a compatible simulator runtime for the tablet UI cases.
- The active link belongs to the most recently committed track group. Copying the current project as code only works for representable notes. Live evaluation and general-purpose third-party language plug-ins remain outside this build.
