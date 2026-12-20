import io
import sys
import unittest
from pathlib import Path
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import validate_android_bundle as bundle


class AndroidBundleTests(unittest.TestCase):
    def setUp(self):
        self.files = {
            "base/assets/project.binary": b"ECFG",
            "base/assets/.godot/extension_list.cfg": b"res://casino_native/casino.gdextension\n",
            "base/assets/casino_native/casino.gdextension": b"[libraries]",
            "base/assets/menu.tscn.remap": b'[remap]\npath="res://.godot/exported/menu.scn"',
            "base/assets/.godot/exported/menu.scn": b"RSRC",
            "base/assets/game.tscn": b"[gd_scene]",
            "base/assets/social.es.translation": b"RSRC",
        }
        for abi in ("arm64-v8a", "armeabi-v7a"):
            for lib in ("libgodot_android.so", "libplaytable_casino.so"):
                self.files[f"base/lib/{abi}/{lib}"] = b"\x7fELF"

    def errors(self):
        data = io.BytesIO()
        with ZipFile(data, "w") as archive:
            for name, payload in self.files.items():
                archive.writestr(name, payload)
        with ZipFile(data) as archive:
            return bundle.check(archive, ["menu.tscn", "game.tscn"], ["social.es.translation"])

    def test_direct_and_remapped_scenes(self):
        self.assertEqual([], self.errors())

    def test_no_required_entry_can_be_missing_or_empty(self):
        for path in list(self.files):
            with self.subTest(path=path):
                original = self.files.pop(path)
                self.assertTrue(self.errors())
                self.files[path] = b""
                self.assertTrue(self.errors())
                self.files[path] = original

    def test_other_extension_cannot_replace_wallet(self):
        self.files["base/assets/.godot/extension_list.cfg"] = b"res://other.gdextension"
        self.assertTrue(self.errors())

    def test_release_inventory_includes_the_social_games_and_locales(self):
        scenes, translations = bundle.inventory()
        self.assertIn("core/telas/MainMenu.tscn", scenes)
        self.assertIn("games/dados_blefe/Game.tscn", scenes)
        self.assertIn("games/stop/Game.tscn", scenes)
        self.assertGreaterEqual(len(scenes), 41)
        for locale in ("pt_BR", "en", "es"):
            self.assertIn(f"core/i18n/social.{locale}.translation", translations)
