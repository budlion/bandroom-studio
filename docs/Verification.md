# Verifying Bandroom Studio

Run the checks on an Apple silicon Mac with a logged-in desktop, full Xcode selected, the iOS Simulator platform and Python 3. Install qpdf to include PDF syntax checks. Without qpdf, the repository check only checks PDF headers. Use a clean checkout with the proposed changes committed and the base commit available locally. The documentation comparison reads the committed diff, while Xcode compiles files on disk.

[Studio 3.2 test report](Validation-Studio-3.2.md) · [Motion cases](Interaction-Motion.md) · [Dated integration report](Verification-2026-12-18.md) · [Engineering supplement](pdf/Bandroom-Engineering-Review-2026-12-18.pdf)

## Native build and API checks

Run `bash Tests/native-mac.sh` in an arm64 terminal. Run it again with the extracted Mac app path. It must reject a missing or false native requirement and any additional architecture. The verification builds treat Swift warnings as errors on macOS 14 and iOS 17 deployment targets. The standalone suites specify arm64 and macOS 14 explicitly. On Xcode 26 the audio bridge remains current for that SDK. On Xcode 27, test the new runtime path too. During the iPhone lifecycle test, check existence and hit testing together before and after rotating the recording controls. Only tests can inspect the full undo and redo stacks.

The merge gate also runs `bash Tests/current-api.sh --with-ios`. It type-checks all shipping sources against both installed SDK versions, treating warnings as failures and enabling soft deprecation diagnostics when supported. Type-check the artwork generator with `xcrun swiftc -typecheck -warnings-as-errors scripts/art.swift` without writing images. The CLI suite pipes scripts through stdin, checks output paths with spaces, Unicode, literal percent sequences and a hash, and refuses a file collision even with a trailing slash. Test scrolling on short windows, confirmation and cancellation in note editing, scene and reverb panels, and monitoring, playback and recording on a connected interface.

## History regression

Run `bash Tests/editor.sh` for score and stage history, settings, grouped gestures, validation, save/reopen, draft file errors and draft selection. The workspace harness starts a disposable app bundle through Launch Services so menu commands receive normal key-window focus. In a logged-in Mac session run `bash Tests/workspace-switch.sh` for the Edit menu, ⌘Z, ⇧⌘Z and restored track IDs. Run both Live suites to cover performance undo/redo and revision-checked production edits. Manually check touch controls, undo inside a graph, switching performance styles, text composition and closing a sheet before editing the parent project.

## Before merging

After adding the results of a verification run, repeat `bash Tests/offline-kit.sh` on the final documentation tree. It stages the exact files that ship, verifies the link to the report and checks that removing the report causes a failure. This runs on Linux and macOS.

Run from the repository root. Replace `origin/main` if the change targets another branch.

```sh
base=$(git merge-base HEAD origin/main)
BANDROOM_GATE_DIR="$TMPDIR" bash scripts/merge-gate.sh "$base"
```

Each run creates a fresh `bandroom-gate.*` directory in the chosen parent and prints its path. Choose a persistent folder outside the checkout for longer retention. Open `Report.md` for the commit, status, duration and log links. The first failed command stops the run and returns its exit status. The report, completed log files and available screenshots survive a failure. A missing stage has not run. Fix the first failure, rerun that check, then rerun the gate against the same base. For the standalone package command below, first create a private output parent using `work=$(mktemp -d)`.

