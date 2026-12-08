"""Tests for scripts/lib/snapshot_tools.py."""

from __future__ import annotations

import io
import json
import tempfile
import unittest
from pathlib import Path

import snapshot_tools


class FilterDconfTest(unittest.TestCase):
    def test_drops_filechooser_and_gthumb_runtime_keys(self) -> None:
        source = io.StringIO(
            "[org/gnome/portal/filechooser/gtk]\n"
            "last-folder=/home/alice/projects\n"
            "[org/gnome/gthumb]\n"
            "startup-current-file=/home/alice/pictures/a.jpg\n"
            "startup-location=/home/alice/pictures\n"
            "session-current-file=/home/alice/pictures/b.jpg\n"
            "session-location=/home/alice/pictures\n"
            "max-thumb-size=256\n"
            "[org/gnome/gthumb/browser]\n"
            "startup-location=/home/alice/pictures\n"
            "sort-type=file::mtime\n"
            "[org/gnome/desktop/interface]\n"
            "clock-format='24h'\n"
        )
        destination = io.StringIO()

        snapshot_tools.filter_dconf(source, destination)

        lines = destination.getvalue().splitlines()
        self.assertNotIn("[org/gnome/portal/filechooser/gtk]", lines)
        self.assertNotIn("last-folder=/home/alice/projects", lines)
        self.assertIn("[org/gnome/gthumb]", lines)
        self.assertIn("max-thumb-size=256", lines)
        self.assertIn("sort-type=file::mtime", lines)
        self.assertIn("[org/gnome/desktop/interface]", lines)
        self.assertIn("clock-format='24h'", lines)
        for dropped in (
            "startup-current-file=/home/alice/pictures/a.jpg",
            "startup-location=/home/alice/pictures",
            "session-current-file=/home/alice/pictures/b.jpg",
            "session-location=/home/alice/pictures",
        ):
            self.assertNotIn(dropped, lines)

    def test_keeps_runtime_named_keys_outside_gthumb(self) -> None:
        source = io.StringIO(
            "[org/example/app]\nstartup-location=/home/alice\n"
        )
        destination = io.StringIO()

        snapshot_tools.filter_dconf(source, destination)

        self.assertEqual(
            destination.getvalue(),
            "[org/example/app]\nstartup-location=/home/alice\n",
        )


