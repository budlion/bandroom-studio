# Contributing to Bandroom Studio

## Reproduce an issue

Tell us which platform, OS version and build you used. Include the smallest set of steps that reproduces the problem, what you expected and what happened. For audio issues, mention the sample rate, affected track and whether you hear the problem during playback, in the exported mix or both.

A short script or a few bars of MIDI often make a useful test case. Project files can embed recordings and samples. Remove private audio and local paths before sharing a project or log.

## Build and test

Use a Mac with full Xcode selected for command-line builds and Python 3 available. Open [Bandroom.xcodeproj](Bandroom.xcodeproj) and choose **Bandroom** for macOS 14+ or **BandroomMobile** for iOS 17+. Both targets share [Sources](Sources) and [Art](Art).

Run the macOS checks from the repository root.

```sh
./scripts/verify.sh
```

The script builds the Release app, then exercises its CLI with 96 tracks, concurrent exports, malformed inputs and repeat renders. It also checks simulated audio and MIDI input, score exchange, notation and offline rendering. Build products, settings and exports live in a temporary directory that the script removes on exit.

To match [CI](.github/workflows/ci.yml), install the iOS Simulator platform in Xcode and use the following command.

```sh
./scripts/verify.sh --with-ios
```

This adds a Release build for a generic iOS Simulator. Both commands work without a signing identity, microphone or MIDI device. The simulator check compiles the app without launching it.

For a faster feedback cycle, run an individual check.

| Command | Coverage |
| --- | --- |
| `./Tests/check-modules.sh` | Synthetic input, MIDI, MusicXML and printable scores |
| `./Tests/render3.sh` | Offline mixing, sample playback, effects and WAV formats |
| `./Tests/studio3.sh` | Studio edits, undo, scripting and session recovery on a Mac desktop |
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
