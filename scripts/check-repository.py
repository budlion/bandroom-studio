#!/usr/bin/env python3
"""Check the Git checkout without building Xcode targets. Run with Python 3."""

import json
import os
from pathlib import Path
import posixpath
import re
import shutil
import subprocess
from urllib.parse import unquote, urlsplit


def tracked_files():
    index = subprocess.check_output(["git", "ls-files", "--stage", "-z"])
    for entry in index.decode("utf-8").split("\0"):
        if entry:
            info, name = entry.split("\t", 1)
            yield name, info.split()[0]


def local_links(path):
    # Inline links and images, including paths to directories. Ignore fenced examples.
    text = re.sub(r"^```.*?^```[^\n]*", "", path.read_text(encoding="utf-8"), flags=re.M | re.S)
    for link in re.findall(r"\]\(\s*(<[^>]+>|[^\s)]+)", text):
        url = urlsplit(link.strip("<>"))
        if url.scheme or url.netloc or not url.path:
            continue
        target = unquote(url.path)
        if target.startswith("/"):
            yield posixpath.normpath(target.lstrip("/"))
        else:
            yield posixpath.normpath(posixpath.join(path.parent.as_posix(), target))


def check_bank(index):
    # The app skips out-of-range zones silently. Catch truncated banks before release.
    size = Path("Art/Ensemble.dat").stat().st_size
    if not index or size % 2:
        raise ValueError("Empty index or incomplete PCM16 sample")
    for key, zone in index.items():
        start, count = zone["start"], zone["count"]
        end = zone["loopEnd"]
        if (start < 0 or count <= 2 or start + count > size // 2 or end > count
                or (end and not 0 <= zone["loopStart"] < end - 4)):
            raise ValueError(f"Invalid PCM region for zone {key}")


def main():
    os.chdir(Path(__file__).resolve().parents[1])
    files = dict(tracked_files())
    # Use Git spellings even if the local volume ignores case.
    paths = set(files) | {d.as_posix() for name in files for d in Path(name).parents}
    required = {
        "AGENTS.md", "docs/Studio-Guide.md", "docs/Engineering-Review.md", "docs/Verification.md",
        "docs/Verification-2026-12-18.md", "docs/pdf/Bandroom-Engineering-Review-2026-12-18.pdf",
        "docs/Strudel.md", "scripts/merge-gate.sh", "scripts/stage-docs.sh", "Tests/offline-kit.sh", "scripts/check-docs.py", "scripts/check-bundle.py",
        "Examples/Canon.strudel", "Art/strudel.js", "Tests/StrudelCheck.py", "Tests/editor.sh",
        "README.md", "docs/Getting-Started.zh-CN.md", "LICENSE", "NOTICE", "THIRD_PARTY_NOTICES.md",
        "Art/Ensemble.dat", "Art/Ensemble.json", "Art/SpaceIR.wav", "Art/Yanyu.json",
        "Art/Jade.json", "Art/Stars.csv", "Art/Chamber-Pulse.plugin.json", "Bandroom.xcodeproj/project.pbxproj",
        "bandroom-studio/SKILL.md", "bandroom-studio/scripts/bandroom", "scripts/verify.sh", "Tests/native-mac.sh", "Config/MacInfo.plist",
        "docs/pdf/Bandroom-Studio-Architecture-3.2.pdf",
        "docs/pdf/Bandroom-Studio-Architecture-zh-CN.pdf",
        "docs/pdf/Bandroom-Studio-Guide-en.pdf", "docs/pdf/Bandroom-Studio-Guide-zh-CN.pdf",
    }
    problems = [f"Missing from Git: {name}" for name in sorted(required - files.keys())]
    # Both XcodeGen targets share all Swift sources and script resources. A new
    # file missing from the checked-in project can pass a standalone swiftc test.
    project = Path("Bandroom.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    for category, prefix, suffix in [("Sources", "Sources/", ".swift"), ("Resources", "Art/", (".js", ".plugin.json"))]:
        expected = {Path(f).name for f in files if f.startswith(prefix) and f.endswith(suffix)}
        groups = re.findall(r"isa = PBX" + category + r"BuildPhase;.*?files = \((.*?)\);", project, re.S)
        if len(groups) != 2:
            problems.append(f"Expected both Xcode {category} build phases")
        for group in groups:
            names = re.findall(r"/\* (.+?) in " + category + r" \*/", group)
            included = {name for name in names if name.endswith(suffix)}
            if expected != included:
                problems.append(f"Regenerate the Xcode project. {category} mismatch: {sorted(expected ^ included)}")
    qpdf = shutil.which("qpdf")
    links = 0
    for name, mode in files.items():
        path = Path(name)
        if (set(path.parts) & {"build", "DerivedData", "xcuserdata", ".build", "__pycache__", "node_modules"}
                or any(d.endswith((".app", ".xcarchive", ".dSYM", ".xcresult")) for d in path.parts)
                or path.name in {".DS_Store", ".env", "id_rsa", "id_ed25519"}
                or path.name.startswith(".env.") and path.suffix not in {".example", ".sample", ".template"}
                or path.suffix.lower() in {".p8", ".p12", ".key", ".ipa", ".mobileprovision", ".xcuserstate"}):
            problems.append(f"Remove local file from Git: {name}")
            continue
        if mode not in {"100644", "100755"} or not path.is_file():
            problems.append(f"Missing or non-regular file: {name}")
            continue
        if (name in required or name.startswith(("Art/", "docs/"))) and not path.stat().st_size:
            problems.append(f"Empty file: {name}")
            continue
        try:
            if path.suffix == ".md":
                if name == "README.md" and re.search(r"[\u3400-\u9fff]", path.read_text(encoding="utf-8")):
                    problems.append("Keep the main README in English. Use the Chinese guide for translations.")
                for target in local_links(path):
                    links += 1
                    if target not in paths:
                        problems.append(f"{name}: missing or miscapitalized link to {target}")
            elif path.suffix == ".json":
                data = json.loads(path.read_text(encoding="utf-8"))
                if name == "Art/Ensemble.json":
                    check_bank(data)
            elif path.suffix == ".sh" or name == "bandroom-studio/scripts/bandroom":
                if name != "Tests/support.sh" and mode != "100755":
                    problems.append(f"Set executable bit in Git: {name}")
                subprocess.run(["bash", "-n", "--", name], check=True)
            elif path.suffix == ".pdf":
                with path.open("rb") as stream:
                    if stream.read(5) != b"%PDF-":
                        raise ValueError("Expected a PDF file")
                if qpdf:
                    subprocess.run([qpdf, "--check", name], check=True, stdout=subprocess.DEVNULL)
        except (OSError, ValueError, TypeError, KeyError, subprocess.CalledProcessError) as exc:
            problems.append(f"{name}: {exc}")
    if problems:
        raise SystemExit("\n".join(problems))
    print(f"Checked {len(files)} files, {links} local links. PDF checks: "
          + ("qpdf" if qpdf else "header only (qpdf unavailable)"))


if __name__ == "__main__":
    main()
