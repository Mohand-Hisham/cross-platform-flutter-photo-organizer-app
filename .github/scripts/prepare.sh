#!/usr/bin/env bash
# Writes optional configuration from CI secrets. Every variable may be empty: without Firebase
# the app still builds, with its on-device features only.
set -euo pipefail
cd "$(dirname "$0")/../.."

if [ -n "${FIREBASE_CONFIG_JSON:-}" ]; then
  printf '%s' "$FIREBASE_CONFIG_JSON" > config/firebase.json
  python3 -m json.tool config/firebase.json > /dev/null || { echo "FIREBASE_CONFIG_JSON is not valid JSON"; exit 1; }
  DEFINES="--dart-define-from-file=config/firebase.json"
  echo "Firebase: configured"
else
  DEFINES=""
  echo "Firebase: not configured, building with on-device features only"
fi
if [ -n "${GOOGLE_SERVICES_JSON:-}" ]; then
  printf '%s' "$GOOGLE_SERVICES_JSON" > android/app/google-services.json
fi
echo "DEFINES=$DEFINES" >> "${GITHUB_ENV:-${CM_ENV:-/dev/null}}"
