import contextlib
import io
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from types import SimpleNamespace

import check_privacy
import package_release as release


class PackageReleaseTests(unittest.TestCase):
    def test_modern_disk_image_tool_is_selected_by_capability(self):
        for status, output, expected in [(0, b"USAGE --volumeName <name>", True),
                                          (1, b"unknown command", False)]:
            with patch.object(release.subprocess, "run", return_value=SimpleNamespace(returncode=status, stdout=output)):
                self.assertEqual(release.supports_diskutil_images(), expected)

    def test_local_api_notes_are_never_exported_even_when_force_tracked(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            subprocess.run(["git", "init", "-q", str(root)], check=True)
            release.configure_local_excludes(root)
            notes = root / "docs/protocol/WEB-API.md"
            notes.parent.mkdir(parents=True)
            notes.write_text("local protocol notes")
            subprocess.run(["git", "add", "-f", str(notes)], cwd=root, check=True)
            self.assertNotIn("docs/protocol/WEB-API.md", release.public_paths(root))
            self.assertTrue(check_privacy.path_findings("docs/protocol/WEB-API.md"))

    def test_fresh_checkout_excludes_local_artifacts_without_tracking_gitignore(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            subprocess.run(["git", "init", "-q", str(root)], check=True)
            release.configure_local_excludes(root)
            before = (root / ".git/info/exclude").read_text()
            release.configure_local_excludes(root)
            self.assertEqual(before, (root / ".git/info/exclude").read_text())
            (root / ".gitignore").write_text("fixture")
            (root / "build").mkdir()
            (root / "build/release.bin").write_text("fixture")
            self.assertEqual(release.public_paths(root), [])

    def test_source_list_respects_local_exclusions_without_committing_gitignore(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            subprocess.run(["git", "init", "-q", str(root)], check=True)
            (root / ".git/info/exclude").write_text("/.gitignore\n/.env\n/build/\n")
            for name in ["source.swift", ".gitignore", ".env"]:
                (root / name).write_text("fixture")
            (root / "build").mkdir()
            (root / "build/log.txt").write_text("fixture")
            self.assertEqual(release.public_paths(root), ["source.swift"])

    def test_binary_private_path_blocks_source_export(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "image.bin").write_bytes(b"\0\xff" + (check_privacy.HOME_PREFIX + "private-tester/file").encode())
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(RuntimeError):
                release.check_files(root, ["image.bin"], None)

    def app_fixture(self, root, app_version=("1.0-Beta", "3"), widget_version=("1.0-Beta", "3")):
        app = root / "FiberHomeCPEManager.app"
        specs = [
            (app, "FiberHomeCPEManager", app_version),
            (app / "Contents/PlugIns/FiberHomeCPEManagerWidget.appex", "FiberHomeCPEManagerWidget", widget_version),
        ]
        for component, executable, (short_version, build_version) in specs:
            (component / "Contents/MacOS").mkdir(parents=True)
            (component / "Contents/Info.plist").write_bytes(plistlib.dumps({
                "CFBundleExecutable": executable,
                "CFBundleShortVersionString": short_version,
                "CFBundleVersion": build_version,
            }))
            (component / "Contents/MacOS" / executable).write_bytes(b"\xcf\xfa\xed\xfe\0public-fixture")
        (app / "Contents/Resources").mkdir()
        for name in ["LICENSE", "NOTICE"]:
            (app / "Contents/Resources" / name).write_text("public fixture")
        return app

    @staticmethod
    def fake_tools(*args, **kwargs):
        if args[0] == "lipo":
            return b"arm64\n"
        if args[0] == "codesign" and "--display" in args:
            return plistlib.dumps({"com.apple.security.application-groups": ["group.local.fhcpem.app"]})
        return b""

    def test_mounted_app_audit_rejects_development_payload(self):
        with tempfile.TemporaryDirectory() as temporary:
            app = self.app_fixture(Path(temporary))
            (app / "Contents/Resources/debug.swift").write_text("fixture")
            with self.assertRaisesRegex(RuntimeError, "Development file"):
                release.audit_app(app, None, ["arm64"])

    def test_app_audit_checks_private_binary_strings(self):
        with tempfile.TemporaryDirectory() as temporary:
            app = self.app_fixture(Path(temporary))
            (app / "Contents/MacOS/FiberHomeCPEManager").write_bytes(b"\0private-fixture-token\0")
            plan = {"confirmed_exact_replacements": [{"match_regex": "private-fixture-token", "category": "fixture"}]}
            with self.assertRaisesRegex(RuntimeError, "Artifact privacy check failed"):
                release.audit_app(app, plan, ["arm64"])

    def test_firmware_protocol_material_is_allowed_only_when_unchanged(self):
        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", self.fake_tools):
            app = self.app_fixture(Path(temporary))
            material = app / "Contents/Resources/firmware-protocol.der"
            material.write_bytes((release.ROOT / "Sources/FHCPECore/Resources/firmware-protocol.der").read_bytes())
            self.assertGreater(release.audit_app(app, None, ["arm64"]), 0)
            material.write_bytes(b"unrecognized-key")
            with self.assertRaisesRegex(RuntimeError, "unexpected-key-material"):
                release.audit_app(app, None, ["arm64"])

    def test_wrong_architecture_cannot_be_packaged(self):
        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", return_value=b"wrong-architecture\n"):
            app = self.app_fixture(Path(temporary))
            with self.assertRaisesRegex(RuntimeError, "Incorrect release architectures"):
                release.audit_app(app, None, ["arm64"])

    def test_dsym_bundle_and_uppercase_dev_suffixes_are_rejected(self):
        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", self.fake_tools):
            app = self.app_fixture(Path(temporary))
            dwarf = app / "Contents/MacOS/FiberHomeCPEManager.dSYM/Contents/Resources/DWARF/FiberHomeCPEManager"
            dwarf.parent.mkdir(parents=True)
            dwarf.write_bytes(b"dwarf-data")
            with self.assertRaisesRegex(RuntimeError, "Development file"):
                release.audit_app(app, None, ["arm64"])

        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", self.fake_tools):
            app = self.app_fixture(Path(temporary))
            (app / "Contents/Resources/DEBUG.SWIFT").write_text("fixture")
            with self.assertRaisesRegex(RuntimeError, "Development file"):
                release.audit_app(app, None, ["arm64"])

        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", self.fake_tools):
            app = self.app_fixture(Path(temporary))
            (app / "Contents/Resources/EXTRA.DER").write_bytes(b"unexpected-der")
            with self.assertRaisesRegex(RuntimeError, "unexpected-key-material"):
                release.audit_app(app, None, ["arm64"])

    def test_version_and_app_group_parity_are_enforced_in_audit_app(self):
        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", self.fake_tools):
            app = self.app_fixture(Path(temporary), app_version=("1.0", "3"), widget_version=("1.1", "3"))
            with self.assertRaisesRegex(RuntimeError, "CFBundleShortVersionString mismatch"):
                release.audit_app(app, None, ["arm64"])

        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", self.fake_tools):
            app = self.app_fixture(Path(temporary), app_version=("1.0", "3"), widget_version=("1.0", "4"))
            with self.assertRaisesRegex(RuntimeError, "CFBundleVersion mismatch"):
                release.audit_app(app, None, ["arm64"])

        def mismatched_entitlements(*args, **kwargs):
            if args[0] == "lipo":
                return b"arm64\n"
            if args[0] == "codesign" and "--display" in args:
                target = str(args[-1])
                group = "group.local.fhcpem.widget" if target.endswith(".appex") else "group.local.fhcpem.app"
                return plistlib.dumps({"com.apple.security.application-groups": [group]})
            return b""

        with tempfile.TemporaryDirectory() as temporary, patch.object(release, "run", mismatched_entitlements):
            app = self.app_fixture(Path(temporary))
            with self.assertRaisesRegex(RuntimeError, "App Group entitlements mismatch"):
                release.audit_app(app, None, ["arm64"])

    def test_resolve_sdkroot_respects_caller_override(self):
        self.assertEqual(release.resolve_sdkroot({"SDKROOT": "/custom/MacOSX.sdk"}), "/custom/MacOSX.sdk")
        pinned = Path("/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk")
        if pinned.is_dir():
            self.assertEqual(
                release.resolve_sdkroot({"SDKROOT": "/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"}),
                str(pinned),
            )

    def test_unmount_falls_back_to_force_detach_and_preserves_original_error(self):
        calls = []

        def fake_run(*args, **kwargs):
            calls.append(args[:3])
            if args[0] == "diskutil" and args[1] == "eject":
                raise subprocess.CalledProcessError(1, args)
            if args[0] == "hdiutil" and args[1] == "detach":
                return b""
            return b""

        with patch.object(release, "run", fake_run):
            release.unmount_image(Path("/tmp/fake-mount"))
        self.assertEqual(calls, [("diskutil", "eject", Path("/tmp/fake-mount")),
                                 ("hdiutil", "detach", "-force")])

        def always_fail_unmount(*args, **kwargs):
            if args[0] in ("diskutil", "hdiutil") and args[1] in ("eject", "detach"):
                raise subprocess.CalledProcessError(1, args)
            return b""

        with tempfile.TemporaryDirectory() as temporary:
            work = Path(temporary)
            app = self.app_fixture(work / "src")
            dest = work / "out.dmg"
            with patch.object(release, "supports_diskutil_images", return_value=False), \
                 patch.object(release, "run", always_fail_unmount), \
                 contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaisesRegex(RuntimeError, "Missing Applications shortcut"):
                    release.package_image(work, app, dest, None, ["arm64"])

    def test_promote_app_replaces_existing_bundle_cleanly(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            staged = root / "work/FiberHomeCPEManager.app"
            (staged / "Contents").mkdir(parents=True)
            (staged / "Contents/marker.txt").write_text("new-version")
            destination = root / "output/FiberHomeCPEManager.app"
            (destination / "Contents").mkdir(parents=True)
            (destination / "Contents/marker.txt").write_text("old-version")
            release.promote_app(staged, destination)
            self.assertEqual((destination / "Contents/marker.txt").read_text(), "new-version")
            self.assertFalse((root / "output/.FiberHomeCPEManager.app.partial").exists())
            self.assertFalse((root / "output/.FiberHomeCPEManager.app.previous").exists())


if __name__ == "__main__":
    unittest.main()