| Stage | Check | Passing evidence |
| --- | --- | --- |
| Repository | `python3 -I scripts/check-repository.py` | Git file modes, local links, shell syntax, sample ranges and PDF checks pass. |
| Documentation rules | `python3 -I scripts/check-docs.py --self-test` | The fixtures catch missing guides, tests and agent references, and reject invalid exceptions. |
| Documentation diff | `python3 -I scripts/check-docs.py --base "$base"` | The committed diff includes the guides, release notes, tests and protocol or delivery updates required by the change. Read the actual wording in both guides. |
| Documentation bundle | `python3 -I scripts/check-bundle.py --self-test` | A missing local link fails, staged links resolve, and a second pass leaves the result unchanged. |
| Release verification | `bash scripts/verify.sh --with-ios` | macOS and generic iOS Simulator Release builds succeed and the checks below finish. |
| Appearance | `bash Tests/studio3.sh --themes` | The default is purple. Nine skins differ, restoring a skin restores its colors, and switching skins preserves the session. Compare the screenshots under `themes/`. |
| Packaging | `bash scripts/package.sh 3.2.0-dev.1 "$work/packages"` | Three archives and `SHA256SUMS` are present in a fresh directory. The package check verifies architecture, assets, archive integrity and an export via the extracted Skill. |

The gate builds unsigned artifacts locally. It creates no release or tag. The simulator build checks compilation. Launch the app separately for touch, layout and playback checks.

## Reproduce one regression

Use `bash scripts/verify.sh` for the macOS suite alone. It creates a disposable checkout with the scripted examples, keeps preferences and test builds isolated, and cleans up on exit. For the gate, `stress.json` contains CLI measurements. The `diagnostics/` folder receives the editor images, private test host logs and DSP report when available. For a standalone run, set `BANDROOM_REPORT` to a file path and `BANDROOM_DIAGNOSTICS` to a new directory path.

For individual CLI checks, point `binary` at the executable inside a built macOS app. Use a fresh output directory for each run.

```sh
work=$(mktemp -d "${TMPDIR:-/tmp}/bandroom-check.XXXXXXXX")
binary="/absolute/path/to/Bandroom.app/Contents/MacOS/Bandroom"
test -x "$binary"
```

| Run | What to check |
| --- | --- |
| `python3 -I Tests/StrudelCheck.py "$binary"` | The Canon example yields three tracks, 56 notes and eight bars at 96 BPM. The source round trip preserves bytes. The generated pattern preserves note events after an edit. Tempo conflicts, invalid options, unsupported syntax and out-of-bounds imports leave no output. |
| `python3 -I Tests/Stress3.py "$binary" "$work/stress.json"` | Read `passed`, `failures` and repeat hashes. Check the 96-track export, concurrent work, rejected inputs, MusicXML round trip and WAV formats. |
| `bash Tests/check-modules.sh` | Synthetic audio input and MIDI events, disconnects, score exchange and printable notation pass. |
| `bash Tests/render3.sh` | Offline mixing, effects, samples and WAV format checks pass. |
| `bash Tests/ideas3.sh` | Proposal permissions, selection bounds, audition, one-step undo, stale revisions, loop behavior and graph geometry pass. |
| `DEST="$work/editor" bash Tests/editor.sh` | Full editor panel in English and Chinese at 390 points, English at 718 points, cycle labels, caret position, contextual completion, selection, plain typing, undo and redo, IME composition and skin changes preserve text. Compare `Editor.png` and `EditorLight.png`. |
| `bash Tests/recovery.sh` | Audition leaves no empty track. Return and Stop save in-progress notes. Relaunch restores the latest draft. A bad draft falls back to the manual save. A failed write keeps the performance open. A stem export uses the track selected at export time. |
| `bash Tests/stress.sh` | Check `correctness`, block timing, peak RSS and the 64-voice effects cases. Compare the same machine, OS, buffer sizes and background load between runs. Timing counts are diagnostics. |

### Screen sizes and control reach

Run `DEST="$(mktemp -d)" bash Tests/studio3.sh --sizes` for the focused check, or set DEST to a fresh folder you can inspect. The same cases run under `--themes`. Inspect Tall, Side, Landscape, Cinema and Ultra images at 390 × 844, 667 × 375, 844 × 390, 2520 × 1080 and 3200 × 900 points. Test both English and Chinese tool labels in the Strudel panel with the editor check. Keep the phone transport visible and check that the selected note, playhead and score survive a resize. Switch between single and split mixer. Test 12 pedals, focus, 88 keys, large mode, a 24-fret guitar and eleven distinct drum targets.

