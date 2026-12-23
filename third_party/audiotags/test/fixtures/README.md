# Audio tag test fixtures

The MP3, M4A, FLAC and WAV files are 0.1-second silent mono files at 8 kHz,
generated locally with FFmpeg. `silence.dff` is a synthetic, untagged 10 ms
stereo DSD64 stream in a DSDIFF container, with a repeating `0x69` silence
pattern. All tests copy fixtures to temporary paths before writing tags.

To regenerate from this directory:

```sh
for format in mp3 m4a flac wav; do
  ffmpeg -nostdin -hide_banner -loglevel error \
    -f lavfi -i anullsrc=r=8000:cl=mono -t 0.1 -y "silence.$format"
done
```

Run the native tests with `cargo test --manifest-path rust/Cargo.toml` from the
vendored package root. MP4 does not encode picture types, so the expected cover
fallback for that format is the first image.

## DFF download metadata integration test on macOS

The Flutter test uses the bundled macOS archive and is skipped by default
because the archive is not linked into `flutter_tester`. With Xcode selected,
run this from the repository root after running `flutter --version`:

```sh
(
set -e
sdk=$(dirname "$(dirname "$(realpath "$(command -v flutter)")")")
archive="$PWD/third_party/audiotags/macos/audiotags/Frameworks/audiotags.xcframework/macos-arm64_x86_64/libaudiotags.a"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
xcrun --sdk macosx clang -dynamiclib -Wl,-force_load,"$archive" \
  -framework Security -framework CoreFoundation -o "$scratch/libaudiotags.dylib"
FLUTTER_ROOT="$sdk" HE_MUSIC_TEST_NATIVE_AUDIOTAGS=1 \
  DYLD_INSERT_LIBRARIES="$scratch/libaudiotags.dylib" \
  "$sdk/bin/cache/dart-sdk/bin/dart" "$sdk/bin/cache/flutter_tools.snapshot" \
  test test/features/download/data/services/download_metadata_writer_test.dart \
  --plain-name 'DFF download metadata round-trips through audiotags'
)
```

Invoke the Flutter snapshot directly so the injected library reaches the test
runner without passing through the system shell used by the `flutter` launcher.
