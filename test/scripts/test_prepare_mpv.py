import hashlib
import io
import json
import sys
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import prepare_mpv as mpv


def metadata(data):
    return {"sha256": hashlib.sha256(data).hexdigest(), "size": len(data)}


class PrepareMpvTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.cache = Path(directory.name)

    def test_macos_reuses_the_verified_desktop_binary(self):
        binary = b"universal dylib"
        library = "libmpv.2.dylib"
        archive_name = "libmpv-darwin-universal.tar.gz"
        stream = io.BytesIO()
        with tarfile.open(mode="w:gz", fileobj=stream) as archive:
            entry = tarfile.TarInfo(f"mpv/{library}")
            entry.size = len(binary)
            archive.addfile(entry, io.BytesIO(binary))
        archive = stream.getvalue()
        target = {
            "root": "mpv", "asset": archive_name, **metadata(archive),
            "library": library, "runtimeFiles": {library: metadata(binary)},
        }
        manifest = json.dumps({
            "bundleVersion": mpv.VERSION,
            "repository": mpv.REPOSITORY,
            "targets": {"darwin/universal": target, "linux/amd64": target},
        }).encode()
        assets = {"manifest.json": manifest, archive_name: archive}

        def fetch(url, **_):
            return io.BytesIO(assets[url.split("/")[-1]])

        with patch.object(mpv, "DESKTOP_MANIFEST_SHA256", metadata(manifest)["sha256"]), \
             patch.object(mpv, "urlopen", side_effect=fetch) as download:
            mpv.prepare_desktop(self.cache, "macos")
            output = self.cache / mpv.MACOS_ASSET
            with zipfile.ZipFile(output) as bundle:
                self.assertEqual(bundle.read(mpv.MACOS_BINARY), binary)
            mpv.prepare_desktop(self.cache, "macos")
            mpv.prepare_desktop(self.cache, "linux-x64")
            self.assertEqual((self.cache / "libmpv_linux-x86_64.so").read_bytes(), binary)
            self.assertEqual(download.call_count, 2)
            with zipfile.ZipFile(output, "w") as bundle:
                bundle.writestr(mpv.MACOS_BINARY, b"z" * len(binary))
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                mpv.prepare_desktop(self.cache, "macos")

    def test_mobile_uses_one_release_and_fails_on_a_corrupt_cache(self):
        library = b"iOS bundle"
        manifest = json.dumps({
            "bundleVersion": mpv.VERSION,
            "compatibility": "libmpv-r29",
            "assets": {mpv.IOS_ASSET: metadata(library)},
        }).encode()
        with patch.object(mpv, "MOBILE_MANIFEST_SHA256", metadata(manifest)["sha256"]), \
             patch.object(mpv, "urlopen", side_effect=[io.BytesIO(manifest), io.BytesIO(library)]) as download:
            mpv.prepare_mobile(self.cache, "ios")
            self.assertEqual((self.cache / mpv.IOS_ASSET).read_bytes(), library)
            self.assertTrue(all(mpv.VERSION in call.args[0] for call in download.call_args_list))
            (self.cache / mpv.IOS_ASSET).write_bytes(b"corrupt")
            with self.assertRaisesRegex(ValueError, "expected .* bytes"):
                mpv.prepare_mobile(self.cache, "ios")
            self.assertEqual(download.call_count, 2)

    def test_rejects_unverified_download_without_leaving_a_cache_entry(self):
        with patch.object(mpv, "urlopen", return_value=io.BytesIO(b"bad")):
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                mpv.cached_asset(self.cache, "manifest.json", metadata(b"expected")["sha256"])
        self.assertEqual(list(self.cache.iterdir()), [])

    def test_android_prepares_all_three_abis_without_fetching_ios(self):
        assets = {name: name.encode() for name in mpv.ANDROID_ASSETS}
        manifest = json.dumps({
            "bundleVersion": mpv.VERSION,
            "compatibility": "libmpv-r29",
            "assets": {name: metadata(data) for name, data in assets.items()},
        }).encode()
        downloads = [manifest, *assets.values()]
        with patch.object(mpv, "MOBILE_MANIFEST_SHA256", metadata(manifest)["sha256"]), \
             patch.object(mpv, "urlopen", side_effect=map(io.BytesIO, downloads)) as download:
            mpv.prepare_mobile(self.cache, "android")
            self.assertEqual(download.call_count, 4)
        for name, data in assets.items():
            self.assertEqual((self.cache / name).read_bytes(), data)
        self.assertFalse((self.cache / mpv.IOS_ASSET).exists())

    def test_host_target_and_project_hook(self):
        with patch.object(mpv.platform, "system", return_value="Darwin"):
            self.assertEqual(mpv.host_target(), "macos")
        with patch.object(mpv.platform, "system", return_value="Linux"):
            for machine, target in (("x86_64", "linux-x64"), ("aarch64", "linux-arm64")):
                with patch.object(mpv.platform, "machine", return_value=machine):
                    self.assertEqual(mpv.host_target(), target)
        pubspec = (mpv.ROOT / "pubspec.yaml").read_text()
        self.assertIn(f"      libmpv: .mpv-bundles/{mpv.VERSION}\n", pubspec)
        self.assertIn("  mpv_audio_kit: 0.8.4\n", pubspec)


if __name__ == "__main__":
    unittest.main()
