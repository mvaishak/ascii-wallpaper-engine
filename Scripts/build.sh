#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
if [[ ! -x node_modules/.bin/esbuild ]]; then
    npm ci --no-audit --no-fund
fi

output="$PWD/build"
mkdir -p "$output"
stage="$(mktemp -d "$output/.build.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
name="ASCII Wallpaper Engine.app"
app="$stage/$name"
resources="$app/Contents/Resources"
mkdir -p "$resources/Web" "$app/Contents/MacOS"

iconset="$stage/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    double_size=$((size * 2))
    /usr/bin/sips -z "$size" "$size" App/Assets/AppIcon.png \
        --out "$iconset/icon_${size}x${size}.png" >/dev/null
    /usr/bin/sips -z "$double_size" "$double_size" App/Assets/AppIcon.png \
        --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
/usr/bin/iconutil --convert icns --output "$resources/AppIcon.icns" "$iconset"

cp App/Info.plist "$app/Contents/Info.plist"
cp Web/index.html "$resources/Web/"
cp node_modules/asciify-engine/LICENSE "$resources/Asciify-LICENSE.txt"
cp node_modules/asciify-engine/THIRD_PARTY.md "$resources/Asciify-THIRD_PARTY.md"
cp -R node_modules/asciify-engine/licenses "$resources/Asciify-licenses"
node Scripts/catalog.mjs "$resources/catalog.json"
node Scripts/bundle.mjs "$resources/Web/wallpaper.js"

compile() {
    local architecture="$1"
    local executable="$2"
    xcrun swiftc -swift-version 6 -target "$architecture-apple-macosx14.0" \
        -O -whole-module-optimization App/*.swift -o "$executable"
}

executable="$app/Contents/MacOS/AsciifyWallpaper"
if [[ "${ASCIIFY_UNIVERSAL:-0}" == 1 ]]; then
    compile arm64 "$stage/AsciifyWallpaper-arm64"
    compile x86_64 "$stage/AsciifyWallpaper-x86_64"
    xcrun lipo -create "$stage/AsciifyWallpaper-arm64" "$stage/AsciifyWallpaper-x86_64" \
        -output "$executable"
else
    compile "$(uname -m)" "$executable"
fi

if [[ "${ASCIIFY_EXPERIMENTAL_LOCK_SCREEN:-0}" == 1 ]]; then
    /bin/bash Scripts/build-lock-screen-extension.sh "$app" "$stage"
fi

if [[ -n "${ASCIIFY_SIGN_IDENTITY:-}" ]]; then
    /usr/bin/codesign --force --options runtime --timestamp --sign "$ASCIIFY_SIGN_IDENTITY" "$app"
else
    /usr/bin/codesign --force --sign - "$app"
fi
/usr/bin/codesign --verify --deep --strict "$app"
if [[ -e "$output/$name" ]]; then
    mv "$output/$name" "$stage/previous.app"
fi
mv "$app" "$output/$name"
printf '%s\n' "$output/$name"
