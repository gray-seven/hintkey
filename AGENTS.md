# Notes for coding agents

Hintkey is a macOS 14+ menu bar app in Swift 6 without dependencies. It labels everything clickable on screen and clicks by label. Humans should start with [README.md](README.md), contributors with [CONTRIBUTING.md](CONTRIBUTING.md).

## Commands

```sh
swift build
swift test
swift format lint --strict --recursive Package.swift Sources Tests
scripts/bundle.sh                                     # dist/Hintkey.app
swift run -c release hintkey-bench 30 --fixture       # needs no permission
```

All of these run without input. Anything that inspects or clicks in *other* apps needs the Accessibility permission, which only a person can grant in System Settings > Privacy & Security > Accessibility. Ask for it. Do not try to work around it.

## Rules

- `HintkeyCore` opens no windows and knows nothing about the app around it. It is shared by the app, the benchmark, and the command line tool with its MCP server.
- Coordinates are global with a top-left origin. AppKit's are converted at the boundary with `ScreenSpace`.
- The event tap callback must never wait for the main thread. It blocks all typing on the Mac until it returns.
- Never read, store or log the contents of text fields or typed keys.
- No networking code.
- Only `WebAccessibility` turns on `AXManualAccessibility` or `AXEnhancedUserInterface` in other apps, and it turns them off again. They break window managers when left on everywhere.
- New fields in `Preferences` need a default and a line in `init(from:)`, or an update loses everyone's settings.
- Label colors, sizes and motion are generated: edit `design/tokens/hintkey.tokens.json`, then run `python3 design/tools/gen_tokens.py`. Never edit `HintkeyTokens.swift` by hand. The query bar is styled in `OverlayStyle.swift`, the windows in `WindowStyle.swift`. No other file defines colors or fonts.
- Draw labels through `LabelImages`, never with `HintLabelPainter` directly in the overlay. It is about 20 times slower without the cache.

## Command line tool and MCP server

`Sources/HintkeyAgent` holds both. `Sources/hintkey-cli` only starts it. SwiftPM cannot build products named `Hintkey` and `hintkey` side by side on a case-insensitive disk, so the product is `hintkey-cli`, and `scripts/bundle.sh` copies it to `Hintkey.app/Contents/Helpers/hintkey`. The cask links it into the PATH.

```sh
swift run hintkey-cli --help
swift run hintkey-cli doctor --json                    # exit code 3: a person has to turn on a switch
swift run hintkey-cli mcp                              # MCP over stdio
```

These rules hold for every change:

1. `AgentService` is the only way to act. Permission, list of allowed apps, confirmation, second scan, hit test and log are in there. The command line tool and the MCP server only translate.
2. Reading the screen needs an allowed app too. Only `hintkey apps allow` adds one, and only after a person in a terminal says yes. Never give it a `--yes`, and never add an MCP tool for it.
3. `--yes` skips the question, never the list of apps.
4. Nothing waits for input unless a person is there to give it.
5. The log never contains typed text, queries or titles.
6. JSON carries `schema`. New fields are fine. Renaming or removing one means a new `schemaVersion`. Exit codes in `AgentError.Code` never change.
7. Errors go to stderr and say how to fix the problem.
8. Tests use `FakeDesktop`. Never click, type or scroll on the machine you are running on without being asked to.
