#!/usr/bin/env bash
# Builds build/ios/ipa/Tessera-unsigned.ipa on a Mac, with no Apple account or certificate.
# Run prepare.sh and ios/scripts/write_local_config.py first. See docs/IPHONE_FREE.md.
set -euo pipefail
cd "$(dirname "$0")/../.."

flutter pub get
# shellcheck disable=SC2086 # DEFINES is empty or a single flag.
flutter build ios --release --no-codesign --dart-define=FREE_SIGNING=true \
  --build-number="${PROJECT_BUILD_NUMBER:-${GITHUB_RUN_NUMBER:-1}}" ${DEFINES:-}

rm -rf build/ios/ipa
mkdir -p build/ios/ipa/Payload
cp -R build/ios/iphoneos/Runner.app build/ios/ipa/Payload/
cd build/ios/ipa
zip -qry Tessera-unsigned.ipa Payload
rm -rf Payload
ls -lh Tessera-unsigned.ipa
