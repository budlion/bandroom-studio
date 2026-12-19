# Bandroom Studio listening room

[Open the listening room](https://budlion.github.io/bandroom-studio/) · [English](https://budlion.github.io/bandroom-studio/?lang=en) · [Application source](https://github.com/budlion/bandroom-studio/tree/main)

The same eight chords appear on both sides of the record. Listen for the space after the guzheng pluck on side A, then find the second guitar on side B. Below the record, try a different third beat on piano, guzheng or electric guitar.

The site lives on the `gh-pages` branch, separate from the native project. It uses HTML, CSS, ES modules and Web Audio. It has no build step, remote fonts, analytics, sign-in or microphone access. It remembers the language locally. Reloading clears the four notes.

## Editorial decisions

- **Music** — Give listeners one detail to follow in each 30-second recording. Switching sides starts the new arrangement at its own beginning. The two performances have different tempos.
- **Teaching** — Leave beat three open. Try several answers or keep the silence. The browser exercise is independent of the application’s four-bar curriculum.
- **Design** — Use two illustrated sleeves for the same record and a playable keyboard with fixed-do labels. Keep the mobile shortcut for playing. Place the installation files after the musical examples.
- **Release review** — Use screenshots from Bandroom with a visible development label on the learning center. Link to successful 3.2 builds on main and the current guides. The unsigned Mac archive requires Apple silicon and macOS 14+. The mobile archive targets the arm64 simulator. Give the sign-in requirement and the seven-day retention period next to the link.

## Feature index and navigation

The [index](https://budlion.github.io/bandroom-studio/#features) covers practice, recording, editing, mixing and sharing. Each entry can be found in English or Chinese. A matching search exposes advanced tools. Clearing the search restores the previous disclosure state. The Strudel workspace image shows [the eight-bar Canon exercise](examples/Canon-Pipa.json) in the Mac preview.

The narrow navigation uses the same anchors as the wide header. On a tablet or phone, open it with the menu button. The practice shortcut remains in the header when space permits. Use Escape to close the menu with a keyboard.

## Preview and verify

Serve the checkout over HTTP so that module imports and audio requests have a normal origin. From its parent directory run `python3 -m http.server 8080 --bind 127.0.0.1 --directory bandroom-studio`. Open [localhost](http://127.0.0.1:8080/).

The automated check starts its own loopback server under the GitHub Pages subpath. Run these commands from the checkout with Node.js and npm. Test dependencies stay outside the published directory.

```sh
test_dir=$(mktemp -d)
npm install --prefix "$test_dir" playwright@1.62.1
"$test_dir/node_modules/.bin/playwright" install chromium
export NODE_PATH="$test_dir/node_modules"
SCREENSHOTS="$test_dir/screens" node checks/site.cjs
node checks/site.cjs https://budlion.github.io/bandroom-studio/
```

Set `BROWSER_PATH` to use an existing Chrome executable. The suite mutes the browser and checks actual playback position, decoded sample peaks, note offsets and timing. It also covers two languages across eight viewport sizes, persistence, seeking, switching instruments, touch, keyboard shortcuts, seven galleries, bilingual feature lookup, advanced disclosures, the touch menu, dialog dismissal and local failure recovery. See [the test cases](checks/site.cjs).

Before publishing, listen on headphones and phone speakers. Check that side B starts at the beginning, changing languages keeps the audio moving, and the two-beat gap between Mi and Sol closes when you fill in beat three. On a small screen, try panning an enlarged screenshot. Verify the preview and build links, and keep the limitations next to each download.

## Publish

GitHub Pages publishes the root of `gh-pages` with `.nojekyll`. Only push reviewed static files. Inspect the Pages deployment for that revision and rerun the check against the public URL. Use a revert commit to restore a previous version. Changes to the app on `main` do not republish this site.

## Sources and credits

[Apache License 2.0](LICENSE) · [Notice](NOTICE) · [Third-party licenses and recording credits](THIRD_PARTY_NOTICES.md)

The record sleeves are original illustrations generated for this site. The app screenshots show actual Bandroom controls. The two Canon excerpts come from the [application audio examples](https://github.com/budlion/bandroom-studio/tree/main/docs/audio). The waveform display uses 110 RMS windows for each excerpt.

The keyboard samples were rendered locally in Bandroom Studio at 120 BPM. Each of the three mono MP3s contains MIDI notes 60–72 in chromatic order, one onset every two seconds. The site plays a 1.65-second slice at each offset and schedules the exercise at 100 BPM. The guzheng uses Bandroom’s recorded bank. The [recording credits](Art/RecordingCredits.txt) and [instrument bank license](Art/FluidR3-License.txt) accompany the derivatives.

The site uses the same headphone rabbit as the Mac app. When the default icon changes, copy `icon_128x128.png` and `icon_32x32.png` from `Icons.xcassets/AppIcon.appiconset` on main into `assets/rabbit.png` and `assets/rabbit-small.png`. The smaller drawing omits the floating note.