class ExportBunTest(unittest.TestCase):
    def _write_package(self, root: Path) -> Path:
        path = root / "package.json"
        path.write_text(
            json.dumps(
                {
                    "dependencies": {"b": "2.0.0", "a": "1.0.0"},
                    "devDependencies": {"c": "3.0.0"},
                    "optionalDependencies": {"@oh-my-pi/pi-coding-agent": "0.0.1"},
                }
            ),
            encoding="utf-8",
        )
        return path

    def test_exports_sorted_name_at_version_lines(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            output = root / "bun.txt"

            snapshot_tools.export_bun(self._write_package(root), output)

            self.assertEqual(
                output.read_text(encoding="utf-8"),
                "@oh-my-pi/pi-coding-agent@0.0.1\na@1.0.0\nb@2.0.0\nc@3.0.0\n",
            )

    def test_omp_version_override_replaces_in_one_pass(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            output = root / "bun.txt"

            snapshot_tools.export_bun(
                self._write_package(root), output, omp_version="9.9.9"
            )

            lines = output.read_text(encoding="utf-8").splitlines()
            self.assertIn("@oh-my-pi/pi-coding-agent@9.9.9", lines)
            self.assertEqual(
                sum(line.startswith("@oh-my-pi/pi-coding-agent@") for line in lines),
                1,
            )


class SanitizePiTest(unittest.TestCase):
    def test_strips_device_id_and_keeps_utf8_content(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            settings = Path(tmp) / "settings.json"
            settings.write_text(
                json.dumps(
                    {"deviceId": "machine-id", "provider": "智谱", "level": 2},
                    ensure_ascii=False,
                ),
                encoding="utf-8",
            )

            snapshot_tools.sanitize_pi(settings)

            text = settings.read_text(encoding="utf-8")
            self.assertNotIn("deviceId", text)
            self.assertIn("智谱", text)
            self.assertTrue(text.endswith("\n"))
            self.assertEqual(json.loads(text), {"provider": "智谱", "level": 2})
            self.assertIn('\n  "provider"', text)


class SanitizeZenTest(unittest.TestCase):
    def test_filters_prefs_and_normalizes_profiles(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            profile = root / ".config/zen/abc.Default (release)"
            profile.mkdir(parents=True)
            prefs = profile / "prefs.js"
            prefs.write_text(
                '// Mozilla User Preferences\n'
                'user_pref("zen.view.use-single-toolbar", true);\n'
                'user_pref("media.eme.enabled", true);\n'
                'user_pref("browser.startup.homepage", "https://example.com");\n'
                'user_pref("toolkit.telemetry.pioneerId", "abc");\n'
                'stray line\n',
                encoding="utf-8",
            )
            profiles = root / ".config/zen/profiles.ini"
            profiles.write_text(
                "[General]\n"
                "StartWithLastProfile=1\n"
                "Version=2\n"
                "\n"
                "[Profile1]\n"
                "Name=old\n"
                "IsRelative=1\n"
                "Path=old.profile\n"
                "\n"
                "[Profile0]\n"
                "Name=Default (release)\n"
                "IsRelative=1\n"
                "Path=abc.Default (release)\n"
                "Default=1\n",
                encoding="utf-8",
            )

            snapshot_tools.sanitize_zen(root)

            self.assertEqual(
                prefs.read_text(encoding="utf-8"),
                snapshot_tools.ZEN_PREFS_HEADER
                + 'user_pref("zen.view.use-single-toolbar", true);\n'
                + 'user_pref("media.eme.enabled", true);\n',
            )
            self.assertEqual(
                profiles.read_text(encoding="utf-8"),
                "[General]\n"
                "StartWithLastProfile=1\n"
                "Version=2\n"
                "\n"
                "[Profile0]\n"
                "Name=Default (release)\n"
                "IsRelative=1\n"
                "Path=abc.Default (release)\n"
                "Default=1\n",
            )

    def test_missing_zen_tree_is_a_no_op(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            snapshot_tools.sanitize_zen(Path(tmp))

    def test_profiles_without_profile0_is_an_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            zen = root / ".config/zen"
            zen.mkdir(parents=True)
            (zen / "profiles.ini").write_text(
                "[General]\nVersion=2\n", encoding="utf-8"
            )

            with self.assertRaises(SystemExit):
                snapshot_tools.sanitize_zen(root)


class RewriteHomeTest(unittest.TestCase):
    def test_rewrites_text_skips_dictionaries_and_binaries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "home" / "bob"
            app = target / ".config/app"
            app.mkdir(parents=True)
            config = app / "config.txt"
            config.write_text("exec /home/alice/bin/tool\n", encoding="utf-8")
            binary = app / "blob.bin"
            binary.write_bytes(b"\0/home/alice/bin/tool")
            dict_dir = target / ".config/koreader/data/dict"
            dict_dir.mkdir(parents=True)
            definition = dict_dir / "words.txt"
            definition.write_text("/home/alice is a dictionary path\n", encoding="utf-8")
            outside = Path(tmp) / "outside.txt"
            outside.write_text("/home/alice\n", encoding="utf-8")
            # A directory symlink to the dictionary must be skipped by resolved path.
            alias = target / ".config/alias"
            alias.symlink_to(dict_dir, target_is_directory=True)
            manifest = Path(tmp) / "manifest.txt"
            manifest.write_text(
                "# managed paths\n"
                ".config/app\n"
                ".config/koreader/data/dict\n"
                ".config/alias\n"
                "\n",
                encoding="utf-8",
            )

            snapshot_tools.rewrite_home(target, "/home/alice", manifest)

            self.assertEqual(
                config.read_text(encoding="utf-8"),
                "exec " + str(target) + "/bin/tool\n",
            )
            self.assertEqual(binary.read_bytes(), b"\0/home/alice/bin/tool")
            self.assertEqual(
                definition.read_text(encoding="utf-8"),
                "/home/alice is a dictionary path\n",
            )
            self.assertEqual(outside.read_text(encoding="utf-8"), "/home/alice\n")

    def test_skips_symlinked_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "home" / "bob"
            app = target / ".config/app"
            app.mkdir(parents=True)
            real = app / "real.conf"
            real.write_text("/home/alice\n", encoding="utf-8")
            link = app / "link.conf"
            link.symlink_to(real)
            manifest = Path(tmp) / "manifest.txt"
            manifest.write_text(".config/app\n", encoding="utf-8")

            snapshot_tools.rewrite_home(target, "/home/alice", manifest)

            self.assertTrue(link.is_symlink())
            self.assertEqual(real.read_text(encoding="utf-8"), str(target) + "\n")


if __name__ == "__main__":
    unittest.main()
