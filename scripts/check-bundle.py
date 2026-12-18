#!/usr/bin/env python3
"""Prepare links in a staged documentation kit and validate its offline files."""
import argparse
import html
import os
from pathlib import Path
import posixpath
import re
import subprocess
import sys
import tempfile
from urllib.parse import quote, unquote, urlsplit

REPO = Path(__file__).resolve().parents[1]
WEBSITE = "https://github.com/budlion/bandroom-studio"
CODE = {"Sources", "Tests", ".github", "scripts", "Bandroom.xcodeproj", "project.yml"}
# Follow the inline Markdown, HTML and fenced example conventions in the guides.
LINK = re.compile(
    r"(?P<code>^```.*?^```[^\n]*|^~~~.*?^~~~[^\n]*|`[^`\n]*`)"
    r"|\]\(\s*(?:<(?P<angle>[^>\n]+)>|(?P<md>[^)\s]+))"
    r"|(?P<attr>\b(?:href|src)\s*=\s*)(?:\"(?P<double>[^\"]*)\"|'(?P<single>[^']*)'|(?P<bare>[^\s>]+))",
    re.IGNORECASE | re.MULTILINE | re.DOTALL)


def commit_id(explicit):
    value = explicit or os.environ.get("GITHUB_SHA") or subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=REPO, text=True).strip()
    if not re.fullmatch(r"(?:[0-9a-f]{40}|[0-9a-f]{64})", value):
        raise ValueError("Supply a full commit SHA with --commit.")
    return value


def prepare(folder, source, sha):
    folder, source = folder.resolve(), source.resolve()
    if folder == source or source in folder.parents or folder in source.parents:
        raise ValueError("Use a staging directory separate from the source checkout.")
    if not folder.is_dir() or (folder / ".git").exists():
        raise ValueError("Expected an unpacked documentation folder, not a checkout.")
    files = {}
    for path in folder.rglob("*"):
        if path.is_symlink() or (path.is_file() and path.stat().st_nlink > 1):
            raise ValueError("Refusing linked files in the documentation folder.")
        files[path.relative_to(folder).as_posix()] = path
    edits, issues = {}, []
    checked = rewritten = 0

    def replace(match):
        nonlocal checked, rewritten
        if match.group("code") is not None:
            return match.group()
        group = match.lastgroup
        value = match.group(group)
        url = urlsplit(html.unescape(value) if match.group("attr") else value)
        if url.scheme or url.netloc or not url.path:
            return match.group()
        decoded = unquote(url.path)
        name = posixpath.normpath(posixpath.join(posixpath.dirname(page), decoded)
                                  if not decoded.startswith("/") else decoded.lstrip("/"))
        checked += 1
        if name == ".." or name.startswith("../") or "\\" in decoded or "\0" in decoded:
            issues.append(f"{page} points outside the kit — {value}")
            return match.group()
        if name in files or name == ".":
            if not decoded.startswith("/"):
                return match.group()
            result = quote(posixpath.relpath(name, posixpath.dirname(page) or "."))
        else:
            local = source / name
            is_code = name.split("/")[0] in CODE or (name.startswith("Art/") and name.endswith(".js"))
            if not is_code or not local.exists() or source not in local.resolve().parents:
                issues.append(f"{page} missing offline target — {value}")
                return match.group()
            kind = "tree" if local.is_dir() else "blob"
            result = f"{WEBSITE}/{kind}/{sha}/" + quote(name)
        rewritten += 1
        start = match.start(group) - match.start()
        end = match.end(group) - match.start()
        return match.group()[:start] + result + value[len(url.path):] + match.group()[end:]

    for page, path in files.items():
        if path.suffix.lower() not in {".md", ".html", ".htm"}:
            continue
        before = path.read_text(encoding="utf-8")
        after = LINK.sub(replace, before)
        if before != after:
            edits[path] = after
    if not any(name.lower().endswith((".md", ".htm", ".html")) for name in files):
        raise ValueError("No documentation found in the staging folder.")
    if issues:
        raise ValueError("\n".join(issues))
    for path, text in edits.items():
        path.write_text(text, encoding="utf-8")
    print(f"Checked {checked} local links. Rewrote {rewritten} links in {len(edits)} staged files.")


def self_test():
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        repo, kit = root / "sample", root / "kit"
        (repo / "Sources").mkdir(parents=True)
        (repo / "Sources/Opus.swift").touch()
        (kit / "docs").mkdir(parents=True)
        (kit / "docs/Example File.md").touch()
        page = kit / "docs/Guide.md"
        page.write_text('[code](../Sources/Opus.swift#L1)\n<a href="../Sources">Src</a>\n'
                        '[local](Example%20File.md) [web](https://example.com)\n'
                        '```\n[ignore](missing)\n```\n', encoding="utf-8")
        sha = "a" * 40
        before = page.read_bytes()
        bad = kit / "index.html"
        bad.write_text("<a href='docs/Missing.md'>Broken</a>", encoding="utf-8")
        for folder in (repo, kit):
            try:
                prepare(folder, repo, sha)
            except ValueError:
                continue
            raise AssertionError(folder)
        assert before == page.read_bytes()
        bad.write_text('<a href="docs/Guide.md">Open</a>', encoding="utf-8")
        prepare(kit, repo, sha)
        text = page.read_text(encoding="utf-8")
        assert f"/blob/{sha}/Sources/Opus.swift#L1" in text and f"/tree/{sha}/Sources" in text
        assert "[local](Example%20File.md)" in text and "[ignore](missing)" in text
        prepare(kit, repo, sha)
        assert text == page.read_text(encoding="utf-8")
    print("Documentation bundle checks passed their self-test.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, nargs="?")
    parser.add_argument("--commit", help="Full Git commit SHA (default GITHUB_SHA or HEAD)")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        return self_test()
    if not args.folder:
        parser.error("Pass a staged documentation folder.")
    prepare(args.folder, REPO, commit_id(args.commit))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
