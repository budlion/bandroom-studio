# Studio 3.2 verification

19 December 2026 · [Architecture decision](https://github.com/budlion/bandroom-studio/issues/12) · [Regression procedure](Verification.md) · [Architecture supplement](pdf/Bandroom-Studio-Architecture-3.2.pdf)

## Candidate and scope

Base `79ef583`. Candidate `31cf871` includes the menu, history, project/session, Strudel provenance, blueprint and Mac scrollbar branches, plus the arm64 and SDK migrations. The header reads the installed app version. This run includes the [motion changes](Interaction-Motion.md), title colors and headphone rabbit icons. The follow-up commit adds evidence only. Host was an Apple Silicon Mac running macOS 27.3, Xcode 27.2 (27B52). Tests used isolated homes and generated fixtures. No user recordings were used.

| Case | Verification | Observed result |
| --- | --- | --- |
| NAV-32 | `Tests/workspace-switch.sh` on a logged-in Mac | 81 checks passed, including the live title bar on launch and across both desks. Blueprint display callbacks started on attachment and stopped offscreen. At 936 × 560 the native scroll control moved the clip to the last row, scrolling back updated the thumb, and a menu command closed the directory. All eight editor actions and three advanced destinations worked. |
| FOCUS-32 | Same Mac test with the actual app scene | 20 round trips between Strudel and Mixer retained text, project, revision and selection. Small windows expanded and restored. Both Edit menu clicks and keyboard equivalents restored the same track IDs. Stage → Studio → Notes entered the requested editor. |
| CONTEXT-32 | `Tests/ArchitectureCheck.swift` | Checked the 27 tools in 24 contexts, stale menu dispatch, disabled track actions, recording protection and simultaneous Live start requests. |
| HIST-32 | `Tests/CommandHistoryCheck.swift` and `Tests/StageHistoryCheck.swift` | Rejected edits retained the previous branch. Tested gestures, forty-step bounds, take and note identity, independent styles, no-op blueprint sessions, stale destinations, settings and expired permission responses. |
| STORE-32 | Project and draft suites | Injected archive failure retained unsaved work and the previous file. An edit during an asynchronous save prevented a late switch. Failed draft index writes left the history cursor in place. |
| PATTERN-32 | `Tests/LinkedPatternCheck.swift` and `Tests/StrudelDraftCheck.swift` | Source metadata protected a restored project with a different ordered track set. Unlinked and older drafts stayed readable. Edited notes and stale previews could not be silently overwritten. |
| ARCHIVE-32 | Extracted arm64 Mac app | All three SHA-256 checksums matched. The CLI reproduced the original Strudel file and the 24.82-second, stereo 24-bit 44.1 kHz Canon rehearsal byte for byte. |
| CANON-32 | Separate Mac window exercise on `688ef9d`, both interface languages | In a three-track Canon in D, open Advanced after scrolling, edit the first pipa F sharp 5 to A5, preview, wait for rendering, update, undo and redo. Preview preserved the revision. Only the pipa notes changed. Undo recovered the score exactly, redo retained all three track IDs. |
| NATIVE-32 | `Tests/native-mac.sh` | The build host and extracted Mac executable passed arm64 verification. An earlier dual-architecture executable failed as intended. A missing, false or string-valued native-execution key failed separately. |
| SDK-32 | `Tests/current-api.sh --with-ios` | The initial early-deprecation pass found 144 Mac and 115 simulator diagnostics across 149 distinct positions. The new check covers all shipping Swift sources at the current OS level. Both 27.2 SDKs passed with Swift warnings and supported early deprecations treated as errors. The deployment builds also treat Swift warnings as errors. |
| FILE-32 | `Tests/CapabilityCheck.py` and `Tests/ExportFileCheck.swift` | The CLI handled stdin, Unicode, spaces, a literal percent sequence, a hash and a trailing slash. Refused file collisions. Ten typed file cases passed content-type and byte checks, including empty Strudel and Unicode text. |
| PANEL-32 | Native Mac save panel with a test-only host | Cancel produced no file. The next panel opened in an empty temporary folder. Clicking Export produced exactly one JSON file. The bytes matched the input, including Chinese and an emoji. |
| MENU-32 | Direct Mac UI test on `9aac92e` | Opened All tools and expanded Advanced. The Studio menu opened the Strudel workspace. Return to arrangement restored the 13-track demo. With the search field focused and “mix” entered, Studio → Editors → Mixer closed the directory and opened the mixer. The obsolete version label seen in that run prompted the patch and repeat gate. |
| MOTION-32 | Direct Mac UI test on `3bc3ec9` | The Studio header read 3.2. On the 13-track demo, Blueprint went from 120% to 150%, reset to 100%, then fit at 120%. The inspector and file browser closed and reopened independently. The source stayed available. Returning from Strudel restored Mixer. Both history buttons remained disabled. |
| TITLE-32 | `Tests/studio3.sh --themes` | All nine themes retained the system window title. Exactly one visible label fit beside the controls across five layouts and repeated palette changes. The smallest calculated contrast of the title against the three primary backgrounds was 5.47 to 1. |
| ICON-32 | Catalog and icon tests | Three primary images plus the eight pairs of Dock and Home Screen icons decoded. Alternate files had distinct content. Inspected the simplified 16 and 32 px artwork, full purple icon and light variants. |
| MOBILE-32 | `Tests/ios-smoke.sh RESULTS --build-only` | App and UI tests compiled for the generic iOS Simulator. The local host lacked a runnable simulator. The separate [GitHub iPhone test](https://github.com/budlion/bandroom-studio/actions/runs/50452106731/job/155672594196) passed recording, rotation and recovery after backgrounding. |

## Mac title bar and Dock

An isolated app with the same SwiftUI scene and compiled icon catalog exercised all nine skins, light and dark Strudel, light and dark Stage, and the return to Candy Purple. AppKit can return a 1,024 px representation of a 512 px resource. The initial byte comparison failed on that difference in resolution. The corrected test compares the same size and color space. At 128 px in sRGB, every alternate Dock image differed from its source by less than one code value per channel on average. All eight were distinct. Switching back restored the initial purple pixels and kept the project intact.

A plain `NSWindow` test missed an opaque toolbar material applied later by the SwiftUI scene. In the first live captures only the text reflected the palette. A second launch with a saved theme could also restore the default title. The scene now sets a clear window toolbar background and removes the standard title item where available. The macOS 14 fallback hides the title after the toolbar update. The original window name remains available to the Window menu. The deployment check for macOS 14.0 verifies compilation. Older Mac runtime behavior still needs a device test.

## Corrections retained

- A synthetic uppercase key event could report a handled shortcut without invoking Redo. The test now uses the system key layout and separately clicks the named Edit items. Both paths assert document state.
- The first directory fix allowed scrolling, but the legacy gutter cut into the right-hand tile edges. A dedicated scroller beside the grid fixed the clipping. Verified both ends in the short native window. Repeated the full gate on the corrected candidate.
- One rehearsal attempted to apply while the audio comparison was still rendering. The editor blocked the action. Waiting for preview completion allowed the linked edit in both languages.
- A raw Data export prototype lost file-specific types. The shared typed Transferable keeps the advertised type and payload together. A synthetic save-button press could not submit the system panel. Clicking the actual Export button verified the file.
- Xcode 26 flagged an availability annotation on the private compatibility adapter. The annotation and the three replacement audio methods now use the same compiler boundary. Xcode 27 uses the new methods from system version 27. Earlier supported SDKs and systems keep the private compatibility path for playback, monitoring and recording.
- A simulator test initially polled for the Stop control and its hit target in two separate waits. The test now checks both together during the rolling playhead. The corrected [integration run](https://github.com/budlion/bandroom-studio/actions/runs/50444888623) passed iPhone rotation, stop and background recovery.
- The workspace test needs a foreground key window. Its runner now launches an isolated app bundle through Launch Services. The test uses the current activation API. It exercises real window commands without touching an existing library.

## Offline documentation

The [first main build](https://github.com/budlion/bandroom-studio/actions/runs/50454352079) failed because the verification index linked to this report after the candidate build and the archive omitted the new file. The repository link checker saw a valid path. The staged archive did not contain that path. The delivery change shares the same staging script between CI and packaging. The positive test compares this offline report with its source. The negative fixture removes the staged report and confirms that the checker identifies the missing target. Run `bash Tests/offline-kit.sh` on the exact documentation commit before merging.

## Merge checks

The local gate passed in 972 seconds on `31cf871`. The animation branch `3bc3ec9` passed in 1,043 seconds and the initial icon build `688ef9d` in 1,102 seconds. Earlier full runs passed on `9aac92e` (1,211 seconds) and `6d827c5` (1,046 seconds). The [GitHub integration run](https://github.com/budlion/bandroom-studio/actions/runs/50452106731) includes the iPhone Simulator lifecycle case. Versions of the test packages are `3.2.0-dev.1`. No release tag or signing step was used.

| Local check | Status | Seconds |
| --- | --- | ---: |
| repository | PASS | 0 |
| docs-self-test | PASS | 0 |
| docs-diff | PASS | 0 |
| bundle-self-test | PASS | 0 |
| verification | PASS | 693 |
| themes | PASS | 111 |
| package | PASS | 166 |

The render checks included a 96-track score with 8,640 notes, repeated mix hashes and 16 renders of one frozen project. The visual runs retained 63 layout and palette images and 40 editor and learning images outside Git. The archives, raw logs and stress results are in the local verification folder. Use the [reproduction steps](Verification.md) to repeat these checks on a new checkout.

## Interaction timing

Desktop comparison using the same macOS test scene, a 936 × 560 arrangement window, a 13-track project and 20 round trips per run. Both binaries used Swift optimization (`-O`). The test switches from the mixer to the full IDE and back, including automatic window expansion and restoration. Display link callback arrival times on the main thread are in milliseconds. Each row is a separate run.

| Trial | Version | Gaps | Median | p95 | p99 | Longest | Above 50 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | `6d827c5` | 1111 | 8.33 | 27.19 | 172.98 | 310.80 | 50 |
| 2 | `3bc3ec9` | 1255 | 8.33 | 22.30 | 126.55 | 141.70 | 44 |
| 3 | `3bc3ec9` | 1259 | 8.33 | 22.89 | 127.57 | 150.01 | 45 |
| 4 | `6d827c5` | 1123 | 8.33 | 24.88 | 160.16 | 232.39 | 51 |

The probe uses the same traversal as `Tests/WorkspaceSwitch.swift`. To reproduce, use `-O` in the runner, save the reference frame just after setting the 936 × 560 content size, and run the two checkouts in the order shown. For the older build omit the display-link attachment check, which uses the new graph view. That check is outside the measured loop. In the full native test it runs before the directory opens.

The two optimized runs on the motion branch reduced p99 from 160–173 ms to 127–128 ms. The mean of the two p99s fell from 166.57 ms to 127.06 ms, about 24%. Median gaps were unchanged. Both runs still had intervals over 50 ms. These four runs focus on the change from `6d827c5` to `3bc3ec9`. The final title and icon candidate passed 81 native window checks in a separate debug build during a concurrent full build. Those debug timings are excluded from the comparison.

One preliminary baseline run completed the timed loop but missed the window restoration assertion at the next 360 ms check. That failure is logged separately. A fresh sequence of four tests in the order shown above passed all 76 shared assertions each. Keep testing automatic expansion and exact restoration under load.

The first debug experiment increased p99 from 205.92 to 223.30 ms. A short profile showed repeated layout work under the opaque IDE. The revision keeps the covered arrangement at its original size, reuses the mixer for unchanged music and defers the window redraw to AppKit. Timing includes menu dispatch, keyboard handling and layout. The probe cannot measure actual frame presentation or audible latency. Pauses can still occur on window changes.

## Stability and limits

The final synthetic audio run recorded 0 late blocks out of 132,898. Correctness passed, along with 1,000 simulated edits, 161 tempo cases and 5,475 key checks. Earlier builds recorded five and three late blocks respectively out of 132,898. During a separate isolated run, two blocks exceeded the deadline in the maximum-load 256-frame case. Its p99 was 0.411 ms. The same workload at 512 frames had no late blocks, with p99 of 0.632 ms. These figures are specific to this host.

Physical iPad gestures, external MIDI, live monitoring on an audio interface, VoiceOver, high-load recording, older hardware and signed distribution remain separate checks. A camera test verifies 30, 60, 90 and 120 Hz sample times, interrupted zoom, skipped ticks and the reduced-motion endpoint. It does not establish a sustained hardware refresh rate. Undo applies to editable app state. External files, previous audio output and hardware actions are outside the history.
