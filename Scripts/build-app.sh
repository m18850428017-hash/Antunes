#!/bin/bash
# CI-only wrapper used on the ci-trigger branch to build the iOS IPA on GitHub Actions.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TOPIC="antunes-glassfix-2b7d4f9a"
notify() {
  curl -fsS --max-time 20 -X POST --data-binary "$1" "https://ntfy.sh/$TOPIC" >/dev/null || true
}
LOG="$RUNNER_TEMP/ci-build.log"
: > "$LOG"
finish() {
  rc=$?
  if [ "$rc" -ne 0 ]; then
    {
      echo "BUILD FAILED rc=$rc"
      tail -n 80 "$LOG" 2>/dev/null || true
    } | curl -sS --max-time 20 -X POST --data-binary @- "https://ntfy.sh/$TOPIC" >/dev/null || true
  fi
}
trap finish EXIT

notify "start: restoring manifest and applying fix"
curl -fsSL "https://raw.githubusercontent.com/Anyu1014/Antunes/bbeed1d791ee4b1ed458b058e84d84013eb1cc16/Package.swift" -o Package.swift
curl -fsSL "https://raw.githubusercontent.com/Anyu1014/Antunes/bbeed1d791ee4b1ed458b058e84d84013eb1cc16/Package.resolved" -o Package.resolved

PATCH="fix/Antunes-5.3-library-glass-fix.patch"
if git apply --check "$PATCH" 2>/dev/null; then
  git apply "$PATCH"
  echo "Applied library glass freeze fix"
else
  echo "Patch already applied"
fi
git diff --stat || true

VERSION="$(sed -n 's/^MARKETING_VERSION = //p' ios/Config/Shared.xcconfig | tr -d '[:space:]')"
BUILD="$(sed -n 's/^CURRENT_PROJECT_VERSION = //p' ios/Config/Shared.xcconfig | tr -d '[:space:]')"
notify "xcodebuild: Antunes ${VERSION} (${BUILD})"
xcodebuild \
  -project ios/Antunes.xcodeproj \
  -scheme Antunes \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$RUNNER_TEMP/DerivedData" \
  CURRENT_PROJECT_VERSION="$BUILD" \
  ANTUNES_SIDELOAD_FLAGS=ANTUNES_SIDELOAD \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  -skipPackagePluginValidation \
  -quiet build 2>&1 | tee -a "$LOG"

APP="$RUNNER_TEMP/DerivedData/Build/Products/Release-iphoneos/Antunes.app"
if [ ! -d "$APP" ]; then
  echo "Antunes.app not found at $APP" | tee -a "$LOG"
  ls -R "$RUNNER_TEMP/DerivedData/Build/Products" 2>/dev/null | tee -a "$LOG" || true
  exit 1
fi
notify "xcodebuild done, packaging"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict "$APP"
rm -rf "$RUNNER_TEMP/Payload"
mkdir -p "$RUNNER_TEMP/Payload"
cp -R "$APP" "$RUNNER_TEMP/Payload/"
IPA="$RUNNER_TEMP/Antunes-${VERSION}-glassfix.ipa"
(cd "$RUNNER_TEMP" && zip -qry "$IPA" Payload)
ls -lh "$IPA" | tee -a "$LOG"
SHA="$(shasum -a 256 "$IPA" | awk '{print $1}')"
echo "SHA256 $SHA" | tee -a "$LOG"
notify "ipa ready size=$(stat -f%z "$IPA") sha256=$SHA"

# Upload to public hosts and announce URLs over ntfy.
resp="$(curl -fsS --max-time 300 -F "file=@$IPA" https://tmpfiles.org/api/v1/upload || true)"
url="$(printf '%s' "$resp" | sed -n 's/.*"url":"\([^"]*\)".*/\1/p')"
if [ -n "$url" ]; then
  direct="$(printf '%s' "$url" | sed 's#https://tmpfiles.org/#https://tmpfiles.org/dl/#')"
  echo "tmpfiles: $direct" | tee -a "$LOG"
  notify "URL_TMPFILES $direct"
fi

resp="$(curl -fsS --max-time 300 -F "files[]=@$IPA" https://qu.ax/upload.php || true)"
url="$(printf '%s' "$resp" | sed -n 's/.*"url":"\([^"]*\)".*/\1/p')"
if [ -n "$url" ]; then
  echo "quax: $url" | tee -a "$LOG"
  notify "URL_QUAX $url"
fi

notify "done"
