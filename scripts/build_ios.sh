#!/usr/bin/env bash
set -euo pipefail

NAME="iphone"
if [ "$#" -gt 0 ]; then
  NAME="$1"
fi

echo '正在使用 Flutter 进行无签名构建'
DART_DEFINE_ARGS=()
if [ -f .env ]; then
  DART_DEFINE_ARGS+=(--dart-define-from-file=.env)
fi
if [ -n "${API_BASE_URL:-}" ]; then
  DART_DEFINE_ARGS+=("--dart-define=API_BASE_URL=${API_BASE_URL}")
fi
python3 scripts/prepare_mpv.py ios
flutter build ios --release --no-codesign "${DART_DEFINE_ARGS[@]}"

rm -rf Payload "${NAME}.ipa" Payload.zip
mkdir -p Payload
cp -R build/ios/iphoneos/Runner.app Payload/

(
  cd Payload/..
  zip -r -y "${NAME}.ipa" Payload
)

rm -rf Payload

echo "已生成 ${NAME}.ipa"
