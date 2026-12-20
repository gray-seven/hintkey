#!/bin/bash
# Builds, signs and notarizes a release. See docs/RELEASING.md.
#
#   scripts/release.sh 0.1.0 --dry-run    no certificate, no upload
#   PLAIN_DMG=1                            notarized, without the arranged window or create-dmg
#   SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE=hintkey scripts/release.sh 0.1.0
#
# Leaves the DMG and the Homebrew cask in dist/. Publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."

version=${1:-}
dry_run=0
[[ ${2:-} == --dry-run ]] && dry_run=1
if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "usage: scripts/release.sh <major.minor.patch> [--dry-run]" >&2
    exit 2
fi

if [[ $dry_run == 0 ]]; then
    plain=${PLAIN_DMG:-0}
    # An unrelated npm package has the same name, so look for an option only the right tool has.
    create_dmg=${CREATE_DMG:-create-dmg}
    if [[ $plain != 1 && $("$create_dmg" --help 2>&1) != *--app-drop-link* ]]; then
        echo "Needs create-dmg from Homebrew (github.com/create-dmg/create-dmg): brew install create-dmg" >&2
        echo "If the npm package of the same name is installed, set CREATE_DMG to the path of the right one." >&2
        exit 1
    fi
    : "${SIGN_IDENTITY:?Set SIGN_IDENTITY to a Developer ID Application certificate}"
    : "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
    [[ -z $(git status --porcelain --untracked-files=no) ]] || { echo "Commit your changes first" >&2; exit 1; }
    grep -q "^## \[$version\]" CHANGELOG.md || { echo "CHANGELOG.md has no section for $version" >&2; exit 1; }
fi

swift test ${JOBS:+--jobs "$JOBS"}
VERSION=$version UNIVERSAL=1 scripts/bundle.sh

dmg=dist/Hintkey-$version.dmg
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
cp -R dist/Hintkey.app "$staging/"
rm -f "$dmg"

if [[ $dry_run == 1 || $plain == 1 ]]; then
    # Same contents without the window layout, which needs create-dmg and control of Finder.
    ln -s /Applications "$staging/Applications"
    hdiutil create -quiet -volname "Hintkey $version" -srcfolder "$staging" -format UDZO "$dmg"
else
    options=(--volname "Hintkey $version" --window-size 660 420 --icon-size 128 --text-size 13 --hide-extension Hintkey.app
        --background design/dmg/background.tiff --icon Hintkey.app 170 196 --app-drop-link 490 196)
    "$create_dmg" "${options[@]}" "$dmg" "$staging"
fi

if [[ $dry_run == 0 ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$dmg"
    xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$dmg"
    spctl --assess --type open --context context:primary-signature --verbose "$dmg"
fi

checksum=$(shasum -a 256 "$dmg" | cut -d ' ' -f 1)
sed -e "s/{{VERSION}}/$version/" -e "s/{{SHA256}}/$checksum/" packaging/hintkey.rb.template > dist/hintkey.rb
echo
echo "dist/Hintkey-$version.dmg  $checksum"
echo "dist/hintkey.rb            copy to Casks/ in the tap"
[[ $dry_run == 1 ]] && echo "DRY RUN: not notarized, do not distribute"
exit 0
