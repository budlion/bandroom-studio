# Contributing to Bandroom Studio

## Reproduce an issue

Tell us which platform, OS version and build you used. Include the smallest set of steps that reproduces the problem, what you expected and what happened. For audio issues, mention the sample rate, affected track and whether you hear the problem during playback, in the exported mix or both.

A short script or a few bars of MIDI often make a useful test case. Project files can embed recordings and samples. Remove private audio and local paths before sharing a project or log.

## Before merging

Read [the test cases](docs/Verification.md). From a clean candidate branch run `./scripts/merge-gate.sh "$(git merge-base HEAD origin/main)"`. Attach the report for the exact candidate. Preserve a summary of failures, their fixes and any manual checks still pending. The editor suite is available separately with `./Tests/editor.sh`. The Strudel reference comparison is optional and runs outside the app build.

## Build and test

Use an Apple silicon Mac, a native arm64 terminal, full Xcode selected for command-line builds and Python 3. Run `bash Tests/native-mac.sh` to check your environment. Keep Swift warnings clean on both targets. Run `Tests/current-api.sh --with-ios` to check for deprecated APIs against the installed SDKs. Regenerate the checked-in Xcode project after changing `project.yml` and include `Config/MacInfo.plist` when staging a build. Open [Bandroom.xcodeproj](Bandroom.xcodeproj) and choose **Bandroom** for macOS 14+ or **BandroomMobile** for iOS 17+. Both targets share [Sources](Sources) and [Art](Art).

Run the macOS checks from the repository root.

```sh
./scripts/verify.sh
```

The script builds the Release app, then exercises its CLI with 96 tracks, concurrent exports, malformed inputs and repeat renders. It also checks simulated audio and MIDI input, score exchange, notation and offline rendering. Build products, settings and exports live in a temporary directory that the script removes on exit.

To match [CI](.github/workflows/ci.yml), install the iOS Simulator platform in Xcode and use the following command.

```sh
./scripts/verify.sh --with-ios
```

This adds a Release build for a generic iOS Simulator. Both commands work without a signing identity, microphone or MIDI device. The generic simulator check compiles the app without launching it. To exercise an installed iPhone runtime, run `Tests/ios-smoke.sh /path/to/new/results` with XcodeGen or select the simulator option on a manual Actions run.

For a faster feedback cycle, run an individual check.

| Command | Coverage |
| --- | --- |
| `./Tests/check-modules.sh` | Synthetic input, MIDI, MusicXML and printable scores |
| `./Tests/render3.sh` | Offline mixing, sample playback, effects and WAV formats |
| `./Tests/studio3.sh` | Studio edits, undo, scripting and session recovery on a Mac desktop |
| `./Tests/recovery.sh` | Performance instruments, held notes, recovery, save errors and a stem export with a changing selection |
| `./Tests/ideas3.sh` | Proposal permissions over a private test socket, stale edits, audition, undo, recovery, loops, keyboard hit targets and graph geometry |
| `./Tests/idea-bench.sh --output /tmp/bandroom-auditions --iterations 5` | Optional Jade Steps rule-planning and four-way render benchmark with measured raw and matched WAVs |

When changing target settings or adding source files, update [project.yml](project.yml) as needed, run `xcodegen generate` and include the regenerated project in the same pull request. Ordinary builds use the checked-in project.

## Check presentation changes

Run `python3 -I scripts/check-repository.py` from the checkout to validate links, scripts, samples and documentation. With qpdf installed it also checks PDF syntax. The Actions runner includes qpdf.

Optional hardware diagnostics use exact device names from `"$BR" studio --devices`. Run `./Tests/check-modules.sh --hardware` to enumerate ports. Add `--probe-midi "PORT NAME"` to open and disconnect a specific MIDI source with monitoring and recording disabled. Use `--probe-output "DEVICE NAME"` to check the output of a stopped engine. The output check has an eight-second timeout. Neither check can establish latency or confirm audible playback. Keep the default CI job independent of connected hardware.

