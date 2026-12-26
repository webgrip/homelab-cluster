#!/usr/bin/env python3
"""Refuse a plaintext secret before it is written or committed.

Usage:
    guard_secrets.py             agent hook: one tool call as JSON on standard input
    guard_secrets.py FILE...     files on disk
    guard_secrets.py --staged    what the next commit adds or changes

Refused: a file whose name says it is decrypted, a SOPS file without
ciphertext, and content in which gitleaks (8.19 or later, on PATH or through
mise) finds a secret. gitleaks sees each file at its path in the repository
and uses that repository's .gitleaks.toml and .gitleaksignore. A value is
never printed.

Exit status: 0 nothing to refuse, 2 refused, with the reason on standard
error, 3 not everything could be checked. The agent hook never exits 3: it
warns and allows, because a broken scanner must not stop all work. A commit
hook or CI job must treat 3 as a failure.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

REFUSED, UNCHECKED = 2, 3
LEAKS_FOUND = 10
HOOK_SCAN_SECONDS = 30
COMMAND_SCAN_SECONDS = 600
MISE_SECONDS = 10
SUBMODULE = "160000"
DECRYPTED = re.compile(r"(?:^|[^a-z0-9])decrypted(?:[^a-z0-9]|$)", re.IGNORECASE)
SOPS_FILE = re.compile(r".\.sops\.(?:ya?ml|json|env|ini)$", re.IGNORECASE)
PATCH_START = "*** Begin Patch"
PATCH_TARGET = re.compile(r"\*\*\* (?:Add File|Update File|Move to): (.+)$")
PATCH_OTHER = re.compile(r"\*\*\* (?:Delete File|End Patch)")
PATH_FIELDS = ("file_path", "filePath", "path", "notebook_path")
CONTENT_FIELDS = ("content", "new_string", "newString", "new_source")
PATCH_FIELDS = ("command", "patchText", "patch", "input")
INSTEAD = (
    "Write a reference and keep the value out of files: follow the repository's own secrets "
    "convention, else keep the value in the vault and read it with an ExternalSecret."
)


class Unchecked(Exception):
    pass


def texts(source, fields):
    return [source[field] for field in fields if isinstance(source.get(field), str) and source[field]]


def patch_writes(patch):
    writes, path = {}, None
    for line in patch.splitlines():
        target = PATCH_TARGET.match(line)
        if target:
            moved = line.startswith("*** Move to: ")
            earlier = writes.pop(path, []) if moved else []
            path = target.group(1).strip()
            writes.setdefault(path, []).extend(earlier)
        elif PATCH_OTHER.match(line):
            path = None
        elif path is not None and line.startswith("+"):
            writes[path].append(line[1:])
    return {path: "\n".join(lines) for path, lines in writes.items()}


def event_writes(event):
    tool_input = event.get("tool_input") if isinstance(event, dict) else None
    if not isinstance(tool_input, dict):
        return {}
    writes = {}
    for patch in texts(tool_input, PATCH_FIELDS):
        if PATCH_START in patch:
            writes.update(patch_writes(patch))
    paths = texts(tool_input, PATH_FIELDS)
    if paths:
        edits = tool_input.get("edits")
        edits = [edit for edit in edits if isinstance(edit, dict)] if isinstance(edits, list) else []
        parts = texts(tool_input, CONTENT_FIELDS) + [part for edit in edits for part in texts(edit, CONTENT_FIELDS)]
        writes[paths[0]] = "\n".join(parts)
    cwd = event.get("cwd") if isinstance(event.get("cwd"), str) else ""
    return {
        os.path.abspath(os.path.join(cwd, path)): content.encode("utf-8", "surrogatepass")
        for path, content in writes.items()
    }


def file_writes(names):
    writes = {}
    for name in names:
        try:
            with open(name, "rb") as handle:
                writes[os.path.abspath(name)] = handle.read()
        except OSError as error:
            raise Unchecked(f"cannot read {name} ({error.strerror})") from error
    return writes


def git(*arguments):
    try:
        return subprocess.run(["git", *arguments], check=True, capture_output=True, stdin=subprocess.DEVNULL).stdout
    except subprocess.CalledProcessError as error:
        raise Unchecked(f"git {arguments[0]} failed: {error.stderr.decode(errors='replace').strip()}") from error
    except OSError as error:
        raise Unchecked(f"git could not run ({error})") from error


def staged_writes():
    root = os.fsdecode(git("rev-parse", "--show-toplevel")).rstrip("\n")
    listing = git("diff", "--cached", "--raw", "--no-abbrev", "--no-renames", "--diff-filter=d", "-z")
    fields = listing.split(b"\0")[:-1]
    writes = {}
    for entry, name in zip(fields[::2], fields[1::2]):
        _, mode, _, blob, _ = entry.decode().split(" ")
        if mode != SUBMODULE:
            writes[os.path.join(root, os.fsdecode(name))] = git("cat-file", "blob", blob)
    return writes


def name_refusals(writes):
    for path, content in writes.items():
        name = os.path.basename(path)
        if DECRYPTED.search(name):
            yield (
                f"{name} is a decrypted secret by its name. Plaintext never touches disk: "
                "read the value into a variable, or edit the encrypted file with 'sops'."
            )
        elif SOPS_FILE.search(name) and content.strip() and b"ENC[" not in content:
            yield f"{name} is a SOPS file and this content is not encrypted. Write it with 'sops', which encrypts on save."


def repository_of(path):
    directory = os.path.dirname(path)
    while True:
        if any(os.path.exists(os.path.join(directory, marker)) for marker in (".git", ".gitleaks.toml")):
            return directory
        parent = os.path.dirname(directory)
        if parent == directory:
            return None
        directory = parent


def gitleaks_program(root):
    found = shutil.which("gitleaks")
    if found or not shutil.which("mise"):
        return found
    try:
        answer = subprocess.run(
            ["mise", "which", "gitleaks"],
            cwd=root, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=MISE_SECONDS,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return answer.stdout.strip() if answer.returncode == 0 else None


def findings(report):
    try:
        with open(report, encoding="utf-8") as handle:
            found = [f"{leak['File']}:{leak['StartLine']} ({leak['RuleID']})" for leak in json.load(handle)]
    except (OSError, ValueError, KeyError, TypeError):
        found = []
    return ", ".join(sorted(set(found)))


def scan_refusal(root, writes, seconds):
    program = gitleaks_program(root)
    if not program:
        raise Unchecked("gitleaks is not on PATH or in mise, so plaintext was not scanned. Pin it in the repository's mise config.")
    with tempfile.TemporaryDirectory(prefix="guard-secrets-") as scratch:
        tree, report = os.path.join(scratch, "tree"), os.path.join(scratch, "report.json")
        for path, content in writes.items():
            target = os.path.join(tree, os.path.relpath(path, root or os.path.abspath(os.sep)))
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with open(target, "wb") as handle:
                handle.write(content)
        command = [
            program, "dir", ".", "--no-banner", "--redact", "--exit-code", str(LEAKS_FOUND),
            "--report-format", "json", "--report-path", report,
        ]
        for option, name in (("--config", ".gitleaks.toml"), ("--gitleaks-ignore-path", ".gitleaksignore")):
            if root and os.path.isfile(os.path.join(root, name)):
                command += [option, os.path.join(root, name)]
        try:
            status = subprocess.run(
                command, cwd=tree, capture_output=True, stdin=subprocess.DEVNULL, timeout=seconds,
            ).returncode
        except (OSError, subprocess.SubprocessError) as error:
            raise Unchecked(f"gitleaks could not run ({error}), so plaintext was not scanned") from error
        if status == LEAKS_FOUND:
            where = findings(report) or ", ".join(sorted(os.path.basename(path) for path in writes))
            return f"gitleaks found what looks like a plaintext secret: {where}. {INSTEAD}"
        if status != 0:
            raise Unchecked(
                f"gitleaks exited {status} without a finding, so plaintext was not scanned. "
                "Run 'gitleaks version' by hand to see why."
            )
    return None


def inspect(writes, seconds):
    refusals, unchecked, repositories = list(name_refusals(writes)), [], {}
    for path, content in writes.items():
        if content:
            repositories.setdefault(repository_of(path), {})[path] = content
    for root, owned in repositories.items():
        try:
            refusal = scan_refusal(root, owned, seconds)
        except Unchecked as reason:
            unchecked.append(str(reason))
            continue
        if refusal:
            refusals.append(refusal)
    return refusals, unchecked


def tell(refusals, unchecked):
    for refusal in refusals:
        print(f"BLOCKED: {refusal}", file=sys.stderr)
    for reason in unchecked:
        print(f"guard-secrets: {reason}", file=sys.stderr)


def run_hook():
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return 0
    refusals, unchecked = inspect(event_writes(event), HOOK_SCAN_SECONDS)
    tell(refusals, unchecked)
    return REFUSED if refusals else 0


def run_command(arguments):
    try:
        writes = staged_writes() if arguments == ["--staged"] else file_writes(arguments)
    except Unchecked as reason:
        tell([], [str(reason)])
        return UNCHECKED
    refusals, unchecked = inspect(writes, COMMAND_SCAN_SECONDS)
    tell(refusals, unchecked)
    return REFUSED if refusals else UNCHECKED if unchecked else 0


def main(arguments):
    if arguments[:1] == ["--"]:
        return run_command(arguments[1:])
    if arguments == ["--staged"] or (arguments and not arguments[0].startswith("-")):
        return run_command(arguments)
    if arguments or sys.stdin.isatty():
        print(__doc__, file=sys.stderr)
        return 0 if arguments in (["--help"], ["-h"]) else UNCHECKED
    return run_hook()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
