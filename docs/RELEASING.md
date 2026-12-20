# Releasing

`scripts/release.sh` does the work and publishes nothing. It leaves a DMG and a Homebrew cask in `dist/`.

## Once

1. Join the Apple Developer Program and create a **Developer ID Application** certificate in Xcode (Settings > Accounts > Manage Certificates). Other certificate types cannot be notarized for distribution outside the App Store. The team name on the certificate is visible to everyone who downloads the app.
2. Store notarization credentials in the keychain. Use an app-specific password from account.apple.com:

   ```sh
   xcrun notarytool store-credentials hintkey --apple-id <apple-id> --team-id <team-id>
   ```

3. `brew install create-dmg`. The npm package of the same name is a different tool. If both are installed, set `CREATE_DMG` to the path of the Homebrew one.
4. Create a GitHub repository named `homebrew-tap` with a `Casks` folder.

## Artwork

The scripts take everything from `design/`:

- `icon/AppIcon.icns` and `icon/Assets.xcassets` (menu bar icons and window art)
- four fonts and their licenses from `system/fonts`
- `dmg/background.tiff`, 660 × 420 points. The app sits at (170, 196) and the Applications folder at (490, 196). Check in a real DMG that the two names land on the teal plates.

## Every release

0. Set the new version in `server.json`.
1. In `CHANGELOG.md`, rename `[Unreleased]` to `[x.y.z] - date` and start a new empty section. Commit.
2. Rehearse. This needs no certificate and no create-dmg. The DMG opens without the arranged window:

   ```sh
   scripts/release.sh x.y.z --dry-run
   ```

3. Build, sign and notarize:

   ```sh
   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=hintkey scripts/release.sh x.y.z
   ```

4. Install from the DMG on a Mac, ideally one that never ran Hintkey. Check the first launch, all three modes, and a second display. Run `/Applications/Hintkey.app/Contents/Helpers/hintkey doctor`.
5. Tag and publish:

   ```sh
   git tag -a vx.y.z -m "Hintkey x.y.z"
   git push origin vx.y.z
   gh release create vx.y.z dist/Hintkey-x.y.z.dmg --title "Hintkey x.y.z" --notes-file <notes>
   ```

6. Copy `dist/hintkey.rb` to `Casks/` in the tap and push. Check with `brew install --cask gray-seven/tap/hintkey`, then `hintkey --version`: the cask links the command line tool.

For the first release, also enable the download and Homebrew lines in `README.md`.

If notarization fails, `xcrun notarytool log <submission-id> --keychain-profile hintkey` says why.
