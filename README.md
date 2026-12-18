# Bandroom Studio

**English** · [Simplified Chinese guide](docs/Getting-Started.zh-CN.md) · [Contributing](CONTRIBUTING.md) · [Apache 2.0](LICENSE) · [![Build and test](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml)

Arrange a string section, put two electric guitars through different pedal chains, or score a dialogue between erhu and guzheng. Bandroom Studio is a local-first SwiftUI music workstation for macOS, iPhone and iPad. The Mac command line renders the same project files as the production desk.

![The production desk showing the thirteen-track Jiangyue arrangement and the mixer](docs/images/Mixer.png)

**Version 3.0** · macOS 14+ · iOS and iPadOS 17+ · SwiftUI, AVFoundation, CoreMIDI, Accelerate and JavaScriptCore

Both desks support English and Simplified Chinese. Use **ZH** or **EN** in the header to switch at any time. The project is an independent implementation and has no affiliation with the publisher of the original handbook.

## Documentation

[Preview release notes](RELEASE_NOTES.md) · [Development roadmap](https://github.com/budlion/bandroom-studio/issues/1)

[User guide in English](docs/pdf/Bandroom-Studio-Guide-en.pdf) · [User guide in Chinese](docs/pdf/Bandroom-Studio-Guide-zh-CN.pdf) · [Architecture report in Chinese](docs/pdf/Bandroom-Studio-Architecture-zh-CN.pdf)

Both PDF guides use the same page numbers. Start on page 3 to export your first mix, page 10 to route two guitars, page 12 to blend room and hall reverb, or page 17 to preview and apply agent edits. The architecture report covers project data, timing, signal flow, recovery and test coverage.

## Listen and explore

These 30-second excerpts were rendered locally with the included sounds. Both arrangements draw on Pachelbel's Canon in D.

| Arrangement | Listen | What to try |
| --- | --- | --- |
| **Jiangyue** | [Chamber and Chinese instruments](docs/audio/Jiangyue.mp3) | Open the built-in demo. Compare the scene changes on return A with the measured hall response on B. |
| **Twin Echoes** | [Rock ensemble](docs/audio/Twin.mp3) | Run [Twin.js](Examples/Twin.js) on the rock canon. Listen for the second guitar's high answer and its independent automation. |

Play with a computer keyboard or touch controls on the [performance desk](docs/images/Stage.png). Choose from ten keyboard voices including concert grand, bright grand and electric pianos, or try accordion, harmonica, pipa, erhu and guzheng. On the production desk you can layer several tracks of the same instrument, each with its own [pedal routing](docs/images/BlueprintEN.png) and [automation](docs/images/Automation.png).

Choose piano on the performance desk and enable [Key hints](docs/images/PianoHints.png) to see physical key labels. Use Z and X to change the computer keyboard octave. K and Q play the same note.

## Pick a theme

Use **Themes** or the palette button on either desk. Your theme and language stay on this device. Sharing a project leaves the recipient's preferences alone.

| [Candy Purple](docs/images/CandyPurple.png) | [Candy Pink](docs/images/CandyPink.png) |
| --- | --- |
| ![Purple piano with solfege labels](docs/images/CandyPurple.png) | ![Pink piano with the same scale labels](docs/images/CandyPink.png) |
| [Candy Blue](docs/images/CandyBlue.png) | [Candy Green](docs/images/CandyGreen.png) |
| ![Blue piano](docs/images/CandyBlue.png) | ![Green piano](docs/images/CandyGreen.png) |

The four Candy themes pair each white key with a fixed-do syllable and a color. Try playing **C, D, E** and following **Do, Re, Mi**. The other options are [Classic](docs/images/Mixer.png), [Moonlit Celadon](docs/images/Celadon.png), [Pink & White](docs/images/Rose.png), [Blue & White](docs/images/Sky.png) and [Green & White](docs/images/Mint.png).

## Build and run

Use a Mac with the full Xcode toolchain. The Xcode project, sample bank and scripts are checked in. A normal clone is enough. The largest file, `Art/Ensemble.dat`, is about 78 MiB.

```sh
git clone https://github.com/budlion/bandroom-studio.git
cd bandroom-studio
open Bandroom.xcodeproj
```

Select **Bandroom** for macOS or **BandroomMobile** for an iPhone or iPad simulator. For a physical device, select your signing team and a unique bundle identifier. XcodeGen is only needed when regenerating the project from [project.yml](project.yml).

On first launch, click the ruler to choose a start point and press **Space**. Use **Project → Demos** to reopen a demo. Choose **Export → Project JSON** to save an editable copy. To play the on-screen instruments, open **Stage**. Return via its project menu and select **Project → Copy current song from the performance desk** to import that performance into the production desk.

## Render a project from the terminal

Run these commands from the repository root on macOS. Each export requires a new destination. Omitting `--out` validates the project and prints a change summary without writing a mix.

```sh
xcodebuild -quiet -project Bandroom.xcodeproj -scheme Bandroom \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$PWD/build" CODE_SIGNING_ALLOWED=NO build

export BANDROOM_BIN="$PWD/build/Build/Products/Release/Bandroom.app/Contents/MacOS/Bandroom"
BR="$PWD/bandroom-studio/scripts/bandroom"
"$BR" studio --from demo
"$BR" studio --from demo --rate 48000 --bits 24 --out exports/jiangyue
"$BR" studio --from demo --only mix --tail 3 --out exports/listen
"$BR" studio --from canon --js Examples/Twin.js --stems 1,7 --out exports/twin
```

Open `mix.wav` to listen or load `project.json` to keep editing. The default export also includes a JSON report, MIDI, MusicXML and printable HTML scores. Track exports keep the channel and master processing, so summing them will not necessarily recreate the mix.

For a listening copy, `--only mix` creates just `mix.wav`. Use **Master → WAV tail** or `--tail` to let effects decay for up to 12 seconds after the final bar, within the 15-minute limit. With `--only audio` the folder also contains the editable project, including embedded media.

### Write your own part

To slow a four-bar phrase from 96 to 72 BPM, use **Meter & Tempo → Tempo ramp** or call `studio.tempoRamp(0, 4, 96, 72)`. It keeps the meters and markers in place.

Save this snippet as `phrase.js` and run `"$BR" studio --from blank --js phrase.js --out exports/phrase`. Track indices and bar numbers start at zero. One beat in the API always means a quarter note.

```js
score.title = "Two voices"
studio.bar(0, 72, 84, 4, 4)
studio.note(0, [50, 57, 66], 0, 3, 70)
const violin = studio.add("Violin", "Answer")
for (const [i, key] of [69, 71, 74].entries()) {
  studio.note(violin, key, 1 + i / 3, 1 / 3, 84, "legato")
}
studio.curve(violin, "expression", [[0, 0.45], [3, 1]], "smooth")
```

- [Two guitars and a piano](Examples/duet.js) uses two different pedal presets and a meter change.
- [Production scripting reference in Chinese](bandroom-studio/references/production.md) documents sample layers, wet sends, control points and revision checks. Run `"$BR" studio --help` for CLI options.
- [Agent skill](bandroom-studio/SKILL.md) includes examples and a launcher. Offline operation requires no socket. Live control is opt-in and limited to the same macOS user. Read `studioStatus`, preview with `studioPreview`, then submit the same edits and revision with `studioApply`.

## How the audio travels

![Two parallel guitar paths merging into a single reverb pedal](docs/images/BlueprintEN.png)

| Stage | Implementation |
| --- | --- |
| Project and timing | [Opus](Sources/Opus.swift) separates instrument selection from track identity. Tempo ramps, meter changes and fractional beats map to seconds through BeatClock3. |
| Sound and effects | [Render3](Sources/Render3.swift) combines internal voices or an AU instrument with audio regions. Each channel has a [pedal graph](Sources/Routing.swift), EQ and an optional AU effect. |
| Mix and master | Seven automation lanes, a sidechain detector and two reverb returns feed [Master3](Sources/Master3.swift). The internal rate is 44.1 kHz. WAV output supports 44.1, 48 and 96 kHz, with 16-bit or 24-bit PCM and 32-bit float. |
| Capture and exchange | [Devices3](Sources/Devices3.swift) handles MIDI and audio input. [Exchange3](Sources/Exchange3.swift) handles SMF 0/1 with PPQ timing and uncompressed score-partwise MusicXML. |
| Storage and automation | [Desk3](Sources/Desk3.swift) manages revisions, undo and recovery. [Bridge3](Sources/Bridge3.swift) applies bounded data edits to the open session. |

## Scope and verification

The production desk renders before playback and caches the result. Editing invalidates that cache. The performance desk handles live playing in its own session. Projects can contain up to 96 tracks, 512 bars, 100,000 notes and 15 minutes of material, subject to memory and the 180 MiB media budget.

Run `./scripts/verify.sh --with-ios` for the [CI checks](.github/workflows/ci.yml), including macOS and simulator builds, a 96-track export, malformed input tests, score round trips and DSP tests. See [CONTRIBUTING.md](CONTRIBUTING.md) for individual checks.

**Device status.** Offline rendering is tested. Default and built-in audio output timed out on the development Mac, including a separate test with the system player. Physical recording, keyboard latency, third-party Audio Units and iOS device playback still need hardware validation. The built-in samples use one recorded velocity layer per root note.

**Privacy.** Project JSON embeds source recordings, including audio outside visible cuts. Inspect projects before sharing. Review scripts and Audio Units before loading them. The JavaScript loop guard is cooperative.

## Continuous delivery

Open [Actions](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml) and select a successful main-branch run. Its artifacts include a stress report, an unsigned universal Mac build, an arm64 iOS Simulator build and a documentation bundle with the agent skill. See the [release guide](docs/RELEASING.md) for checksum verification and the version-tag workflow. The simulator package cannot run on a physical iPhone.

## Licensing

The original code, documentation and artwork are licensed under the [Apache License, Version 2.0](LICENSE). Section 3 covers the patent grant. See [NOTICE](NOTICE) for attribution. See [third-party notices](THIRD_PARTY_NOTICES.md) for the FluidR3-derived bank, the recorded instruments, the Detmold impulse response, abcjs, sprintf and Acorn. Preserve their credits when redistributing the assets. The reference handbook and its extracted artwork are excluded.
