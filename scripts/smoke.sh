set -eu
mount=$(mktemp -d "$TMPDIR/MaxTest.XXXXXX")
hdiutil attach -readonly -nobrowse -mountpoint "$mount"  app/dist/*R15*.dmg >/dev/null
trap 'hdiutil detach "$mount" >/dev/null' EXIT
app="$mount/ZeroTrust.app"
python3 scripts/check-icon.py "$app"
codesign --verify --deep --strict "$app"
shasum -a 256 "$app/Contents/Resources/tun-core.bin" "$app/Contents/Resources/tun.sh"
"$app/Contents/MacOS/mihomo" -v
export MAX_PREVIEW_DIR="$PWD/app/build/previews"
mkdir -p "$MAX_PREVIEW_DIR"
for lang in en zh-Hans; do
 "$app/Contents/MacOS/ClashX" --verify-settings -AppleLanguages "($lang)"
done
swift scripts/render.swift
