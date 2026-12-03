#!/usr/bin/env python3
"""Check publishable files without printing private values.

An optional external plan adds exact, locally held denylist patterns. No plan or
captured device data belongs in this repository. --history scans every Git object,
including unreachable objects and snapshots outside ordinary branch history.
"""
import argparse
import json
from pathlib import Path
import re
import struct
import subprocess
import zlib


HOME_PREFIX = "/" + "Users/"
PERSONAL_HOME = re.compile(re.escape(HOME_PREFIX) + r"(?!example/|developer/|USERNAME/|<)[A-Za-z0-9_.-]+/")
CREDENTIAL = re.compile(r"\bCPE_PASS\s*=\s*(?:(['\"])([^'\"\n]*)\1|([^\s'\"`#;]+))")
PLACEHOLDERS = {"", "…", "...", "example-password", "your-password", "change-me", "<password>", "<your-password>"}


def is_local_api_path(path):
    return tuple(part.lower() for part in Path(path).parts[:2]) == ("docs", "protocol")


def is_allowed_ignored_path(path):
    p = Path(path)
    if path == ".gitignore" or p.name == ".DS_Store" or "__pycache__" in p.parts:
        return True
    if p.suffix.lower() in {".pyc", ".pyo", ".pyd"}:
        return True
    return bool(p.parts) and p.parts[0] in {".build", "build", "render", ".swiftpm", ".worktrees"}


def _is_literal_credential(value):
    stripped = value.strip()
    if stripped.lower() in PLACEHOLDERS or "$" in stripped:
        return False
    if stripped.startswith("<") and stripped.endswith(">"):
        return False
    return True


def text_findings(data, plan=None):
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return []
    if "\0" in text:
        return []
    result = []
    if PERSONAL_HOME.search(text):
        result.append("personal-home-path")
    if any(
        _is_literal_credential(m.group(2) if m.group(1) is not None else m.group(3))
        for m in CREDENTIAL.finditer(text)
    ):
        result.append("literal-test-credential")
    if plan:
        for item in plan.get("confirmed_exact_replacements", []):
            if re.search(item["match_regex"], text):
                result.append("private-value:" + item["category"])
        for item in plan.get("identity_field_replacements", []):
            if item["original"] in text:
                result.append("private-git-identity")
    return sorted(set(result))


def embedded_text(data):
    """Read PNG text metadata, including compressed text inside an ICNS container."""
    if data.startswith(b"icns") and len(data) >= 8:
        at = 8
        while at + 8 <= len(data):
            size = int.from_bytes(data[at + 4:at + 8], "big")
            if size < 8 or at + size > len(data):
                break
            yield from embedded_text(data[at + 8:at + size])
            at += size
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        return
    at = 8
    while at + 12 <= len(data):
        size = struct.unpack_from(">I", data, at)[0]
        kind = data[at + 4:at + 8]
        body = data[at + 8:at + 8 + size]
        if at + 12 + size > len(data):
            break
        try:
            if kind == b"tEXt":
                yield body.replace(b"\0", b"\n")
            elif kind == b"zTXt":
                _, rest = body.split(b"\0", 1)
                if not rest or rest[0] != 0:
                    raise ValueError("unsupported zTXt compression method")
                yield zlib.decompress(rest[1:])
            elif kind == b"iTXt":
                _, rest = body.split(b"\0", 1)
                if len(rest) < 2:
                    raise ValueError("truncated iTXt header")
                flag, method = rest[0], rest[1]
                _, _, text = rest[2:].split(b"\0", 2)
                if flag == 1:
                    if method != 0:
                        raise ValueError("unsupported iTXt compression method")
                    yield zlib.decompress(text)
                elif flag == 0:
                    yield text
                else:
                    raise ValueError("invalid iTXt compression flag")
        except (ValueError, zlib.error):
            # A malformed metadata chunk cannot be declared clean.
            yield b"privacy-invalid-image-metadata"
        at += 12 + size


