#!/usr/bin/env python3
"""Prepare verified mpv-bundles assets for the pinned mpv_audio_kit hook."""

import argparse
import hashlib
import json
import platform
import shutil
import sys
import tarfile
import tempfile
import zipfile
from contextlib import contextmanager
from pathlib import Path
from urllib.request import urlopen

VERSION = "v0.42.0-5"
REPOSITORY = "he-music/mpv-bundles"
RELEASE_URL = f"https://github.com/{REPOSITORY}/releases/download/{VERSION}"
ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / ".mpv-bundles" / VERSION
DESKTOP_MANIFEST_SHA256 = "bc7aa3703a4d804a7c0929cb5d3b4cc37fc470e0d93b5f0ad9c12c7a2b932bb6"
MOBILE_MANIFEST_SHA256 = "7ec6c0d8a9ff379517be857600563792302d60009fe6e96618c0fc180a68fd37"
ANDROID_ASSETS = tuple(
    f"libmpv_android-{abi}.so" for abi in ("arm64-v8a", "armeabi-v7a", "x86_64")
)
IOS_ASSET = "libmpv_ios.xcframework.zip"
MACOS_ASSET = "libmpv_macos.xcframework.zip"
MACOS_BINARY = "libmpv.xcframework/macos-arm64_x86_64/libmpv.framework/libmpv"
DESKTOP_TARGETS = {
    "macos": ("darwin/universal", MACOS_ASSET),
    "linux-x64": ("linux/amd64", "libmpv_linux-x86_64.so"),
    "linux-arm64": ("linux/arm64", "libmpv_linux-aarch64.so"),
}


def verify(source, name, digest, size=None):
    checksum = hashlib.sha256()
    length = 0
    for chunk in iter(lambda: source.read(1024 * 1024), b""):
        length += len(chunk)
        checksum.update(chunk)
    if size is not None and size != length:
        raise ValueError(f"{name}: expected {size} bytes, got {length}")
    if digest != checksum.hexdigest():
        raise ValueError(f"{name}: SHA-256 mismatch")


def verify_file(path, digest, size=None):
    with path.open("rb") as source:
        verify(source, path, digest, size)


@contextmanager
def staging_file(destination):
    with tempfile.NamedTemporaryFile(dir=destination.parent, delete=False) as handle:
        temporary = Path(handle.name)
    try:
        yield temporary
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)


def cached_asset(cache, name, digest, size=None):
    path = cache / name
    if path.exists():
        verify_file(path, digest, size)
        return path
    print(f"Downloading {name} ({VERSION})", flush=True)
    with staging_file(path) as temporary:
        with urlopen(f"{RELEASE_URL}/{name}", timeout=60) as source, temporary.open("wb") as output:
            shutil.copyfileobj(source, output)
        verify_file(temporary, digest, size)
    return path


def prepare_mobile(cache, target):
    manifest = cached_asset(cache, "mobile-manifest.json", MOBILE_MANIFEST_SHA256)
    data = json.loads(manifest.read_bytes())
    if data["bundleVersion"] != VERSION or data["compatibility"] != "libmpv-r29":
        raise ValueError("mobile-manifest.json: unexpected bundle metadata")
    names = ANDROID_ASSETS if target == "android" else (IOS_ASSET,)
    for name in names:
        asset = data["assets"][name]
        cached_asset(cache, name, asset["sha256"], asset["size"])


def verify_macos_zip(path, member):
    with zipfile.ZipFile(path) as bundle:
        if bundle.namelist() != [MACOS_BINARY]:
            raise ValueError(f"{path}: unexpected framework members")
        with bundle.open(MACOS_BINARY) as binary:
            verify(binary, path, member["sha256"], member["size"])


def prepare_desktop(cache, target):
    manifest = cached_asset(cache, "manifest.json", DESKTOP_MANIFEST_SHA256)
    data = json.loads(manifest.read_bytes())
    if data["bundleVersion"] != VERSION or data["repository"] != REPOSITORY:
        raise ValueError("manifest.json: unexpected bundle metadata")
    platform_target, output_name = DESKTOP_TARGETS[target]
    release = data["targets"][platform_target]
    library = release["library"]
    member = release["runtimeFiles"][library]
    is_macos = target == "macos"
    destination = cache / output_name
    if destination.exists():
        if is_macos:
            verify_macos_zip(destination, member)
        else:
            verify_file(destination, member["sha256"], member["size"])
        return

    archive = cached_asset(cache, release["asset"], release["sha256"], release["size"])
    # Read the single expected file; never extract archive paths onto disk.
    with tarfile.open(archive, "r:gz") as bundle:
        entry = bundle.getmember(f"{release['root']}/{library}")
        if not entry.isfile() or entry.size != member["size"]:
            raise ValueError(f"{archive}: unexpected library member")
        with bundle.extractfile(entry) as binary, staging_file(destination) as temporary:
            if is_macos:
                # The hook expects this XCFramework layout and thins it per
                # architecture. The verified dylib bytes aren't changed.
                with zipfile.ZipFile(temporary, "w", compression=zipfile.ZIP_DEFLATED) as output:
                    with output.open(MACOS_BINARY, "w") as framework:
                        shutil.copyfileobj(binary, framework)
                verify_macos_zip(temporary, member)
            else:
                with temporary.open("wb") as output:
                    shutil.copyfileobj(binary, output)
                verify_file(temporary, member["sha256"], member["size"])


def host_target():
    system = platform.system()
    if system == "Darwin":
        return "macos"
    if system == "Linux" and platform.machine() in ("x86_64", "aarch64"):
        return "linux-arm64" if platform.machine() == "aarch64" else "linux-x64"
    raise ValueError(f"unsupported Flutter host: {system}/{platform.machine()}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=("host", "android", "ios", "macos"))
    args = parser.parse_args()
    try:
        target = host_target() if args.target == "host" else args.target
        CACHE.mkdir(parents=True, exist_ok=True)
        if target in DESKTOP_TARGETS:
            prepare_desktop(CACHE, target)
        else:
            prepare_mobile(CACHE, target)
        print(f"mpv-bundles {VERSION}: {target} verified")
    except (OSError, ValueError, KeyError, tarfile.TarError, zipfile.BadZipFile) as error:
        print(f"prepare_mpv: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
