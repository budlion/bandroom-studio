# Studio navigation verification

19 December 2026 · macOS 27.3 arm64 · Xcode 27.2

Tested `94302ad` against `98cf4e2`. Reproduce with `BANDROOM_GATE_VERSION=3.1.0-dev.2 bash scripts/merge-gate.sh 98cf4e2`. See [verification cases](Verification.md).

| Area | Results |
| --- | --- |
| Merge gate | All seven stages passed in 943 seconds. Verification took 647 seconds, themes 112 and packaging 183. The three unsigned preview archives passed integrity and checksum checks. |
| Directory | [Editor checks](../Tests/EditorCheck.swift) exercise group membership, search, translated titles, collapsed advanced commands, tool tips and renderings at 365, 640 and 720 points. The 640-point Chinese preview opens with practice, editing and sound sections. |
| Navigation | An isolated SwiftUI host at 1024 points opened All Tools, selected Mixer and reopened the directory to enter Learn. The score remained identical. In the running Mac app nine menu checks passed, including Command-K, modal disable and restore, mixer selection, settings and unchanged music. Refresh the native menu before reading enabled state. |
| Render stress | The 96-track project with 8,640 notes rendered 16.72 seconds in 1.58 seconds. The audio-only run took 1.52 seconds. These timings are local observations. |
| Tablet | The [touch and rotation cases](../Tests/Mobile/StageLifecycle.swift) compiled with the iOS Simulator SDK. The simulator runtime was unavailable. Rotation, software keyboard and touch execution remain device checks. |

The gate builds macOS universal and arm64 iOS Simulator packages. It does not verify signing, notarization, physical audio interfaces or listening quality.
