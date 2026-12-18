# Bandroom Studio

**English** · [Simplified Chinese guide](docs/Getting-Started.zh-CN.md) · [Contributing](CONTRIBUTING.md) · [Apache 2.0](LICENSE) · [![Build and test](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml)

Arrange a string section, put two electric guitars through different pedal chains, or score a dialogue between erhu and guzheng. Bandroom Studio is a local-first SwiftUI music workstation for macOS, iPhone and iPad. The Mac command line renders the same project files as the production desk.

![The production desk showing the thirteen-track Jiangyue arrangement and the mixer](docs/images/Mixer.png)

**Version 3.0** · macOS 14+ · iOS and iPadOS 17+ · SwiftUI, AVFoundation, CoreMIDI, Accelerate and JavaScriptCore

Both desks support English and Simplified Chinese. Use **ZH** or **EN** in the header to switch at any time. The project is an independent implementation and has no affiliation with the publisher of the original handbook.

## Documentation

[Download public preview 2](https://github.com/budlion/bandroom-studio/releases/tag/v3.0.0-preview.2) · [Preview release notes](RELEASE_NOTES.md) · [Development roadmap](https://github.com/budlion/bandroom-studio/issues/1)

**Development branch.** The new instrument controls, resizable graph, practice and AI Arrange described below require a build of this branch. The public preview and its PDF manuals predate these changes.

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

## Play and arrange on this branch

Choose **Play instruments** at the top right or under **Tone & FX**. You land on the instrument itself. Use **Library** to change instruments, **Studio** to return and the diagonal arrows to show the timeline. The performance desk has its own song. If the production instrument is already in that song it is selected automatically.

- **Piano** → **Double** opens [two rows of large keys](docs/images/LargeKeys.png). The middle pitch is shared by both rows. Use the octave arrows to move across all 88 notes. **Smaller** shows four octaves, and **Larger** returns to two. The size of each layout is remembered separately.
- **Piano** → **Practice** plays a three- to five-note phrase. Answer by pitch, ask for a hint, try it an octave higher or change the ending. Listen to both endings or export the answer as MIDI. Practice stays in memory. The lesson ignores timing and demo playback.
- **Blueprint** fills the window on both desks. Drag the grid to pan. Use **Fit all**, the zoom controls or the Mac full-screen button. [Select a cable](docs/images/GraphWorkspace.png) to mute it or set its gain from −60 to +12 dB. A muted cable still counts toward the parallel mix divisor.
- **Notes → Bar edits** previews multi-track quantization, repeats and key changes. Repeats require equal beat lengths and copy whole notes with new IDs. Audio, automation and crossing sustains stay put. MIDI and MusicXML preserve major/minor declarations at barlines.
- **Loop** repeats a bar range from the cached mix, with a hard cut and no overlapping tails. Edits clear the loop. Exports keep the entire song. **Versions** shows project and backup sizes.

### Audition a phrase with AI Arrange

1. Open **Project → Demos → Jade Steps**. Choose [AI Arrange](docs/images/Arrange.png), then **Zheng & erhu · 49–52**. Unchecked tracks and notes crossing the selection are locked.
2. Choose **More space** and press **Prepare alternatives**. A thins the guzheng. B moves the erhu into gaps in the flute line. The combined take has its own render because the parts share effects. Conflicting changes cannot be combined.
3. Inspect the note changes, loudness and true peak. Listen to the original and the takes. Monitoring only attenuates. WAV exports retain the measured levels. Finish playback or confirm listening to that exact WAV externally before **Keep this take**. One undo restores the source. **Discard all** leaves the project untouched.

Local rules work offline. Optional requests can select space, call and response, a softer touch or a crescendo. On supported devices with an available Apple on-device model, opt in to classify the request text only. The app identifies the planner actually used. Unsupported answers fall back to local rules. Audio Units are excluded from proposal playback. Selections including listening context must fit within 90 seconds.

On Mac, **Invite a local agent** opens a separate five-minute, one-proposal session. Any process under your account can read the authorized note data while it is open. The session cannot run scripts, play, save or apply. Keep full local control off during this handoff. See the [proposal protocol](bandroom-studio/references/production.md) and [evaluation plan](https://github.com/budlion/bandroom-studio/issues/7).

## Connect an audio interface or MIDI keyboard

1. On Mac, choose **Master → Audio output** on the production desk. Select the interface or keep the system default. This changes the app's stereo output without rewriting the system default. On iPhone and iPad, audio output follows the system route.
2. For a guitar or line input, open **Record → Mic / interface**. Select the device, then **Separate mono** for individual tracks or **Stereo pair** for one linked track. On a MOTU M4, try IN 1 for guitar or IN 3–4 for a stereo line source. Extra channels labeled **Loopback** can carry sound from the computer. Check the driver's channel names before recording. Software monitoring sums to mono. The recorded stereo file keeps both channels.
3. For live keys, open **Play instruments → MIDI** on an instrument track. Select the keyboard's musical port and **All** or a channel, then **Connect**. For a five-pin cable, connect keyboard MIDI OUT to the interface MIDI IN and select the interface's MIDI source. A DAW control surface port may send different messages. Use **All notes off** to clear held voices. Reconnect explicitly after unplugging.
4. To edit a performance as notes, use **Record → MIDI keyboard** on the production desk. Choose an instrument track, source and channel, then connect, record, stop and select **Add to project**. The recorder supports velocity, CC64 sustain, CC11 expression and pitch bend. Each track has one sustain curve. Use separate passes for independent pedal parts.

On Mac, run `"$BR" studio --devices` for a read-only inventory of channel names, sample rates and MIDI sources. See [MOTU's M Series manual](https://cdn-data.motu.com/manuals/usb-c-audio/M_Series_User_Guide.pdf) and [Apple MIDI Studio](https://support.apple.com/guide/audio-midi-setup/ams1001/mac) for cabling and device discovery. Connection tests cover enumeration and port setup. See [preview limitations](RELEASE_NOTES.md#compatibility-and-limits) for hardware checks still pending.

## Pick a theme

The native Mac title bar follows the desk palette. Short transitions distinguish changes in selection and workspace. Turn on the system **Reduce Motion** setting for immediate changes. See the [interaction review and test plan](docs/Interaction-Motion.md).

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

On first launch, click the ruler to choose a start point and press **Space**. Use **Project → Demos** to reopen a demo. Choose **Export → Project JSON** to save an editable copy. To import a performance, return via **Studio** and select **Project → Copy current song from the performance desk**.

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

For remixing, run `"$BR" studio --from rock --only audio --remix --tail 3 --out exports/remix`. The `remix/` subdirectory includes aligned stereo 44.1 kHz float32 dry stems, shared A/B wet returns, a pre-master reference and a manifest. Sum the dry files and both returns at unity gain to compare with the reference. Do not include the reference or mastered mix in the sum. Use a new destination. The project and manifest can include private material.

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
