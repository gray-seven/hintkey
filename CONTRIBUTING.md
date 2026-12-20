# Contributing

## Reporting a problem

Most problems are specific to one app, so name the app and its version, and include the "Last scan" line from the Hintkey menu.

## Building

You need macOS 14 and Xcode 16 or later. There are no dependencies.

```sh
swift build
swift test
swift format lint --strict --recursive Package.swift Sources Tests
scripts/bundle.sh && open dist/Hintkey.app
```

`swift run Hintkey` works too, without the bundled fonts and artwork. The permission then belongs to your terminal.

Builds from `scripts/bundle.sh` have an ad hoc signature, and macOS ties the Accessibility permission to it. After a rebuild, reset the permission and grant it again:

```sh
tccutil reset Accessibility io.github.gray-seven.hintkey
```

To avoid that, set `SIGN_IDENTITY` to any code signing certificate in your keychain.

## Where things are

| Module | Contains |
| --- | --- |
| `HintkeyCore` | Scanning, labels, key routing, synthesized clicks. No windows. |
| `HintkeyDesign` | Label values and drawing, in `design/tokens`. `HintkeyTokens.swift` is generated. |
| `HintkeyUI` | Overlay, settings and onboarding. Styles live in `OverlayStyle.swift` and `WindowStyle.swift`. |
| `Hintkey` | Menu bar app, event tap, and the state of the running mode. |
| `HintkeyAgent` | What AI agents may do: command line tool, MCP server, allowed apps, log. No windows. |
| `hintkey-cli` | Starts `HintkeyAgent`. Becomes `hintkey` in the app bundle. |
| `hintkey-bench` | Measures time to labels over a real app. |

Two rules keep the app safe to run:

- The event tap callback never waits for the main thread. macOS holds back all typing until it returns.
- Everything in HintkeyCore uses global coordinates with the origin at the top left. Convert at the AppKit boundary only.

Set `HINTKEY_SNAPSHOTS=/some/folder` when running the tests to get images of the overlay and windows.

## License of contributions

Hintkey is licensed under GPL-3.0. By opening a pull request you confirm that you wrote the change or have the right to submit it, that it may be distributed under GPL-3.0, and that you grant the copyright holder (gray-seven) a perpetual, worldwide, royalty-free right to also license it under other terms. You keep the copyright to your work.

Do not copy code from other projects without saying where it came from and under which license.