def payload_findings(data, plan=None):
    """Scan binary string tables too; NUL bytes must not bypass artifact checks."""
    result = []
    for payload in [data, *embedded_text(data)]:
        if payload == b"privacy-invalid-image-metadata":
            result.append("invalid-image-text-metadata")
            continue
        normalized = payload.decode("utf-8", errors="ignore").replace("\0", "\n").encode()
        result.extend(text_findings(normalized, plan))
    return sorted(set(result))


def path_findings(path):
    p = Path(path)
    name = p.name.lower()
    if is_local_api_path(path):
        return ["local-api-document-must-not-sync"]
    if name == ".gitignore":
        return ["gitignore-must-remain-local"]
    if name.startswith(".env") and name != ".env.example":
        return ["private-environment-file"]
    if p.suffix.lower() in {".har", ".pcap", ".pcapng", ".docx", ".patch", ".diff", ".dmg", ".zip", ".tgz"}:
        return ["raw-capture-or-private-document"]
    if p.suffix.lower() in {".pem", ".key", ".p12", ".pfx", ".keychain", ".keychain-db", ".mobileprovision"}:
        return ["private-key-or-signing-material"]
    if name.startswith("reference-") and p.suffix.lower() in {".png", ".jpg", ".jpeg"}:
        return ["raw-reference-image"]
    return []


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], check=True,
                          capture_output=True).stdout


def scan_workspace(root, plan=None):
    findings = []
    tracked = set(git(root, "ls-files", "-z").decode().split("\0")) - {""}
    working = set(git(root, "ls-files", "-co", "--exclude-standard", "-z").decode().split("\0")) - {""}
    for name in sorted(working):
        path = root / name
        if path.is_symlink():
            findings.append((name, "unexpected-source-symlink"))
            continue
        if not path.is_file():
            continue
        for kind in path_findings(name):
            # .gitignore may exist locally, but may never be in the index.
            if kind != "gitignore-must-remain-local" or name in tracked:
                findings.append((name, kind))
        for kind in payload_findings(path.read_bytes(), plan):
            findings.append((name, kind))
    ignored = set(git(root, "ls-files", "--others", "--ignored", "--exclude-standard", "-z").decode().split("\0")) - {""}
    for name in sorted(ignored):
        if is_allowed_ignored_path(name):
            continue
        path = root / name
        if is_local_api_path(name) and path.suffix.lower() == ".md":
            if path.is_file():
                for kind in payload_findings(path.read_bytes(), plan):
                    findings.append((name, kind))
            continue
        if path.is_file():
            findings.append((name, "ignored-file-outside-build-roots"))
    return working, findings


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--history", action="store_true")
    parser.add_argument("--private-plan", type=Path, help="External private audit plan; never commit this file")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    plan = json.loads(args.private_plan.read_text()) if args.private_plan else None
    working, findings = scan_workspace(root, plan)
    objects_checked = 0
    if args.history:
        inventory = git(root, "cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)")
        for line in inventory.decode().splitlines():
            oid, kind = line.split()
            if kind in {"blob", "commit", "tag"}:
                objects_checked += 1
                for finding in payload_findings(git(root, "cat-file", kind, oid), plan):
                    findings.append(("object:" + oid, finding))
            elif kind == "tree":
                for entry in git(root, "ls-tree", "-r", "-z", oid).split(b"\0"):
                    if entry:
                        name = entry.split(b"\t", 1)[1].decode("utf-8", errors="replace")
                        for finding in path_findings(name):
                            findings.append(("tree:" + oid, finding))
    for path, kind in findings:
        print(f"FAIL {path}: {kind}")
    print(f"Privacy check: {len(working)} working paths, {objects_checked} text objects, {len(findings)} findings")
    return 1 if findings else 0


if __name__ == "__main__":
    raise SystemExit(main())