Run `./Tests/studio3.sh --themes` on a Mac desktop to switch languages and cycle each desk through all nine palettes, including a compact layout. The test compares rendered pixels, restores the original palette and checks the score, cursor, selected track and undo history. To keep screenshots for inspection, set `DEST` to an empty temporary directory and add `--preview`. The hosted checks use simulated inputs and do not cover physical device latency.

See [release builds and drafts](docs/RELEASING.md) for downloadable artifacts and tag handling.

## Open a pull request

- Target `main`. Describe the user-visible change, link any related issue and list the checks you ran.
- Add a regression test for a bug fix. For UI changes, include a screenshot at the affected window or device size.
- Keep builds, local sessions and personal Xcode settings out of the patch.
- Contribute source under the [Apache License, Version 2.0](LICENSE). For new samples, artwork or third-party code, include the source, license and required credits alongside the files.

## Keep changes and documentation together

Read the [engineering review](docs/Engineering-Review.md) for the two session models, storage limits, test boundaries and release priorities. Compare a committed branch to its local merge base before opening a pull request. These scripts require only Python 3 and Git.

```sh
python3 -I scripts/check-docs.py --base "$(git merge-base HEAD origin/main)"
python3 -I scripts/check-docs.py --self-test
python3 -I scripts/check-bundle.py --self-test
bash Tests/offline-kit.sh
```

| Change | Include in the same comparison |
| --- | --- |
| App source or scripting behavior | Update [English](docs/Studio-Guide.md) and [Chinese](docs/Getting-Started.zh-CN.md) guides, [release notes](RELEASE_NOTES.md) and a regression check in Tests. |
| CLI, live control, scripting engine or agent launcher | Also update the [agent skill](bandroom-studio/SKILL.md) and the affected [protocol reference](bandroom-studio/references). Show one valid command and its failure behavior. |
| Build verification, packaging or CI | Update this file or the [release process](docs/RELEASING.md). |
| Documentation only | Review the links and translations. No app test is required by the path check. |

The check compares committed paths through HEAD. A removed test or guide never counts as an update. On GitHub it reads the event base locally. With no event it uses the parent commit. A shallow history without a usable implicit base emits a warning. Passing an explicit base requires that commit to exist. The script never downloads history.

For an internal change where a rule is inapplicable, explain the reason in the pull request. A reviewer can reproduce a scoped exception with `--waive 'guides=Internal type rename with identical controls'`. Use one named rule per exception and record the result. An exception on a local run does not disable CI. Use `--help` for rule names. The script checks paths. Reviewers still verify the meaning, translation and test result.

After staging the documentation, examples, licenses and audio excerpts in a private folder outside the checkout, run `python3 -I scripts/check-bundle.py "$kit" --commit "$(git rev-parse HEAD)"` before zipping it. The check keeps local guide and image paths, converts source links to GitHub links at that commit and rejects missing local assets. It edits only the staged copy. See [release checks](docs/RELEASING.md) for the full packaging run.

## Extending lessons and arrangement tools

Keep lesson IDs stable. Add both languages, a musical goal, a hint, the listening cue and the route back to Studio in `LessonCatalog3`. Wire the actual control to the scratch desk in `LessonExercise3`. Add a failing example, a valid action and a fresh retry in `Tests/LearningCheck.swift`. Run `DEST="$work/learn" bash Tests/ideas3.sh --lessons` and inspect the images. Never require a real project or a live device to run a test.

An arrangement recipe is data. The host bounds note selection and turns the result into a proposal. When changing the format, update the [protocol](bandroom-studio/references/production.md), capability tests and the bundled example. Both targets must include the same resource. Run XcodeGen after adding files. Packaging copies the example from Art to Examples in the kit and exercises it with the extracted launcher. The [architecture review](docs/Architecture-Review-2026-12-19.md) records the boundaries and open work.

Read [Studio 3.2 command ownership](docs/Architecture-3.2.md) before adding tools. Include a refusal case, an inverse operation and a scoped redo test. A tool that only navigates needs a check that the score and history stay unchanged. Keep the project marketing version in major.minor form for CI.
