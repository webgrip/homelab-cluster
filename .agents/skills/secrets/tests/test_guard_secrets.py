import json
import os
import random
import shutil
import string
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SKILL = Path(__file__).resolve().parent.parent
GUARD = SKILL / "scripts" / "guard_secrets.py"
ADAPTER = SKILL / "assets" / "opencode_guard.js"
GIT_ONLY = "git-only"
FAKES = {
    "clean": ("gitleaks", "exit 0"),
    "finds": ("gitleaks", 'while [ $# -gt 0 ]; do [ "$1" = "--exit-code" ] && exit "$2"; shift; done; exit 1'),
    "broken": ("gitleaks", "echo 'mise ERROR No version is set for shim: gitleaks' >&2; exit 1"),
    "mise": ("mise", '[ "$1 $2" = "which gitleaks" ] && echo "$FAKES/finds/gitleaks"'),
    "mise-without": ("mise", "exit 1"),
}


def real_gitleaks():
    found = shutil.which("gitleaks")
    if not found and shutil.which("mise"):
        found = subprocess.run(["mise", "which", "gitleaks"], capture_output=True, text=True, cwd=SKILL).stdout.strip()
    works = found and subprocess.run([found, "dir", "--help"], capture_output=True).returncode == 0
    return found if works else None


REAL = real_gitleaks()


def token():
    return "ghp_" + "".join(random.choice(string.ascii_letters + string.digits) for _ in range(36))