These snapshots use macOS hosting views. On iOS rotate during recording, hold two keys across a resize, reopen the pedal sheet and check the safe areas, VoiceOver focus and note release. Repeat with a connected interface before device sign-off.

### Live control and render stability

Run the following pairs in order. Each client needs its own compiled host and fixtures under the same `DEST`. The test hosts use temporary private sockets. Leave the app's local agent setting alone.

```sh
DEST="$work/stage" bash Tests/run.sh --callback
DEST="$work/stage" BANDROOM_BIN="$binary" bash Tests/live.sh
DEST="$work/studio" bash Tests/studio3.sh
DEST="$work/studio" BANDROOM_BIN="$binary" bash Tests/live3.sh
"$binary" --cli studio --from demo --only project --out "$work/fixture"
DEST="$work/loop" bash Tests/loop3.sh "$work/fixture/project.json"
```

- The performance suite checks keyboard coverage, pitch detection, WAV and MIDI export, scripting, pedal routing and stereo transitions. Both offline audio callbacks should render finite samples.
- The performance client exercises transport, track selection, looping and undo. Invalid commands and access to voice recordings must fail.
- The Studio suite checks tempo and bar edits, navigation, MIDI, practice, WAV tails and undo. Its client tests redacted media, preview without mutation, transaction rollback and stale edits.
- The loop check renders one frozen project 16 times at 48 kHz and 24 bits. Every WAV must have the same SHA-256 within the run. Inspect per-round time and memory after release for a sustained upward trend.

For extended testing, `bash Tests/stress.sh --soak` repeats the Canon workflow 40 times. Use `bash Tests/idea-bench.sh --output "$work/auditions" --iterations 5` to compare raw and loudness-matched proposal audio. On a Mac with Apple's Audio Units, run `bash Tests/render3.sh --apple-au` for the additional instrument and delay checks.

## Manual checks

Use a copy of a demo project. Record the commit, platform, window size, language and skin. Mark hardware checks as untested when the device is unavailable.

