# Builds and release drafts

[GitHub Actions](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml) runs the [workflow](../.github/workflows/ci.yml) below. Use a green run for the commit you want. Packaging and the test suite can finish at different times.

| Event | Checks | Delivery |
| --- | --- | --- |
| Pull request to `main` or merge queue | Repository, builds and tests | Stress report only |
| Push to `main` or manual run | Same checks and packaging | Downloadable preview for seven days |
| Push a version tag such as `v3.0.0-rc.1` | Same checks plus main-branch ancestry | Verified assets attached to an unpublished release draft |

## Verify a preview

1. Select **Build, test and deliver** in the Actions tab. To build the current branch manually, use **Run workflow**.
2. Open a successful run. Download the artifact named after the Bandroom Studio version. Extract the outer archive to a new folder.
3. In that folder, run `shasum -a 256 -c SHA256SUMS`. Expect three successful checks. Compare the hashes with the delivery job summary. Stop if a checksum differs.

The Mac ZIP contains an unsigned universal app for Apple silicon and Intel. The mobile ZIP targets an arm64 iOS Simulator only. The documentation ZIP includes both PDF guides, the architecture report, the agent skill, examples and audio excerpts. The stress report is a separate artifact retained for 14 days.

The test builds have no Developer ID signature, notarization or App Store provisioning. macOS may block an unsigned downloaded app. For local development, [build from source](../README.md#build-and-run) with Xcode. Only load audio, scripts and plug-ins that you trust.

## Reproduce locally

From a clean checkout on a Mac with Xcode selected, Python 3 and Git installed, run the commands below. Use an empty destination. Install qpdf for the full PDF checks.

```sh
python3 -I scripts/check-repository.py
./scripts/verify.sh --with-ios
./Tests/studio3.sh --themes
./scripts/package.sh 3.0.0-rc.1 dist
(cd dist && shasum -a 256 -c SHA256SUMS)
```

The packaging script checks the CPU slices, bundled resources, ZIP integrity and launcher permissions. It renders the demo with the unpacked app. The delivery job downloads those assets and verifies all three ZIPs again.

## Stage a version

After reviewing the target commit on `main`, push a new tag in the form `vMAJOR.MINOR.PATCH`, optionally followed by a prerelease identifier such as `-rc.1`. Use a new version for each candidate. The packaging script validates the version before writing any files.

Only the tag-push job has repository write access. It uses the built-in workflow token to stage a draft and leaves existing releases in place. The draft job never runs on a pull request, branch push or manual run. Review the notes, platform labels, credits and checksums, then publish from Releases when ready. If a transfer failed midway, inspect the existing draft before retrying.

The workflow does not publish to TestFlight or the App Store. Keep signing identities and profiles out of the repository. The [contribution guide](../CONTRIBUTING.md) lists the component checks.
