# Bandroom Studio guide

[Home](../README.md) · [Simplified Chinese](Getting-Started.zh-CN.md) · [Release notes](../RELEASE_NOTES.md) · [Development roadmap](https://github.com/budlion/bandroom-studio/issues/1)

Press **Space** to play or stop a project on the Mac. Use **ZH** or **EN** in the header to change languages. The production desk and the performance desk keep separate projects.

[Play and arrange](#play-and-arrange) · [Audio and MIDI](#connect-an-audio-interface-or-midi-keyboard) · [Themes](#pick-a-theme) · [Terminal](#render-a-project-from-the-terminal) · [Audio engine](#how-the-audio-travels)

[User guide in English](pdf/Bandroom-Studio-Guide-en.pdf) · [User guide in Chinese](pdf/Bandroom-Studio-Guide-zh-CN.pdf) · [Architecture report in Chinese](pdf/Bandroom-Studio-Architecture-zh-CN.pdf)

Both PDF guides use the same page numbers. Start on page 3 to export your first mix, page 10 to route two guitars, page 12 to blend room and hall reverb, or page 17 to preview and apply agent edits. The architecture report covers project data, timing, signal flow, recovery and test coverage.

This guide covers [3.0.0](../RELEASE_NOTES.md#version-300). The PDF guides show an earlier interface. For Strudel, recording recovery and landscape layouts, use this page.

## Listen and explore

These 30-second excerpts were rendered locally with the included sounds. Both arrangements draw on Pachelbel's Canon in D.

| Arrangement | Listen | What to try |
| --- | --- | --- |
| **Jiangyue** | [Chamber and Chinese instruments](audio/Jiangyue.mp3) | Open the built-in demo. Compare the scene changes on return A with the measured hall response on B. |
| **Twin Echoes** | [Rock ensemble](audio/Twin.mp3) | Run [Twin.js](../Examples/Twin.js) on the rock canon. Listen for the second guitar's high answer and its independent automation. |

Play with a computer keyboard or touch controls on the [performance desk](images/Stage.png). Choose from ten keyboard voices including concert grand, bright grand and electric pianos, or try accordion, harmonica, pipa, erhu and guzheng. On the production desk you can layer several tracks of the same instrument, each with its own [pedal routing](images/BlueprintEN.png) and [automation](images/Automation.png).

Choose piano on the performance desk and enable [Key hints](images/PianoHints.png) to see physical key labels. Use Z and X to change the computer keyboard octave. K and Q play the same note.

With very large text, the bar picker can show the number alone. Tap it to jump to another bar. Tap the status or info button beside the selected track to read the full meter values and messages.

## Record into an arrangement

1. Move the playhead to the entry point. Select **Play instruments**, record a phrase and stop. Return to **Studio**.
2. Choose **Insert take** at the bottom or **Project → Insert take on new tracks**. Choose **Cursor** or **Bar start**, then **Add tracks**. The original parts stay in place. One undo removes the insert and any extra bars. Play another take only after inserting the one you want. [Timing and recovery](Take-Transfer.md)
3. For two independent lines, try `note("{d4 e4 f4, a4 b4}%4").s("gm_oboe")` in the Strudel editor. Try `note("d4 _ a4!2").s("guqin")` to compare a tied D with two separate attacks. [Syntax and limits](Strudel.md)

Switching to an instrument queues the current project for saving. Backgrounding the app flushes pending work even on the performance desk. A manual version remains useful before a long recording session.

Use [capabilities and comparisons](Agent-Capabilities.md) to check what an agent can do, interpret a request in English or Chinese and audition two proposals offline. A preview never grants permission to apply it.

## Play and arrange

Choose **Play instruments** at the top right or under **Tone & FX**. You land on the instrument itself. Use **Library** to change instruments, **Studio** to return and the diagonal arrows to show the timeline. The performance desk has its own song. If the production instrument is already in that song it is selected automatically.

- **Piano** → **Double** opens [two rows of large keys](images/LargeKeys.png). The middle pitch is shared by both rows. Use the octave arrows to move across all 88 notes. **Smaller** shows four octaves, and **Larger** returns to two. The size of each layout is remembered separately.
- **Piano** → **Practice** plays a three- to five-note phrase. Answer by pitch, ask for a hint, try it an octave higher or change the ending. Listen to both endings or export the answer as MIDI. Practice stays in memory. The lesson ignores timing and demo playback.
- **Blueprint** fills the window on both desks. Drag the grid to pan. Use **Fit all**, the zoom controls or the Mac full-screen button. [Select a cable](images/GraphWorkspace.png) to mute it or set its gain from −60 to +12 dB. A muted cable still counts toward the parallel mix divisor.
- **Notes → Bar edits** previews multi-track quantization, repeats and key changes. Repeats require equal beat lengths and copy whole notes with new IDs. Audio, automation and crossing sustains stay put. MIDI and MusicXML preserve major/minor declarations at barlines.
- **Loop** repeats a bar range from the cached mix, with a hard cut and no overlapping tails. Edits clear the loop. Exports keep the entire song. **Versions** shows project and backup sizes.

### Arrange across a wide screen

On a wide desktop, Studio places the mixer beside the editor. The split starts at 1,500 × 640 usable points and an aspect ratio of at least 2.05. Choose **Single pane** for more room to edit, then **Split mixer** to bring the channels back. Changing the layout leaves the project and playhead alone.

On a short landscape screen, choose **Tracks**, **Mixer** or **Editor** in the top row. Swipe across the note tools to reach the remaining controls. The Strudel editor moves its file and preview controls beside the code when there is room. In the instrument view, **Pedals** opens a separate panel on short screens. Tap a pedal in an overview to edit it, or locate it from the focus menu.

The piano starts with two rows on compact screens. Use **Single** or **Double** to switch and hold the row button for **Auto**. The regular keyboard fits all 88 keys in 1,716 usable points. Large mode keeps a 25-note range. A wide guitar can display up to 24 frets.

### Record and find your way back

- On a narrow screen choose **Instruments**. When playback and recording are stopped, **Focus** gives the full-screen piano more room. Choose **Controls** to bring the controls back. Look under the piano’s **More** (…) for key hints and practice.
- Stop recording to queue a recovery draft. Use the down-arrow save button to update the saved performance. **Studio** checks the draft before leaving. If saving fails, stay on the performance desk and retry. Reopening that style restores the draft first. To bring the whole song across, choose **Project → Copy current song from the performance desk**. This saves a version of the current project and opens the performance in its place. To record notes directly into the production project, use **Record → MIDI keyboard** there.
- On the production desk, tap the bar number to jump to a bar or adjust zoom. **Fit song** shows the full timeline. On a narrow screen, extra actions are under **More**. In the blueprint overview, tap a pedal to zoom in and edit its controls.

### Audition a phrase with AI Arrange

1. Open **Project → Demos → Jade Steps**. Choose [AI Arrange](images/Arrange.png), then **Zheng & erhu · 49–52**. Unchecked tracks and notes crossing the selection are locked.
2. Choose **More space** and press **Prepare alternatives**. A thins the guzheng. B moves the erhu into gaps in the flute line. The combined take has its own render because the parts share effects. Conflicting changes cannot be combined.
3. Inspect the note changes, loudness and true peak. Listen to the original and the takes. Monitoring only attenuates. WAV exports retain the measured levels. Finish playback or confirm listening to that exact WAV externally before **Keep this take**. One undo restores the source. **Discard all** leaves the project untouched.

Local rules work offline. Optional requests can select space, call and response, a softer touch or a crescendo. On supported devices with an available Apple on-device model, opt in to classify the request text only. The app identifies the planner actually used.

Check the bars and tracks first. An empty circle marks an available track. A lock marks a track you cannot select. Type one positive request, such as “softer”, or leave the field empty to use the picker. If the app asks you to clarify, rephrase or choose **Clear text and use the picker**.

Set **Compare at bar**, select a take and press **Listen from this bar**. Switch takes and press it again. These short comparisons do not qualify a take for acceptance. Choose **Listen in full** for the take you want to keep, or listen to its exact exported WAV and confirm.

If preview is blocked, check mute, solo and faders. Remove Audio Units in a copy of the project. Try a phrase under 85 seconds to allow for the 90-second limit with context. A nearly silent take or one that matches the original audio sample for sample cannot be kept.

On Mac, **Invite a local agent** opens a separate five-minute, one-proposal session. Any process under your account can read the authorized note data while it is open. The session cannot run scripts, play, save or apply. Keep full local control off during this handoff. See the [proposal protocol](../bandroom-studio/references/production.md) and [evaluation plan](https://github.com/budlion/bandroom-studio/issues/7).

### Turn a Strudel pattern into tracks

Open **Project → Script editor · JS / Strudel → Strudel**. Try the included example. Set **Bar** to 1 and **cycles** to 2 in a project with at least eight quarter notes available.

```js
stack(
  note("d4 ~ [f#4 a4] <e4 g4>").s("piano"),
  s("bd [hh hh] sd hh")
)
```

1. Press **Preview**, then **Listen**. The piano ends on E the first time and G the second. You hear the new tracks alone. Each cycle spans four quarter notes in any meter. Omit `setcpm` to follow project tempo.
2. Type part of an instrument name inside the quotes after `.s(` and choose a suggestion below the editor. Swipe horizontally for more choices. Preview again. **Add tracks** commits the preview in one undoable step. If the parts disappear in the full mix, check for soloed tracks.
3. **Export** offers the editor draft, the last imported source, the project’s current notes or a WAV of the new tracks. Earlier source stays as imported after note edits. Save project JSON to retain recordings, effects and mix settings.

The [supported subset](Strudel.md) reads patterns as data. Use 1–64 cycles within the song, up to 8,192 expanded notes and 90 seconds for an in-app preview. Files must be UTF-8 and at most 256 KiB. Above 32,768 UTF-16 units the editor switches to plain text. Suggestions pause beyond that position. Editing and validation still work. Current-note export requires mapped instruments, constant-tempo 4/4, up to 64 bars and 2,048 notes, with no audio clips or unsupported articulations.

## Connect an audio interface or MIDI keyboard

1. On Mac, choose **Master → Audio output** on the production desk. Select the interface or keep the system default. This changes the app's stereo output without rewriting the system default. On iPhone and iPad, audio output follows the system route.
2. For a guitar or line input, open **Record → Mic / interface**. Select the device, then **Separate mono** for individual tracks or **Stereo pair** for one linked track. On a MOTU M4, try IN 1 for guitar or IN 3–4 for a stereo line source. Extra channels labeled **Loopback** can carry sound from the computer. Check the driver's channel names before recording. Software monitoring sums to mono. The recorded stereo file keeps both channels.
3. For live keys, open **Play instruments → MIDI** on an instrument track. Select the keyboard's musical port and **All** or a channel, then **Connect**. For a five-pin cable, connect keyboard MIDI OUT to the interface MIDI IN and select the interface's MIDI source. A DAW control surface port may send different messages. Use **All notes off** to clear held voices. Reconnect explicitly after unplugging.
4. To edit a performance as notes, use **Record → MIDI keyboard** on the production desk. Choose an instrument track, source and channel, then connect, record, stop and select **Add to project**. The recorder supports velocity, CC64 sustain, CC11 expression and pitch bend. Each track has one sustain curve. Use separate passes for independent pedal parts.

On Mac, run `"$BR" studio --devices` for a read-only inventory of channel names, sample rates and MIDI sources. See [MOTU's M Series manual](https://cdn-data.motu.com/manuals/usb-c-audio/M_Series_User_Guide.pdf) and [Apple MIDI Studio](https://support.apple.com/guide/audio-midi-setup/ams1001/mac) for cabling and device discovery. Connection tests cover enumeration and port setup. See [preview limitations](../RELEASE_NOTES.md#compatibility-and-limits) for hardware checks still pending.

## Pick a theme

Candy Purple is the default for new installations. Your saved choice takes priority. On Mac, the title bar and the running Dock icon follow the palette. Finder uses the bundled purple icon. On iPhone or iPad, enable **Match Home Screen icon** in **Themes** to change the icon with the theme. Turning it off restores purple. Short transitions distinguish changes in selection and workspace. Turn on the system **Reduce Motion** setting for immediate changes. See the [interaction review and test plan](Interaction-Motion.md).

Use **Themes** or the palette button on either desk. Your theme and language stay on this device. Sharing a project leaves the recipient's preferences alone.

| [Candy Purple](images/CandyPurple.png) | [Candy Pink](images/CandyPink.png) |
| --- | --- |
| ![Purple piano with solfege labels](images/CandyPurple.png) | ![Pink piano with the same scale labels](images/CandyPink.png) |
| [Candy Blue](images/CandyBlue.png) | [Candy Green](images/CandyGreen.png) |
| ![Blue piano](images/CandyBlue.png) | ![Green piano](images/CandyGreen.png) |

The four Candy themes pair each white key with a fixed-do syllable and a color. Try playing **C, D, E** and following **Do, Re, Mi**. The other options are [Classic](images/Mixer.png), [Moonlit Celadon](images/Celadon.png), [Pink & White](images/Rose.png), [Blue & White](images/Sky.png) and [Green & White](images/Mint.png).

## Build and run

Use a Mac with the full Xcode toolchain. The Xcode project, sample bank and scripts are checked in. A normal clone is enough. The largest file, `Art/Ensemble.dat`, is about 78 MiB.

```sh
git clone https://github.com/budlion/bandroom-studio.git
cd bandroom-studio
open Bandroom.xcodeproj
```

Select **Bandroom** for macOS or **BandroomMobile** for an iPhone or iPad simulator. For a physical device, select your signing team and a unique bundle identifier. XcodeGen is only needed when regenerating the project from [project.yml](../project.yml).

On first launch, click the ruler to choose a start point and press **Space**. Use **Project → Demos** to reopen a demo. Choose **Export → Project JSON** to save an editable copy. To import a performance, return via **Studio** and select **Project → Copy current song from the performance desk**.

### Build on a local Mac

From a checkout you trust, run `./scripts/build-local.sh` for the Mac app, `./scripts/build-local.sh sim` for iOS Simulator, or `./scripts/build-local.sh both`. The script prints the path to each Debug app. It keeps Xcode’s DerivedData in a per-checkout temporary directory. To retain it across restarts, set `BANDROOM_DERIVED_DATA` to a private local directory. Keep the checkout and cache outside cloud-synced folders for faster builds.

This command runs on demand and does not register a GitHub runner. Public pull requests run on GitHub-hosted machines. Use the [release process](RELEASING.md) for clean builds, offline audio checks and unsigned archives.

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

Save the example above as `phrase.strudel`. Try either command with a fresh output folder. The second starts at bar 5 because the CLI counts from zero.

```sh
"$BR" studio --from phrase.strudel --cycles 2 --only mix --out exports/pattern
"$BR" studio --from project.json --strudel phrase.strudel --start-bar 4 --cycles 2 --only project --out exports/layered
```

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

- [Two guitars and a piano](../Examples/duet.js) uses two different pedal presets and a meter change.
- [Production scripting reference in Chinese](../bandroom-studio/references/production.md) documents sample layers, wet sends, control points and revision checks. Run `"$BR" studio --help` for CLI options.
- [Agent skill](../bandroom-studio/SKILL.md) includes examples and a launcher. Offline operation requires no socket. Live control is opt-in and limited to the same macOS user. Read `studioStatus`, preview with `studioPreview`, then submit the same edits and revision with `studioApply`.

## How the audio travels

![Two parallel guitar paths merging into a single reverb pedal](images/BlueprintEN.png)

| Stage | Implementation |
| --- | --- |
| Project and timing | [Opus](../Sources/Opus.swift) separates instrument selection from track identity. Tempo ramps, meter changes and fractional beats map to seconds through BeatClock3. |
| Sound and effects | [Render3](../Sources/Render3.swift) combines internal voices or an AU instrument with audio regions. Each channel has a [pedal graph](../Sources/Routing.swift), EQ and an optional AU effect. |
| Mix and master | Seven automation lanes, a sidechain detector and two reverb returns feed [Master3](../Sources/Master3.swift). The internal rate is 44.1 kHz. WAV output supports 44.1, 48 and 96 kHz, with 16-bit or 24-bit PCM and 32-bit float. |
| Capture and exchange | [Devices3](../Sources/Devices3.swift) handles MIDI and audio input. [Exchange3](../Sources/Exchange3.swift) handles SMF 0/1 with PPQ timing and uncompressed score-partwise MusicXML. |
| Storage and automation | [Desk3](../Sources/Desk3.swift) manages revisions, undo and recovery. [Bridge3](../Sources/Bridge3.swift) applies bounded data edits to the open session. |

## Scope and verification

The production desk renders before playback and caches the result. Editing invalidates that cache. The performance desk handles live playing in its own session. Projects can contain up to 96 tracks, 512 bars, 100,000 notes and 15 minutes of material, subject to memory and the 180 MiB media budget.

Run `./scripts/verify.sh --with-ios` for the [CI checks](../.github/workflows/ci.yml), including macOS and simulator builds, a 96-track export, malformed input tests, score round trips and DSP tests. See [CONTRIBUTING.md](../CONTRIBUTING.md) for individual checks.

**Device status.** Offline rendering is tested. Default and built-in audio output timed out on the development Mac, including a separate test with the system player. Physical recording, keyboard latency, third-party Audio Units and iOS device playback still need hardware validation. The built-in samples use one recorded velocity layer per root note.

**Privacy.** Project JSON embeds source recordings, including audio outside visible cuts. Inspect projects before sharing. Review scripts and Audio Units before loading them. The JavaScript loop guard is cooperative.

## Continuous delivery

Open [Actions](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml) and select a successful main-branch run. Its artifacts include a stress report, an unsigned universal Mac build, an arm64 iOS Simulator build and a documentation bundle with the agent skill. See the [release guide](RELEASING.md) for checksum verification and the version-tag workflow. The simulator package cannot run on a physical iPhone.

## Licensing

The original code, documentation and artwork are licensed under the [Apache License, Version 2.0](../LICENSE). Section 3 covers the patent grant. See [NOTICE](../NOTICE) for attribution. See [third-party notices](../THIRD_PARTY_NOTICES.md) for the FluidR3-derived bank, the recorded instruments, the Detmold impulse response, abcjs, sprintf and Acorn. Preserve their credits when redistributing the assets. The reference handbook and its extracted artwork are excluded.

In a pedal blueprint, open the location menu and choose **Select cable**. Numbered endpoints distinguish identical pedals. Select a connection to adjust gain, mute it or cut it.