| Area | Steps and expected behavior |
| --- | --- |
| Compact Studio | Inspect the 390 × 825 Compact screenshot, then use a narrow window or phone. Switch between English and Chinese. Find Instruments, AI Arrange, Blueprint, Undo and the More menu. Open every editor from the tool row. No action should require guessing that a clipped row scrolls. |
| Timeline | Open the 57-bar demo. Click the bar number, enter 49 and confirm. The playhead should land on bar 49. Try 0 and 58, then zoom and fit the song. Invalid input must stay disabled. Labels should remain separate at either edge. |
| Piano | Open Instruments, select piano and use two rows. Compare SplitKeys and FocusedKeys at 390 × 424. Focus should give the keys more space. Change octave, toggle hints, hold a chord, then release all notes. Restore Controls and record. Stop and return must remain reachable while recording. |
| Recovery | Save a performance. Record a new note and return while holding it. Reopen the app. Confirm the take can be recovered, the prior manual save remains intact and the production score is unchanged. Save again and verify the new version after relaunch. |
| Blueprint | Fit a long pedal chain, tap a node to zoom and resize or rotate the workspace. Check that the same node stays centered. Drag it, undo the first drag and redo. Patch across the viewport, then try a feedback loop. Confirm the valid cable survives and the cycle is rejected. |
| Strudel | Open `Examples/Canon.strudel` as a project. Open Advanced → Strudel workspace and load the same file at bar 1 for eight cycles. Select New tracks. Preview and listen to the three new tracks. Edit a pitch. Listen and Add tracks must stay disabled until you preview again. Add the tracks once, undo once and compare the originals. Edit a project note, then export the last imported source and current project notes separately. Only the notes export should reflect that edit. |
| IDE-01 | In a logged-in Mac session with room to expand a 710 × 515 window, run `bash Tests/workspace-switch.sh`. It uses a temporary home. For manual testing, select Mixer and enter Strudel through Advanced. Insert a comment and select a word. Alternate Arrange and Strudel 20 times. Compare source, selection, scroll position, selected track, mixer, score and revision. No playback or track insertion should occur. Repeat in iPad portrait and landscape with the keyboard open. |
| IDE-02 | Open a second draft and type an unfinished expression. Reopen the project and export the unfinished draft. Confirm it does not appear in project JSON. Switch projects and back. Verify separate files and bar placement. |
| IDE-03 | Commit a two-layer pattern. Change one pitch, preview and update. Verify the same track IDs, undo once and compare source. Edit a note by hand and try to update again. A conflict must preserve the edit. Choosing New tracks should create a separate take. |
| Text editing | Open Strudel, type `no` and accept `note`. Try the drum and voice name suggestions. Add a Chinese comment with an IME, undo, redo and change the skin. The composition, caret and text should survive without duplicate characters or smart quotes. |
| AI Arrange | Select a few bars and a single track. Try an ambiguous request such as “do not soften”. Expect clarification. Choose an explicit action, inspect the changed notes and compare the original and candidate over the same range. Switch takes at one marker. A short comparison must leave acceptance disabled. Listen through before accepting. One undo should restore the source. |
| TITLE-32 | Run `bash Tests/studio3.sh --themes` and cycle all nine themes on the same window. Confirm one visible title next to the window controls, unchanged Window menu identity, a title contrast of at least 4.5 to 1 against each main surface and unchanged history. Check Studio, Stage and the Strudel header in a light and a dark theme. |
| ICON-32 | From the repository root run `xcrun swift scripts/art.swift --icons-only` in a disposable copy. Check both 16 and 512 px, the primary mobile icon and eight alternate pairs. The smaller rabbit omits the music note. In the installed Mac app switch away from Candy Purple and back. Finder keeps the primary icon. Check the optional Home Screen switch on a device separately. |
| MOTION-01 | On a logged-in Mac, note the current size of the Studio window. Open a 13-track project and select Mixer. Run the native switch case and record p50, p95, p99, longest callback gap and count above 50 ms. Compare on the same display with the same window size and build settings. An absent sample means timing is unavailable. |
| MOTION-02 | Zoom in on a pedal, reset to 100% and fit the graph. Interrupt a zoom by dragging, then select a port. Confirm that the wire stays attached. Switch Reduce Motion on during a zoom. Confirm the target is reached and that Done produces no history entry for camera-only movement. |
| MOTION-03 | Open the Strudel IDE from Mixer. Toggle both side panels independently at 1,380 × 900, then try them in a 390-point layout. Confirm the code, cursor and focused command are available after closing each drawer. Return to Mixer and check the selected channel and original window size. |
| FILE-32 | In a disposable folder, export a project with a Chinese title and an emoji. Cancel first and check that the folder remains empty. Export again and check the file name, type and exact bytes. Run `bash Tests/editor.sh` to check all ten typed cases. |
| Mixer and exports | Mute and solo adjacent tracks on the touch screen. Confirm only the intended control changes. Start a stem export, change selection and verify the filename and audio against the initial track. Compare a dry ending with a reverb tail enabled. |
| Accessibility | Enable VoiceOver. Navigate the toolbar, piano, recording controls and blueprint ports. Confirm the spoken names, selected states and focus order. With Reduce Motion enabled, verify that zoom and palette changes finish without leaving controls blocked. |
| Hardware | With monitoring off and playback stopped, run `bash Tests/check-modules.sh --hardware`. Use exact names with `--probe-midi "PORT NAME"` or `--probe-output "DEVICE NAME"`. In the app, select the interface and keyboard, play varied velocities and sustain, then unplug the keyboard. Check for stuck notes and test reconnection. Audibly verify the intended output at low volume. |

A successful device probe checks connection or routing only. Record the actual sample rate, channel pair, audible glitches and any measured round-trip latency separately. Review logs and screenshots for personal information before sharing them.

## 3.0.0 cases

See [validation and follow-up measurements](Validation-3.0.0.md). The full offline run includes [the agent surface check](../Tests/CapabilityCheck.py). Require complete coverage of the declared commands, explicit rejection of out-of-scope requests and equal-length audio for each alternative. For a performance insert, try a stale revision, undo, redo, a tempo change and a recording near the final bar.

