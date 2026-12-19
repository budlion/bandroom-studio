#!/usr/bin/env python3
"""Check the documentation and tests that accompany a Git change. Never fetch."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
GUIDES = {"docs/Studio-Guide.md", "docs/Getting-Started.zh-CN.md"}
PROTOCOL = {"Sources/" + name + ".swift" for name in (
    "Bridge3", "Commands", "Live", "Runner3", "Strudel3", "ScoreScript", "Production3", "Proposals3", "IdeaSession3", "ArrangementPlugin3"
)}
AGENT = "bandroom-studio/SKILL.md"
RELEASE = "RELEASE_NOTES.md"
DELIVERY = {".github/workflows/ci.yml", "scripts/package.sh", "scripts/stage-docs.sh", "scripts/verify.sh", "scripts/merge-gate.sh", "scripts/check-docs.py", "scripts/check-bundle.py", "scripts/check-repository.py"}
RULES = {"guides", "release", "agent", "reference", "tests", "delivery"}


def missing(changed, updated):
    """Deletions trigger checks but cannot count as documentation or tests."""
    result = {}
    protocol = bool(changed & PROTOCOL) or any(
        (name.startswith("Art/") and name.endswith((".js", ".plugin.json")))
        or name == "bandroom-studio/scripts/bandroom" for name in changed)
    app = protocol or any(name.startswith("Sources/") and name.endswith(".swift")
                          for name in changed)
    if app:
        if GUIDES - updated:
            result["guides"] = ", ".join(sorted(GUIDES - updated))
        if RELEASE not in updated:
            result["release"] = RELEASE
        if not any(name.startswith("Tests/") and name.endswith((".swift", ".py", ".js", ".mjs", ".sh"))
                   and name != "Tests/support.sh" for name in updated):
            result["tests"] = "a regression check in Tests/"
    if protocol:
        if AGENT not in updated:
            result["agent"] = AGENT
        if not any(name.startswith("bandroom-studio/references/") and name.endswith(".md")
                   for name in updated):
            result["reference"] = "the affected bandroom-studio/references/*.md"
    if changed & DELIVERY and not updated & {"CONTRIBUTING.md", "docs/RELEASING.md"}:
        result["delivery"] = "CONTRIBUTING.md or docs/RELEASING.md"
    return result


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, stderr=subprocess.PIPE)


def base_revision():
    event_path = os.environ.get("GITHUB_EVENT_PATH")
    if event_path:
        event = json.loads(Path(event_path).read_text(encoding="utf-8"))
        for sha in (event.get("pull_request", {}).get("base", {}).get("sha"),
                    event.get("merge_group", {}).get("base_sha"), event.get("before")):
            if sha and re.fullmatch(r"[0-9a-f]{40,64}", sha) and sha.strip("0"):
                return sha
    branch = os.environ.get("GITHUB_BASE_REF")
    return "refs/remotes/origin/" + branch if branch else "HEAD^"


def revision(value):
    return git("rev-parse", "--verify", "--end-of-options", value + "^{commit}").decode().strip()


def changes(base):
    try:
        start = revision(base or base_revision())
    except subprocess.CalledProcessError:
        if not base and (git("rev-parse", "--is-shallow-repository").strip() == b"true"
                         or git("rev-list", "--count", "HEAD").strip() == b"1"):
            print("::warning::No comparison commit in checkout. Check skipped. "
                  "Use fetch-depth 0 and pass --base to require a specific range.")
            return None
        raise ValueError("Comparison commit unavailable. Check out the base commit locally first.")
    # Treat renames as delete + add. A PR checkout points to the merge result.
    args = ["diff", "--name-only", "--no-renames", "-z", start, "HEAD"]
    def paths(*flags):
        return set(git(*args, *flags, "--").decode().strip("\0").split("\0")) - {""}
    print("Comparing", start, "to", revision("HEAD"))
    return paths(), paths("--diff-filter=AMT")


def review(failures, exceptions):
    remaining = dict(failures)
    for entry in exceptions:
        rule, _, reason = entry.partition("=")
        if rule not in RULES or len(reason.strip()) < 12 or "\n" in reason:
            raise ValueError("Use --waive RULE=reason with a specific reason (at least 12 characters).")
        if rule not in remaining:
            raise ValueError("Unused or duplicate exception for " + rule)
        print("Review exception for", rule, "-", reason.strip())
        del remaining[rule]
    return remaining


def self_test():
    swift = {"Sources/Rack.swift"}
    protocol = {"Sources/Bridge3.swift"}
    complete = GUIDES | {RELEASE, "Tests/RecoveryCheck.swift"}
    assert not missing({"README.md"}, {"README.md"})
    assert set(missing(swift, set())) == {"guides", "release", "tests"}
    assert not missing(swift, complete)
    assert set(missing(protocol, complete)) == {"agent", "reference"}
    assert set(missing({"Sources/IdeaSession3.swift"}, complete)) == {"agent", "reference"}
    assert set(missing({"Art/example.plugin.json"}, complete)) == {"agent", "reference"}
    assert not missing(protocol, complete | {AGENT, "bandroom-studio/references/live.md"})
    assert "tests" in missing(swift | complete, complete - {"Tests/RecoveryCheck.swift"})
    assert "delivery" in missing(DELIVERY, set())
    assert not review({"guides": "missing"}, ["guides=Internal API rename only"])
    for entry in ("guides=none", "all=No documentation changes", "tests=unused waiver reason"):
        try:
            review({"guides": "missing"}, [entry])
        except ValueError:
            continue
        raise AssertionError(entry)
    print("Documentation checks passed their self-test.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", help="Base SHA or local Git ref. Explicit bases must be available.")
    parser.add_argument("--waive", action="append", default=[], metavar="RULE=REASON",
                        help="Review a specific exception. Rules are " + ", ".join(sorted(RULES)))
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        return self_test()
    diff = changes(args.base)
    if diff is None:
        return
    issues = review(missing(*diff), args.waive)
    if issues:
        raise ValueError("\n".join(f"Missing {rule} update — {detail}" for rule, detail in issues.items()))
    print("Documentation and test paths checked. Review content and translations in the pull request.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