class GuardCase(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.scratch = Path(scratch.name)
        self.repo = self.scratch / "repo"
        self.repo.mkdir()
        self.bin = {GIT_ONLY: self.scratch / "bin" / GIT_ONLY}
        self.bin[GIT_ONLY].mkdir(parents=True)
        for name, (program, script) in FAKES.items():
            folder = self.scratch / "bin" / name
            folder.mkdir()
            (folder / program).write_text(f"#!/bin/sh\nFAKES={self.scratch}/bin\n{script}\n")
            (folder / program).chmod(0o755)
            self.bin[name] = folder
        for folder in self.bin.values():
            (folder / "git").symlink_to(shutil.which("git"))
        self.git("init", "-q")

    def git(self, *arguments):
        subprocess.run(["git", "-C", str(self.repo), "-c", "user.name=t", "-c", "user.email=t@example.com", *arguments], check=True, capture_output=True)

    def path(self, scanner):
        return str(Path(REAL).parent) + os.pathsep + str(self.bin[GIT_ONLY]) if scanner == "real" else str(self.bin[scanner])

    def guard(self, *arguments, scanner="clean", stdin=""):
        return subprocess.run(
            [sys.executable, str(GUARD), *map(str, arguments)],
            input=stdin, capture_output=True, text=True, cwd=self.repo, env={"PATH": self.path(scanner)},
        )

    def hook(self, tool_input, scanner="clean", cwd=None, tool="Write"):
        event = {"tool_name": tool, "cwd": str(cwd or self.repo), "tool_input": tool_input}
        return self.guard(scanner=scanner, stdin=json.dumps(event))

    def write(self, name, content):
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        return path

    def assertRefused(self, result, reason):
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("BLOCKED: ", result.stderr)
        self.assertIn(reason, result.stderr)

    def assertSilent(self, result):
        self.assertEqual((result.returncode, result.stderr), (0, ""))


class HookTest(GuardCase):
    def test_decrypted_names(self):
        for name in ("secrets.decrypted.yaml", "app.yaml.decrypted", "decrypted~app.yaml", "app-Decrypted.env"):
            with self.subTest(name):
                self.assertRefused(self.hook({"file_path": name, "content": "x"}), "decrypted secret")

    def test_code_about_decryption_is_not_a_decrypted_file(self):
        for name in ("isDecrypted.ts", "decryptedPayload.go", "undecrypted.md"):
            with self.subTest(name):
                self.assertSilent(self.hook({"file_path": name, "content": "x"}))

    def test_sops_file_must_hold_ciphertext(self):
        for name in ("a.sops.yaml", "a.sops.yml", "a.sops.json", "a.sops.env"):
            with self.subTest(name):
                self.assertRefused(self.hook({"file_path": name, "content": "password: hunter2"}), "not encrypted")
        self.assertRefused(self.hook({"file_path": "a.sops.yaml", "new_string": "token: abc"}, tool="Edit"), "not encrypted")
        self.assertSilent(self.hook({"file_path": "a.sops.yaml", "content": "password: ENC[AES256,data:x]"}))

    def test_sops_configuration_is_plain_by_design(self):
        self.assertSilent(self.hook({"file_path": ".sops.yaml", "content": "creation_rules: []"}))

    def test_every_shape_of_new_content_is_scanned(self):
        patch = "*** Begin Patch\n*** Update File: a.ts\n@@\n-old\n+new\n*** End Patch\n"
        shapes = (
            {"file_path": "a.ts", "content": "x"},
            {"file_path": "a.ts", "old_string": "x", "new_string": "y"},
            {"file_path": "a.ts", "edits": [{"old_string": "x", "new_string": "y"}]},
            {"notebook_path": "a.ipynb", "new_source": "x"},
            {"filePath": "a.ts", "content": "x"},
            {"filePath": "a.ts", "oldString": "x", "newString": "y"},
            {"command": patch},
            {"patchText": patch},
        )
        for shape in shapes:
            with self.subTest(shape):
                self.assertRefused(self.hook(shape, scanner="finds"), "gitleaks found")

    def test_patch_names_and_added_lines_count(self):
        def patch(body):
            return self.hook({"command": f"*** Begin Patch\n{body}\n*** End Patch\n"}, tool="apply_patch")
        self.assertRefused(patch("*** Add File: ok.md\n+x\n*** Add File: b.sops.yaml\n+password: hunter2"), "b.sops.yaml")
        self.assertRefused(patch("*** Update File: a.yaml\n*** Move to: a.decrypted.yaml\n@@\n-x\n+y"), "decrypted secret")
        self.assertSilent(patch("*** Delete File: a.decrypted.yaml"))
        self.assertSilent(patch("*** Update File: a.sops.yaml\n@@\n-password: hunter2"))

    def test_nothing_to_judge_is_allowed(self):
        self.assertSilent(self.hook({}))
        self.assertSilent(self.hook({"command": "ls"}, scanner="finds", tool="Bash"))
        self.assertSilent(self.hook({"file_path": "a.ts", "old_string": "x", "new_string": ""}, scanner="finds"))
        for stdin in ("not json", "[1, 2]", '{"tool_input": "x"}'):
            self.assertSilent(self.guard(stdin=stdin, scanner="finds"))

    def test_scanner_from_mise(self):
        self.assertRefused(self.hook({"file_path": "a.ts", "content": "x"}, scanner="mise"), "gitleaks found")

    def test_failing_scanner_warns_and_allows(self):
        for scanner, reason in (("broken", "exited 1 without a finding"), (GIT_ONLY, "not on PATH or in mise"), ("mise-without", "not on PATH or in mise")):
            with self.subTest(scanner):
                result = self.hook({"file_path": "a.ts", "content": "x"}, scanner=scanner)
                self.assertEqual(result.returncode, 0)
                self.assertIn(reason, result.stderr)

    def test_failing_scanner_leaves_the_name_rules_in_force(self):
        self.assertRefused(self.hook({"file_path": "a.sops.yaml", "content": "x: y"}, scanner=GIT_ONLY), "not encrypted")


class CommandTest(GuardCase):
    def test_files(self):
        clean, plain = self.write("a.ts", "x"), self.write("b.sops.yaml", "password: hunter2")
        self.assertSilent(self.guard(clean))
        self.assertRefused(self.guard(clean, plain), "b.sops.yaml")
        self.assertRefused(self.guard("--", clean, scanner="finds"), "gitleaks found")

    def test_staged_content_counts_not_the_working_tree(self):
        self.write("a.sops.yaml", "password: hunter2")
        self.git("add", "a.sops.yaml")
        self.write("a.sops.yaml", "password: ENC[x]")
        self.assertRefused(self.guard("--staged"), "a.sops.yaml")
        self.git("add", "a.sops.yaml")
        self.assertSilent(self.guard("--staged"))

    def test_staged_from_a_subfolder_with_odd_names_and_renames(self):
        self.write("deep/ä b.yaml", "x: y")
        self.git("add", ".")
        self.git("commit", "-qm", "x")
        self.git("mv", "deep/ä b.yaml", "deep/ä b.decrypted.yaml")
        result = subprocess.run(
            [sys.executable, str(GUARD), "--staged"],
            capture_output=True, text=True, cwd=self.repo / "deep", env={"PATH": self.path("clean"), "LC_ALL": "C.UTF-8"},
        )
        self.assertRefused(result, "decrypted secret")

    def test_removing_a_plaintext_file_is_allowed(self):
        self.write("a.decrypted.yaml", "x")
        self.git("add", ".")
        self.git("commit", "-qm", "x")
        self.git("rm", "-q", "a.decrypted.yaml")
        self.assertSilent(self.guard("--staged"))

    def test_an_incomplete_check_is_not_a_pass(self):
        path = self.write("a.ts", "x")
        for scanner in ("broken", GIT_ONLY):
            self.assertEqual(self.guard(path, scanner=scanner).returncode, 3)
        self.assertEqual(self.guard("missing.ts").returncode, 3)
        self.assertEqual(self.guard("--stagd").returncode, 3)
        shutil.rmtree(self.repo / ".git")
        self.assertEqual(self.guard("--staged").returncode, 3)

    def test_a_commit_hook_stops_the_commit(self):
        hook = self.repo / ".git" / "hooks" / "pre-commit"
        hook.parent.mkdir(exist_ok=True)
        hook.write_text(f'#!/bin/sh\nPATH={self.path("clean")} exec {sys.executable} "{GUARD}" --staged\n')
        hook.chmod(0o755)
        self.write("a.sops.yaml", "password: hunter2")
        self.git("add", ".")
        with self.assertRaises(subprocess.CalledProcessError):
            self.git("commit", "-m", "x")
        self.write("a.sops.yaml", "password: ENC[x]")
        self.git("add", ".")
        self.git("commit", "-m", "x")


@unittest.skipUnless(REAL, "no working gitleaks on PATH or in mise")
class RealScannerTest(GuardCase):
    def allowlist(self, pattern):
        self.write(".gitleaks.toml", f"[extend]\nuseDefault = true\n\n[allowlist]\npaths = ['''{pattern}''']\n")

    def test_finding_names_the_place_and_never_the_value(self):
        value = token()
        result = self.hook({"file_path": str(self.repo / "src/client.ts"), "content": f'\nconst token = "{value}"'}, scanner="real")
        self.assertRefused(result, "src/client.ts:2 (github-pat)")
        self.assertNotIn(value, result.stderr)

    def test_allowlist_paths_match_from_the_repository_root(self):
        content = f'token = "{token()}"'
        inside = {"file_path": str(self.repo / "test/fixtures/a.txt"), "content": content}
        self.assertRefused(self.hook(inside, scanner="real"), "gitleaks found")
        for pattern in ("^test/fixtures/", "(^|/)test/fixtures/"):
            self.allowlist(pattern)
            self.assertSilent(self.hook(inside, scanner="real"))
            self.assertRefused(self.hook({"file_path": str(self.repo / "src/a.ts"), "content": content}, scanner="real"), "gitleaks found")

    def test_ignore_file_counts(self):
        path = self.write("src/a.ts", f'token = "{token()}"')
        self.assertRefused(self.guard(path, scanner="real"), "src/a.ts:1")
        self.write(".gitleaksignore", "src/a.ts:github-pat:1\n")
        self.assertSilent(self.guard(path, scanner="real"))

    def test_staged_finding_and_clean_commit(self):
        self.write("a.ts", f'token = "{token()}"')
        self.write("b.ts", "const token = process.env.TOKEN")
        self.git("add", ".")
        self.assertRefused(self.guard("--staged", scanner="real"), "a.ts:1 (github-pat)")
        self.git("rm", "-q", "--cached", "a.ts")
        self.assertSilent(self.guard("--staged", scanner="real"))


@unittest.skipUnless(shutil.which("node"), "no node")
class OpencodeAdapterTest(GuardCase):
    def call(self, tool, arguments, scanner="clean"):
        script = (
            f"const {{ GuardSecrets }} = await import({json.dumps(ADAPTER.as_uri())});"
            f"const hooks = await GuardSecrets({{ directory: {json.dumps(str(self.repo))} }});"
            f"try {{ await hooks['tool.execute.before']({{ tool: {json.dumps(tool)} }}, {{ args: {json.dumps(arguments)} }}); }}"
            "catch (error) { console.error(error.message); process.exit(2); }"
        )
        (self.bin[scanner] / "python3").symlink_to(sys.executable)
        node = shutil.which("node")
        return subprocess.run([node, "--no-warnings", "--input-type=module", "-e", script], capture_output=True, text=True, env={"PATH": self.path(scanner)})

    def test_refusal_reaches_opencode(self):
        self.assertRefused(self.call("write", {"filePath": "a.sops.yaml", "content": "password: hunter2"}), "not encrypted")

    def test_clean_write_passes(self):
        self.assertSilent(self.call("edit", {"filePath": "a.ts", "oldString": "x", "newString": "y"}))

    def test_reading_is_left_alone(self):
        self.assertSilent(self.call("read", {"filePath": "a.decrypted.yaml"}, scanner="finds"))


if __name__ == "__main__":
    unittest.main()