Run `Tests/ios-smoke.sh /path/to/empty-results` on a Mac with XcodeGen and an installed iPhone Simulator runtime. It creates and removes a dedicated simulator. Check the three screenshots in the result bundle, including the landscape recording controls. With the SDK only, add `--build-only` to check compilation without launching. VoiceOver speech, physical contact and real audio require separate checks.

## Guided Studio regression cases

`bash Tests/ideas3.sh --lessons` runs the lesson and recipe tests and writes the learning views to DEST. The merge gate preserves these as `diagnostics/Learn-*.png`. Open the images after a run. Tests check model transitions. They cannot guarantee that someone heard a note.

| Case | Steps and expected result |
| --- | --- |
| LEARN-01 | Leave unsaved music open. Enter Learn from the book and from Project. Play through beat four, open a hint, restart, finish and close. Reopen. Progress survives, the scratch score resets and the original project and undo remain unchanged. |
| LEARN-02 | Try both tracks soloed, a note in bar two, panning left, or changing just the pedal output. These do not satisfy the matching goals. Retry with the hinted action. Switch between Original and Play. Check that only one plays. |
| LEARN-03 | Open Strudel, Record and Compare rigs within separate lessons. Close or accept each child panel. Return to the same exercise. Switch language, change skin, use large text, rotate the phone and test VoiceOver. |
| EXT-01 | Install the example twice. Reject the second copy. Disable it and reopen. Re-enable, generate a candidate, interrupt listening, listen fully, keep, remove the recipe and undo once. No recipe is needed to reopen accepted notes. |
| MIX-01 | Test a four-bar take with count-in, an early stop, MIDI sustain and disconnection. Compare two rigs on a guitar, then on audio. Verify the surrounding scenes. Test the three Strudel modes, change source and check stale previews. |

## Studio navigation and tips

Run `bash Tests/editor.sh` on a logged-in Mac. The merge gate saves the directory and preference images under diagnostics. Use `bash Tests/ios-smoke.sh "$work/ipad" --ipad` with an installed iOS runtime to run the touch suite on a disposable iPad. Each run needs a fresh results directory. `--build-only` only compiles the app and tests.

| Case | Action and expected result |
| --- | --- |
| NAV-01 | In Studio, press ⌘K, then use the four squares. Both open All tools. While a sheet or the pedal graph is open, the Studio commands must be unavailable. Return to the performance desk and verify its piano shortcuts. |
| NAV-02 | Open All tools in both languages. Search for Strudel, MIDI or reverb. Clear the query. Scroll to the last row and use the sticky Advanced button to open three destinations. Select Essentials to return. Repeat while triggering the Mac Mixer command during search. Open a disabled comparison by first selecting a guitar track. |
| NAV-03 | Fold the editor, select Mixer from the directory, then reopen the directory and select Learn. Each selection must reveal the right editor or sheet, without changing the score, undo history or cursor. |
| NAV-04 | Inspect Notes, Mixer and Space tips, turn tips off, relaunch and restore them in Settings. Compare the WAV rate in Settings with Master. Cancel without changing an output. |
| NAV-05 | On iPad, rotate while searching. Repeat with a narrow Split View and an external keyboard. Check dismissal and Settings with touch alone. At large text sizes check scrolling, VoiceOver labels and clearance above the keyboard. |

## Studio 3.2 integration

`Tests/ArchitectureCheck.swift` is part of the editor suite. It checks every directory command against 24 contexts, stale menu dispatch, capacity limits, stage handoff, failed validation during gestures and competing Live transports. The history suite injects storage failures and delayed writes. The graph suite tests net-zero edits and stale destinations. The linked pattern suite checks track identity after a restore. On a logged-in Mac also run the separate window test and inspect both menu clicks and keyboard result states. At 936 × 560 check that the rightmost tiles are fully visible, the scrollbar reaches Settings and scrolling back moves its thumb. The unsigned documentation kit contains the [architecture review](Architecture-3.2.md).
