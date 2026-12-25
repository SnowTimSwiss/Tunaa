#!/bin/bash
# Builds everything for a release into build/release. Needs the upload key,
# see docs/release.md. Usage: tool/release.sh [v1.2.3]
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
if [ -n "${1:-}" ] && [ "${1#v}" != "$version" ]; then
  echo "Tag $1, but pubspec.yaml says $version. Change one of them." >&2
  exit 1
fi
if [ ! -f android/key.properties ]; then
  echo "No upload key: Google Play would reject this build. See docs/release.md." >&2
  exit 1
fi

out=build/release
play=$out/play-store
rm -rf "$out"
mkdir -p "$play"

flutter build appbundle --release
cp build/app/outputs/bundle/release/app-release.aab "$play/tunaa-$version.aab"
flutter build apk --release --split-per-abi --target-platform android-arm64,android-arm
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$out/tunaa-$version.apk"
cp build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk "$out/tunaa-$version-old-phones.apk"

# One folder per language, the way the Play Console asks for it.
for lang in en de fr it es; do
  mkdir -p "$play/$lang/screenshots" "$play/$lang/screenshots-tablet"
  cp store/$lang/listing.md "$play/$lang/"
  cp store/graphics/feature-$lang.png "$play/$lang/feature-graphic.png"
  cp store/screenshots/$lang-*.png "$play/$lang/screenshots/"
  cp store/screenshots/tablet/$lang-*.png "$play/$lang/screenshots-tablet/"
done
cp store/graphics/icon-512.png "$play/icon.png"
cp docs/release.md "$play/ANLEITUNG.md"
(cd "$play" && zip -qr "../tunaa-$version-play-store.zip" .)
rm -r "$play"
ls -l "$out"
