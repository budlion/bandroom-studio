# Studio integration verification · 18 December 2026

[Reproduction cases](Verification.md) · [Integration PR and final results](https://github.com/budlion/bandroom-studio/pull/8) · [Engineering report in Chinese](pdf/Bandroom-Engineering-Review-2026-12-18.pdf)

## Reproducible baseline

The local gate compared [67ecec8](https://github.com/budlion/bandroom-studio/tree/67ecec8) to Preview 3 [62a23cc](https://github.com/budlion/bandroom-studio/tree/62a23cc). Source hashes and executable flags matched all 254 tracked files. The host was a Mac mini M4 with macOS 27.3, Xcode 27.2 and qpdf. The complete local run took 628 seconds, including file access. Use these results for comparisons on a similar host. See the PR for subsequent revisions.

| Area | Observed result |
| --- | --- |
| Repository and documentation | 220 local links, three PDFs, target membership, change-path rules and bundle checker self-tests passed. |
| Apple builds | Release for Mac and the generic iOS Simulator compiled. Unsigned universal Mac and arm64 Simulator packages passed slice, resource, ZIP and checksum checks. |
| CLI | 96 tracks and 8,640 notes rendered to 16.72 seconds of audio in 1.15 seconds in audio-only mode. All 56 invalid cases were rejected. One of six concurrent writers succeeded at a shared destination. |
| Exchange and playback | 13 tracks, 57 bars and 1,249 notes survived MIDI and MusicXML reimport. All 16 repeated Studio WAV hashes matched. Forty additional Canon playbacks rendered offline in 40.77 seconds, with matching hashes and 70.58 MiB peak RSS. |
| Editor | 41 CLI invocations covered the pattern subset and malformed inputs. The native checks exercised marked text, selection, undo, redo, theme changes and a 3/4 preview crossing bars. Canon imported as 56 notes. Both source and generated events matched the independent reference engine. |
| Recovery and AI Arrange | Held notes, stop, draft recovery, invalid drafts, failed writes, frozen stem names, ambiguous instructions, authorization, audible differences, stale edits and single-step undo passed. |
| Layout | 381 Studio and appearance assertions passed across nine palettes. At 390 × 424 points, the two-row piano used approximately 195 points, or 277 in Focus. |
| Delivery | Staging checked 223 links and rewrote 69 source references in the original kit. The extracted Skill rendered audio and reproduced the imported Canon bytes. Later guides and the engineering supplement add links. |

## Failures and corrective work

- An early skin check sampled sparse individual channels. It misclassified the mint and sky focused piano despite visibly different controls. The updated check uses a denser grid for narrow layouts, counts changed pixels and still requires more than 4.5 percent to differ. The complete palette suite passed on retest.
- An early local run read a script while the diagnostics runner was being copied. The shell stopped. A frozen, hash-checked candidate was used for the complete gate above.
- The [first hosted build](https://github.com/budlion/bandroom-studio/actions/runs/50287806621) on Xcode 26.6 timed out during type inference for a bilingual SwiftUI label. [fdc5165](https://github.com/budlion/bandroom-studio/commit/fdc5165321b80c1147331d7916c4b1033b954cc8) computes the text before constructing the view. Local Release builds passed again.
- A full editor panel inspection found a singular English label rendered as plural. The follow-up includes native panel fixtures at 390 and 718 points, a one-cycle label check, selection checks and captured images. Verify the latest run for this correction.

## Checks still needing a person

The host has no installed iOS simulator runtime. Touch and rotation, physical device latency, VoiceOver navigation, live USB reconnection and the on-device language model remain unverified. Native Mac frame inspection is not a user study. The optional reference engine check covers note data only. No signing, notarization or public release was performed.

For each new revision, retain the SHA, gate report, fixture and toolchain versions, failed attempts, corrective reruns and a list of untested equipment. Attribute a result only to the revision that produced it.

## Screen-size follow-up on the 3a1f5cc baseline

Xcode 27.2, macOS 27.3, Apple M4. The focused native size run passed on 18 December. Five geometries covered portrait, two short landscapes and 21∶9 and 32∶9. Thirteen frames covered Studio, the editor, piano, guitar, violin and the pedal board. Each of three rigs at each size passed bounds and focus checks. The Studio model kept the same revision, cursor and selection. The Strudel fixtures covered portrait, landscape, a wide window and both languages. Early renders exposed a squeezed counter and a violin title clipped by a scrolling keyboard. Corrected frames show the complete counter and a stationary title. The note toolbar still scrolls on compact screens. Device rotation, touch, assistive technology and latency remain open. See the separate gate report for the integrated commit and build status.
