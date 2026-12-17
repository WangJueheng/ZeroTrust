#!/bin/bash
# Local developer build. No root commands, no automatic publication.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD"
if [[ "$(uname -s)" != Darwin ]]; then echo 'Requires macOS with full Xcode; cannot build this AppKit app on Linux.' >&2; exit 1; fi
for tool in xcodebuild xcrun go ruby bundle python3 curl shasum gzip codesign hdiutil ditto; do
  command -v "$tool" >/dev/null || { echo "Missing: $tool" >&2; exit 1; }
done
xcodebuild -version
xcodebuild -checkFirstLaunchStatus || { echo 'Open Xcode and finish first-launch setup before building.' >&2; exit 1; }
ARCH="$(uname -m)"
VERSION=v1.19.35
[[ "$ARCH" == arm64 ]] || { echo "Apple Silicon only" >&2; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/clashxpromax.XXXXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$ROOT/build" "$ROOT/dist" "$ROOT/ClashX/Resources/dashboard"
# Source-derived bridge (legacy import/GeoIP functions, not traffic engine).
(cd ClashX/goClash && python3 build_clash_universal.py)
# Use current official country database, validate download before bundling.
MMDB_BASE='https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest'
if [[ ! -s ClashX/Resources/Country.mmdb.gz ]]; then
curl --http1.1 --fail --location --retry 5 --retry-all-errors --max-time 120 "$MMDB_BASE/country.mmdb" -o "$WORK/country.mmdb"
curl --http1.1 --fail --location --retry 5 --retry-all-errors --max-time 60 "$MMDB_BASE/country.mmdb.sha256sum" -o "$WORK/country.mmdb.sha256sum"
MMDB_SHA="$(awk 'NR==1 {print $1}' "$WORK/country.mmdb.sha256sum")"
[[ "$MMDB_SHA" =~ ^[a-fA-F0-9]{64}$ ]] || { echo 'Invalid GeoIP checksum' >&2; exit 1; }
printf '%s  %s\n' "$MMDB_SHA" "$WORK/country.mmdb" | shasum -a 256 -c -
gzip -c "$WORK/country.mmdb" > ClashX/Resources/Country.mmdb.gz
fi
# Do not download or expose an unaudited dashboard with access to controller credentials.
printf '%s\n' '<html><body>Web dashboard disabled in developer preview.</body></html>' > ClashX/Resources/dashboard/index.html
[[ "$ARCH" == arm64 ]] || exit 1
echo "1242e5816e0a6d07459fe1f26d0c6ded8ed4b464cf120b818b9ef39c55f913c5  build/verge-mihomo" | shasum -a 256 -c -
install -m 755 build/verge-mihomo "$WORK/mihomo"
"$WORK/mihomo" -v | grep -F "$VERSION"
# CocoaPods on the actual Mac; bundler resolves the upstream dependencies.
bundle install --jobs 4
export COCOAPODS_DISABLE_STATS=true
for attempt in 1 2 3 4; do
  bundle exec pod install --deployment && break
  [[ "$attempt" != 4 ]] || exit 1
done
# Keep the upstream target/module name for storyboard bindings, but use an isolated app identity.
xcodebuild -workspace ClashX.xcworkspace -scheme ClashX -configuration Release \
  -derivedDataPath "$WORK/DerivedData" ARCHS="$ARCH" ONLY_ACTIVE_ARCH=YES \
  CODE_SIGNING_ALLOWED=NO ENABLE_HARDENED_RUNTIME=NO \
  MACOSX_DEPLOYMENT_TARGET=13.0 build
APP_SRC="$WORK/DerivedData/Build/Products/Release/ClashX.app"
[[ -d "$APP_SRC" ]] || { echo 'Expected AppKit build output missing.' >&2; exit 1; }
APP="$WORK/ZeroTrust.app"
ditto "$APP_SRC" "$APP"
# Resolve the app icon exclusively from Assets.car. Keep generated compatibility
# artwork outside the signed app to avoid a static light-only file override.
plutil -remove CFBundleIconFile "$APP/Contents/Info.plist"
mv "$APP/Contents/Resources/AppIcon.icns" "$WORK/AppIcon.icns"
python3 ../scripts/check-icon.py "$APP"
# No old privileged executable is distributed by this preview.
rm -rf "$APP/Contents/Library/LaunchServices"
install -m 755 "$WORK/mihomo" "$APP/Contents/MacOS/mihomo"
install -m 644 build/verge-mihomo "$APP/Contents/Resources/tun-core.bin"
install -m 644 tun.sh "$APP/Contents/Resources/tun.sh"
mkdir -p "$APP/Contents/Resources/ZeroTrust-Licenses"
cp ../LICENSE "$APP/Contents/Resources/ZeroTrust-Licenses/ClashX-AGPL-3.0.txt"
cp ../docs/THIRD_PARTY.md "$APP/Contents/Resources/ZeroTrust-Licenses/"
# Developer-only ad-hoc signing. No Developer ID or notarization claimed.
codesign --force --sign - "$APP/Contents/MacOS/mihomo"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
mkdir -p "$WORK/dmg"
ditto "$APP" "$WORK/dmg/ZeroTrust.app"
ln -s /Applications "$WORK/dmg/Applications"
OUT="$ROOT/dist/ZeroTrust_20261217_R15_${ARCH}.dmg"
hdiutil create -volname ZeroTrust -srcfolder "$WORK/dmg" -format UDZO -ov "$OUT"
hdiutil verify "$OUT"
(cd dist && shasum -a 256 "$(basename "$OUT")") > "$OUT.sha256"
printf '\nDeveloper preview DMG: %s\n' "$OUT"
