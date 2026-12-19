# Agent capabilities in Bandroom Studio

The Mac executable describes the interfaces it ships. The [Skill launcher](../bandroom-studio/scripts/bandroom) forwards its arguments to the same CLI. Set `BANDROOM_BIN` to the absolute path of the matching executable.

```sh
BR=./bandroom-studio/scripts/bandroom
"$BR" capabilities
"$BR" capabilities comparison
"$BR" studio --classify "a softer answer"
```

The last request has two directions, so the result is `clarify`. Discovery never reads a project, enumerates devices or starts a control session. Unknown task IDs fail. Reject an unsupported schema and treat missing actions as unavailable.

## Reading schema 1

`tasks` maps each ID to its Skill and CLI coverage (`skillCLI`), in-app script coverage (`javascript`) and the exact entry points below. Coverage is `available`, `partial` or `none` for the named workflow. A related low-level action may still exist. The snapshot describes a build, not the user's current consent. It grants no permission.

| Field | Meaning |
| --- | --- |
| `commands` | CLI command or option names. Supply parameters and required combinations from `studio --help`. |
| `methods` | JavaScript methods on the Studio or Stage host. They work on a project copy. |
| `live` | Actions for a user-enabled full local session. Check `policy.revisionRequired` before a Studio request. |
| `edits` | Values of `op` for `studioPreview` and `studioApply` in full control. |
| `invitation` | The only actions relevant to this task in a proposal invitation. An empty list means no access. |

`policy` always describes the full protocol, even when filtering by task. Never use its general list to expand an invitation. In an invitation the host accepts only a redacted `studioProposalContext` request and one `studioPropose` packet. It validates the chosen bars, tracks, revision and each note or erase operation. A musician auditions, accepts or discards in the app. No live microphone, hardware routing, file access or script evaluation is available to the inviting client. A shell running under the user's own account has separate file and process access.

| Task ID | Workflow and limits |
| --- | --- |
| `notes` | Notes, chords, transposition, articulation and bounded Strudel import |
| `phrases` | Quantization, repetition and key signatures |
| `tempo` | Meter, tempo ramps and curves |
| `pedals` | Effect chains, routing, scenes and local plug-in inventory |
| `mix` | Rooms, sends, panning and master settings |
| `media` | File imports on the host. JavaScript can reuse existing media references. |
| `selection` | Read a frozen selection. Ordinary JavaScript sees more of the project than a proposal does. |
| `planning` | Four offline directions and bounded arrangement recipes in newer builds. Invited agents supply their own note edits. |
| `intent` | English and Chinese rules on the CLI. The optional system model stays in the app. |
| `preview` | Candidate diff, offline mix and live edit preview. An invitation returns a summary only. |
| `comparison` | Level-matched listening copies of the original and two proposals |
| `acceptance` | Write an explicitly named candidate to a new project. The CLI cannot prove listening. |
| `delivery` | Host-managed project, audio, stems, notation and text export |
| `remix` | Listening copy, tail and premaster stem options |
| `transport` | Stage transport and looping, Studio play and stop |
| `devices` | Enumerate local ports. The musician selects the hardware. |
| `recording` | Full control can record instrument events on Stage. Microphone capture stays in the app. |
| `practice` | Lessons and scoring stay in the app. |
| `appearance` | No scripted preferences for language, themes or keyboard size. Stage has local view toggles. |
| `projects` | Local save, undo and redo. Recovery decisions stay in the app. |

## Arrangement plug-ins

Check `capabilities planning` for `studio --plugin`. This development feature accepts a frozen JSON project, a zero-based bar and track selection and one API 1 recipe. The CLI returns a note proposal on stdout. It has no installation or acceptance side effect. There is no live plug-in loader, JavaScript file API or remote way to complete lessons.

```sh
"$BR" studio --from blank --js bandroom-studio/references/duet.js --only project --out frozen
"$BR" studio --from frozen/project.json --scope 0 4 0 --plugin Art/Chamber-Pulse.plugin.json > pulse.json
"$BR" studio --from frozen/project.json --scope 0 4 0 --proposal pulse.json
```

In the documentation kit use `Examples/Chamber-Pulse.plugin.json`. Use fresh names. Each of 1–16 steps supplies `op`, `value`, `every` (1–64) and zero-based `offset` below `every`. Operations adjust velocity (−63…63), transpose (−24…24 semitones), scale duration (gate, 10…100 percent) or add delay (0…300 ms). Chords count as one onset per track. Limit the file to 16 KiB and edits to 512 notes. Invalid keys, out-of-range results, an empty change and `--plugin` combined with `--out` fail. Re-freeze a changed source before planning again.

## Compare two takes

Use a new working directory. The example creates two independent edits to one bar. Each proposal uses track indices from the same frozen project. The final comparison authorizes the union of both selections.

```sh
printf '%s\n' 'score.bars.length=1; studio.note(0,60,0,1); studio.note(studio.add(0,"II"),67,2,1);' > duo.js
"$BR" studio --from blank --js duo.js --only project --out frozen
src=frozen/project.json
"$BR" studio --from "$src" --scope 0 1 0 --plan-text "soften" > A.json
"$BR" studio --from "$src" --scope 0 1 1 --plan-text "轻奏" > B.json
"$BR" studio --from "$src" --scope 0 1 0,1 --compare A.json B.json --out listen
```

Listen to `original.wav`, `A.wav`, `B.wav` and, when edits can be merged, `AB.wav`. Read `combined` and `clips` in `comparison.json`. All clips use 44.1 kHz stereo PCM24 with a common start. The gain in `appliedGain` has already been applied to target the quietest integrated level. Do not apply it twice. The audio includes the surrounding mix, up to two seconds before and three seconds after the selection. Review it before sharing.

Each input proposal must be a regular file of at most 1 MiB with 1–512 edits. Stale, identical, silent, unchanged, inaudible or out-of-scope proposals fail. The command rejects Audio Units, windows longer than 90 seconds, existing destinations and attempts to combine comparison with acceptance. Two valid proposals that conflict with one another produce three files plus the manifest. The comparison never installs a project. Keep the exact input proposals when seeking approval.

Use `studio --classify "soften"` to inspect the local rule before planning. Only a `recognized` result supplies a direction for `--plan-text`. Empty, unknown, negated and conflicting instructions fail during planning. A positive keyword match is still a suggestion. Confirm the changes before writing an accepted project.

See [verification](Verification.md), [the Skill protocol](../bandroom-studio/references/production.md) and [the contract test](../Tests/CapabilityCheck.py).

## Studio 3.2 control revisions

Read `studioStatus` before a transaction. Check `projectID`, `canUndo`, `canRedo` and `looping`. Pass the opaque `revision` back to the next operation. A loop edit changes it even when `scoreRevision` is unchanged. Replaying the previous request, using an empty history or editing during a gesture fails. Refresh the status and inspect the target again. A successful `studioSave` returns `saveStatus` equal to `queued`. Verify the saved version in the app before claiming durable storage. Stop active playback before starting the other desk. A recording may receive notes, status queries or an explicit stop.
