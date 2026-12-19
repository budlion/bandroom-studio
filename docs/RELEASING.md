# Builds and release drafts

[GitHub Actions](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml) runs the [workflow](../.github/workflows/ci.yml) below. Use a green run for the commit you want. Packaging and the test suite can finish at different times.

| Event | Checks | Delivery |
| --- | --- | --- |
| Pull request to `main` or merge queue | Repository, documentation diff, builds, tests, packaging and download integrity | Unsigned candidate and test artifacts |
| Push to `main` or manual run | Same checks and packaging | Downloadable preview for seven days |
| Push a version tag such as `v3.2.0-rc.1` | Same checks plus main-branch ancestry | Verified assets attached to an unpublished release draft |

## Verify a preview

1. Select **Build, test and deliver** in the Actions tab. To build the current branch manually, use **Run workflow**.
2. Open a successful run. Download the artifact named after the Bandroom Studio version. Extract the outer archive to a new folder.
3. In that folder, run `shasum -a 256 -c SHA256SUMS`. Expect three successful checks. Compare the hashes with the delivery job summary. Stop if a checksum differs.

The verification run checks the supported deployment targets and the installed SDK versions. Review any compiler notice about unavailable soft deprecation diagnostics. The Mac ZIP contains an unsigned Apple silicon app for macOS 14+. Package on a native arm64 host. The Mac binary must contain exactly one arm64 slice and its Info.plist must set `LSRequiresNativeExecution` to true. The package script checks both before and after archiving. Run `bash Tests/native-mac.sh /path/to/Bandroom.app` on the extracted copy. The mobile ZIP targets an arm64 iOS Simulator only. The documentation ZIP includes both PDF guides, the architecture report, the dated engineering supplement, the agent skill, examples and audio excerpts. Verification logs, stress results and synthetic UI frames are retained for 14 days, including available diagnostics on failure. The aggregate **Merge gate** requires all five jobs to succeed. Select it as a required check in repository rules to enforce it on GitHub. A branch push to main verifies code after the push. Use a pull request or merge queue for checks before the update.

The test builds have no Developer ID signature, notarization or App Store provisioning. macOS may block an unsigned downloaded app. For local development, [build from source](../README.md#build-and-run) with Xcode. Only load audio, scripts and plug-ins that you trust.

## Before merging

Use [the verification cases](Verification.md) and run `./scripts/merge-gate.sh "$(git merge-base HEAD origin/main)"` before updating main. Inspect both language guides, review the saved UI frames and record hardware or accessibility checks that still need an operator. The kit checks the shipped documentation links and verifies the extracted launcher against the Canon pattern.

## Extra device checks

The **Run workflow** form can also launch the Stage lifecycle test on a temporary iPhone Simulator. Retain the result bundle for the rotation and background transitions. The normal generic SDK build cannot exercise these transitions. See [3.0.0 validation](Validation-3.0.0.md) for the separate physical device check. Recheck `draft`, `prerelease`, latest-tag resolution and the individual public asset URLs after publishing a stable release.

## Reproduce locally

From a clean checkout on a Mac with Xcode selected, Python 3 and Git installed, run the commands below. Use an empty destination. Install qpdf for the full PDF checks.

```sh
python3 -I scripts/check-repository.py
./scripts/verify.sh --with-ios
./Tests/studio3.sh --themes
./scripts/package.sh 3.2.0-rc.1 dist
(cd dist && shasum -a 256 -c SHA256SUMS)
```

The packaging script checks the CPU slices, bundled resources, ZIP integrity and launcher permissions. It renders the demo with the unpacked app. The delivery job downloads those assets and verifies all three ZIPs again.

## Stage a version

After reviewing the target commit on `main`, push a new tag in the form `vMAJOR.MINOR.PATCH`, optionally followed by a prerelease identifier such as `-rc.1`. Use a new version for each candidate. The packaging script validates the version before writing any files.

Only the tag-push job has repository write access. It uses the built-in workflow token to stage a draft and leaves existing releases in place. The draft job never runs on a pull request, branch push or manual run. Review the notes, platform labels, credits and checksums, then publish from Releases when ready. If a transfer failed midway, inspect the existing draft before retrying.

The workflow does not publish to TestFlight or the App Store. Keep signing identities and profiles out of the repository. The [contribution guide](../CONTRIBUTING.md) lists the component checks.

For a release candidate, set `BANDROOM_GATE_VERSION=3.2.0` (substitute the intended tag without the v) on `scripts/merge-gate.sh`. Its packages folder then holds the exact named archives produced in the final stage. Ordinary merge runs default to a development version.

For 3.2 previews, the documentation archive includes [the command architecture](Architecture-3.2.md). It also includes the [Studio 3.2 validation report](Validation-Studio-3.2.md). Run `bash Tests/offline-kit.sh` after adding any link, including links in a report-only commit. CI uses the same `scripts/stage-docs.sh` file list as packaging and checks the offline copy before compilation. The PDF guides describe the December 18 controls. Use the Markdown guides for focused commands and Strudel. Keep the major.minor series in project.yml so a mainline build receives a single patch component.
