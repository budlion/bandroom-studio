![Bandroom Studio](docs/images/Bandroom.svg)

<p align="center">
  <a href="https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml?query=branch%3Amain+is%3Asuccess"><strong>Apple silicon builds</strong></a> &nbsp; · &nbsp;
  <a href="docs/Studio-Guide.md">User guide</a> &nbsp; · &nbsp;
  <a href="docs/Getting-Started.zh-CN.md">Simplified Chinese</a> &nbsp; · &nbsp;
  <a href="RELEASE_NOTES.md">Release notes</a>
</p>

Bandroom Studio is a music workstation for Mac, iPad and iPhone. Play a part on a MIDI keyboard, edit the notes and mix it with recorded instruments. The sounds and projects live on your device.

[![Jiangyue at bar 24. The guzheng, erhu and pipa parts sit above the mixer in the default Candy Purple theme.](docs/images/Session.png)](docs/Studio-Guide.md#play-and-arrange)

## Learn on a four-bar score

In a build from this branch, **All tools** (⌘K) finds editors by name. Tap the light bulb for a short listening tip. To start a lesson, open **Learn** or press **⇧⌘L**. Count the first four beats, solo the guitar, then fill the gap in the piano part. Use **Original** to hear what changed. [Sixteen short lessons](docs/Studio-Guide.md#practice-without-changing-a-project) take you from that first bar to recording, effects and arrangement plug-ins. Your own project stays open underneath.

## One canon, two arrangements

Both pieces start with the same eight chords from Pachelbel’s Canon in D. Each recording below is a 30-second excerpt rendered in Bandroom.

**[Listen to Jiangyue](https://raw.githubusercontent.com/budlion/bandroom-studio/main/docs/audio/Jiangyue.mp3)** &nbsp; · &nbsp; Guzheng, erhu and chamber strings<br>
Open **Project → Demos → Jiangyue**. Solo the guzheng, then bring the bowed strings back in. Listen for the space between each pluck and the swell of the strings.

**[Listen to Twin Echoes](https://raw.githubusercontent.com/budlion/bandroom-studio/main/docs/audio/Twin.mp3)** &nbsp; · &nbsp; Two electric guitars<br>
The second guitar answers the first an octave higher. The [arrangement script](Examples/Twin.js) moves the lead across the stereo field and changes the second guitar’s effects as the piece builds.

## Play and arrange

[![Two rows of piano keys with pitch and solfège labels](docs/images/LargeKeys.png)](docs/Studio-Guide.md#play-and-arrange) | [![Guitar pedals connected on the full-window effects graph](docs/images/GraphWorkspace.png)](docs/Studio-Guide.md#play-and-arrange)
:--- | :---
**Piano** &nbsp; / &nbsp; Play instruments → Double | **Guitar** &nbsp; / &nbsp; Blueprint
Use the two rows for a bass line and melody. The octave buttons cover all 88 keys. | Split the signal, turn down one path and hear how much of the dry guitar to keep.

In **Jade Steps**, open **Project → Advanced →** [AI Arrange](docs/Studio-Guide.md#audition-a-phrase-with-ai-arrange) and select bars 49–52. Compare the original with a sparser guzheng part, an erhu reply or both. Nothing changes in the score until you keep a take.

[Audio interfaces and MIDI](docs/Studio-Guide.md#connect-an-audio-interface-or-midi-keyboard) · [Themes](docs/Studio-Guide.md#pick-a-theme) · [Scripting](docs/Studio-Guide.md#write-your-own-part) · [Agent skill](bandroom-studio/SKILL.md)

**Strudel** · Open **Project → Advanced → Strudel workspace** and try the piano and drums example. Change the last note and listen to two cycles. Add the parts, switch back with ⇧⌘J and update the same tracks. [Supported patterns](docs/Strudel.md) · [Workspace architecture](docs/Architecture-3.2.md)

**Undo an edit** · Press ⌘Z, then ⇧⌘Z to bring it back. [How history works](docs/Studio-Guide.md#undo-and-redo) covers Studio, the performance desk, pedal graphs, drafts and settings.

**Record a part** · Stop on the performance desk, switch to Studio and choose [Insert take](docs/Take-Transfer.md). Keep the arrangement, add a track for each instrument and undo the whole take in one step.

**Compare two ideas** · Run `--cli capabilities` to see which actions an agent can use. [Export matched-level WAVs](docs/Agent-Capabilities.md) of the original and the alternatives before choosing an edit.

## Build and run

Bandroom 3.2 requires an Apple silicon Mac with macOS 14 or later. Sign in to GitHub and choose the latest successful [3.2 build](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml?query=branch%3Amain+is%3Asuccess). Download its Bandroom Studio artifact and open the unsigned `macOS-arm64` archive. [Verify the checksums](docs/RELEASING.md#verify-a-preview) before opening the app. The mobile download is for the arm64 iOS Simulator. To run on an iPhone or iPad, choose your signing team in Xcode and a device running iOS 17 or later.

```sh
git clone https://github.com/budlion/bandroom-studio.git
cd bandroom-studio
open Bandroom.xcodeproj
```

Choose **Bandroom** for Mac or **BandroomMobile** for iOS. Press **⌘R**. For repeat builds on a Mac, [use the local build script](docs/Studio-Guide.md#build-on-a-local-mac).

To share a recording, export WAV. Editable projects include the original audio, even the parts trimmed out of the mix.

---

[Architecture](docs/Architecture-3.2.md) · [Contributing](CONTRIBUTING.md) · [Roadmap](https://github.com/budlion/bandroom-studio/issues/1) · [Builds](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml) · [Apache 2.0](LICENSE) · [Credits](NOTICE) · [Third-party licenses](THIRD_PARTY_NOTICES.md)

Bandroom Studio is an independent project. The original handbook and its artwork are excluded from this repository.
