#!/bin/bash
set -euo pipefail

app="$1"
stage="$2"
revision=1816e6e1a338d884db10eb0937ca6f9677576571
digest=8d1de1b4ce3535aa6e4ce0df956233a78ace8cbee782420d6b162f8bd476eada
archive="$PWD/build/phosphene-$revision.tar.gz"
if [[ ! -f "$archive" ]]; then
    curl --fail --silent --show-error --location \
        "https://codeload.github.com/muqiralabs/phosphene-livewallpaper/tar.gz/$revision" \
        --output "$stage/phosphene.tar.gz"
    mv "$stage/phosphene.tar.gz" "$archive"
fi
printf '%s  %s\n' "$digest" "$archive" | shasum -a 256 -c >/dev/null

source="$stage/phosphene"
mkdir "$source"
prefix="phosphene-livewallpaper-$revision"
tar -xzf "$archive" -C "$source" --strip-components=1 "$prefix/PhospheneExtension" "$prefix/LICENSE"
sources="$source/PhospheneExtension"
python3 "$PWD/Scripts/prepare-lock-screen-extension.py" "$sources"
extension="$app/Contents/Extensions/ASCIILockScreen.appex"
mkdir -p "$extension/Contents/MacOS" "$extension/Contents/Resources"
cp "$source/LICENSE" "$extension/Contents/Resources/Phosphene-LICENSE.txt"
info="$extension/Contents/Info.plist"
cp "$sources/Info.plist" "$info"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
build_number=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")
/usr/libexec/PlistBuddy \
    -c 'Add :CFBundleIdentifier string local.asciify.wallpaper.extension' \
    -c 'Add :CFBundleExecutable string ASCIILockScreen' \
    -c 'Add :CFBundleName string Mono' \
    -c 'Add :CFBundleDisplayName string Mono' \
    -c 'Add :CFBundlePackageType string XPC!' \
    -c 'Add :CFBundleInfoDictionaryVersion string 6.0' \
    -c 'Add :CFBundleSupportedPlatforms array' \
    -c 'Add :CFBundleSupportedPlatforms:0 string MacOSX' \
    -c "Add :CFBundleShortVersionString string $version" \
    -c "Add :CFBundleVersion string $build_number" \
    -c 'Add :LSMinimumSystemVersion string 26.0' "$info"

compile_extension() {
    xcrun swiftc -swift-version 6 -target "$1-apple-macosx26.0" -O -whole-module-optimization \
        -application-extension -Xlinker -e -Xlinker _NSExtensionMain \
        -import-objc-header "$sources/WallpaperExtension-Bridging-Header.h" \
        "$sources"/*.swift "$PWD"/Scripts/LockScreenExtension/*.swift -o "$2"
}
binary="$extension/Contents/MacOS/ASCIILockScreen"
if [[ "${ASCIIFY_UNIVERSAL:-0}" == 1 ]]; then
    compile_extension arm64 "$stage/lock-screen-arm64"
    compile_extension x86_64 "$stage/lock-screen-x86_64"
    xcrun lipo -create "$stage/lock-screen-arm64" "$stage/lock-screen-x86_64" -output "$binary"
else
    compile_extension "$(uname -m)" "$binary"
fi
cat > "$stage/lock-screen.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>
PLIST
if [[ -n "${ASCIIFY_SIGN_IDENTITY:-}" ]]; then
    /usr/bin/codesign --force --options runtime --timestamp --entitlements "$stage/lock-screen.entitlements" \
        --sign "$ASCIIFY_SIGN_IDENTITY" "$extension"
else
    /usr/bin/codesign --force --entitlements "$stage/lock-screen.entitlements" --sign - "$extension"
fi
