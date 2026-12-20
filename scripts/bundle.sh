#!/bin/bash
# Builds dist/Hintkey.app, with the command line tool in Contents/Helpers.
#
#   scripts/bundle.sh                 this Mac's architecture, ad hoc signature
#   UNIVERSAL=1 scripts/bundle.sh     arm64 and x86_64
#
# VERSION, BUILD_NUMBER and SIGN_IDENTITY override the defaults. JOBS limits parallel compile jobs.
set -euo pipefail
cd "$(dirname "$0")/.."

version=${VERSION:-0.1.0}
build_number=${BUILD_NUMBER:-$(git rev-list --count HEAD)}
identity=${SIGN_IDENTITY:--}
app=dist/Hintkey.app

flags=(-c release)
[[ -n ${JOBS:-} ]] && flags+=(--jobs "$JOBS")
[[ ${UNIVERSAL:-0} == 1 ]] && flags+=(--arch arm64 --arch x86_64)

swift build "${flags[@]}" --product Hintkey
swift build "${flags[@]}" --product hintkey-cli
binaries=$(swift build "${flags[@]}" --show-bin-path)

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
cp "$binaries/Hintkey" "$app/Contents/MacOS/Hintkey"
# Not next to the app's own binary: most Mac disks would treat Hintkey and hintkey as one file.
cp "$binaries/hintkey-cli" "$app/Contents/Helpers/hintkey"
# Debug symbols name the folders of whoever builds. Nobody else needs to know them.
strip -S -x "$app/Contents/MacOS/Hintkey" "$app/Contents/Helpers/hintkey"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp design/icon/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
mkdir "$app/Contents/Resources/Fonts"
for font in SpaceMono-Bold SpaceMono-Regular HKDisplayDark-Regular HKDisplayLight-Regular; do
    cp "design/system/fonts/$font.ttf" "$app/Contents/Resources/Fonts/"
done
# Behind the label preview in Settings.
cp design/review/photos/reef.jpg "$app/Contents/Resources/"
cp design/system/fonts/OFL-*.txt "$app/Contents/Resources/Fonts/"
# Menu bar icons and window art. The app icon is the .icns above: its small sizes are separate drawings.
xcrun actool design/icon/Assets.xcassets --compile "$app/Contents/Resources" --platform macosx \
    --minimum-deployment-target 14.0 --output-format human-readable-text --warnings --errors
cp packaging/Info.plist "$app/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$build_number" "$app/Contents/Info.plist"

sign=(--force --options runtime --sign "$identity")
[[ $identity != - ]] && sign+=(--timestamp)
# Inner code first. The signature of the app covers it.
codesign "${sign[@]}" --identifier io.github.gray-seven.hintkey.cli "$app/Contents/Helpers/hintkey"
codesign "${sign[@]}" "$app"
codesign --verify --deep --strict "$app"
echo "Built $app $version ($build_number)"
