# Bandroom Studio changes

Use a branch per independent feature. Start with a reproducible case and note which desk, platform, language and project format it affects. Keep user recordings, signing material and personal paths out of fixtures, screenshots and reports.

Before integration, update the English Studio guide, Chinese getting-started guide and Unreleased notes for app behavior changes. For CLI, scripting or live protocol changes, include a working example, limits and a failure case in the Skill and its protocol reference. Keep the README in English. Compare both guides against the running build. Date any older PDF or screenshot that differs. Update CONTRIBUTING and the release process when the build changes.

Preserve the distinction between temporary auditions and edits. Apply accepted production changes through Desk3.install, test rejection against stale revisions and prove one-step undo. Check that a save failure keeps the last valid copy. Never evaluate a file imported as a Strudel pattern.

Run the committed change through scripts/merge-gate.sh with its merge base against origin/main. See docs/Verification.md for the individual commands and manual cases. Record the tested revision, environment, results, outstanding checks and any corrective reruns. Review the actual screenshots. Keep the cases in Tests and a concise report in docs. Keep build caches, full logs, archives and private media outside Git. A failed check blocks integration until corrected and rerun. Publishing and signing require a separate release decision.
