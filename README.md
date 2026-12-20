<!-- GitHub social preview: upload design/hero/social-preview.png in Settings > General > Social preview. -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="design/hero/hero-dark.png">
  <img src="design/hero/hero-light.png" alt="Let the mouse sleep. A Mac window where every control carries a two-letter label, and a computer mouse asleep under a quilt of keys.">
</picture>

# Hintkey

**Click and scroll anything on your Mac without touching the mouse.**

[![CI](https://github.com/gray-seven/hintkey/actions/workflows/ci.yml/badge.svg)](https://github.com/gray-seven/hintkey/actions/workflows/ci.yml)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)

Press a shortcut and every button, link and field gets a one or two letter label. Type the label to click it. If you know Vimium from the browser, this is the same idea for every app.

<!-- TODO before launch: replace demo.gif with a recording of the real app. -->
<p align="center">
  <img src="design/hero/demo.gif" width="800" alt="Labels appear over a window. Typing G, then J opens a row. Holding Shift opens a context menu. Typing part of a name finds the Merge button.">
  <br>
  <sub>Animated mockup, not a screen recording. A recording of the real app will replace it.</sub>
</p>

Hintkey is free, open source and native. It makes no network connections.

## Install

**0.1.0 is a preview.** It has been used by hand in Finder on one Mac. Safari, Chrome, Electron apps and a second display still need testing on real machines, so please [report what breaks](https://github.com/gray-seven/hintkey/issues).

Download the DMG from the [releases page](https://github.com/gray-seven/hintkey/releases), open it and drag Hintkey to Applications. It is signed and notarized by Apple, and needs macOS 14 or later.

To build it yourself you need Xcode 16 or later:

```sh
git clone https://github.com/gray-seven/hintkey.git
cd hintkey
scripts/bundle.sh
open dist/Hintkey.app
```

On first launch Hintkey explains which permission it needs and waits until you have granted it.

## Use

| Mode | Default shortcut | What it does |
| --- | --- | --- |
| **Hints** | <kbd>⌃</kbd><kbd>⌥</kbd><kbd>F</kbd> | Labels everything clickable. Type a label to click it. |
| **Search** | <kbd>⌃</kbd><kbd>⌥</kbd><kbd>/</kbd>, or <kbd>/</kbd> while hints are showing | Type part of a name, <kbd>⇥</kbd> for the next match, <kbd>↩</kbd> to click. |
| **Scroll** | <kbd>⌃</kbd><kbd>⌥</kbd><kbd>J</kbd> | Scrolls with the keys below. |

<kbd>⎋</kbd> leaves any mode. In Settings you can change the three shortcuts, the look, size and letters of the labels, choose apps that Hintkey leaves alone, and open it at login.

**While clicking**, hold a key on the last letter of the label, or on <kbd>↩</kbd> in search:

| Key | Action |
| --- | --- |
| none | Click |
| <kbd>⇧</kbd> | Right-click |
| <kbd>⌘</kbd> | Double-click |
| <kbd>⌥</kbd> | Only move the pointer there |

The small bar on each label sits under the next letter to type. While you hold a key it changes shape to show what the click will do.

**While scrolling:**

| Key | Action |
| --- | --- |
| <kbd>H</kbd> <kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd> or arrows | Scroll, hold <kbd>⇧</kbd> to go faster |
| <kbd>D</kbd> <kbd>U</kbd> | Half a page down or up |
| <kbd>G</kbd><kbd>G</kbd> and <kbd>⇧</kbd><kbd>G</kbd> | Top and bottom |
| <kbd>1</kbd>–<kbd>9</kbd> or <kbd>⇥</kbd> | Choose another scroll area |

## What it gets right

These come from reading the issues people filed against earlier tools ([notes](docs/PRIOR_ART.md)):

- **Type ahead.** Keys count from the moment you press the shortcut, even before the labels are drawn.
- **Stable labels.** The same window gets the same labels every time, in reading order.
- **Several displays.** Labels cover the front window on each display.
- **Any input method.** Labels work while a Vietnamese, Japanese, Chinese or Korean input method is active.
- **Menus stay open.** Open a menu and press the shortcut again to label its items.
- **Hung apps do not hang Hintkey.** Scans run in parallel and stop at a deadline.

## How it compares

| | Hintkey | [Homerow](https://www.homerow.app) | [Neru](https://github.com/y3owk1n/neru) | [Vimac](https://github.com/nchudleigh/vimac) | [Shortcat](https://shortcat.app) |
| --- | --- | --- | --- | --- | --- |
| Price | Free | Paid, one-time | Free | Free | Free |
| Source | GPL-3.0 | Closed | MIT | GPL-3.0 | Closed |
| Built with | Swift, AppKit | – | Go | Swift | – |
| Status in December 2026 | New | Active | Active | Last commit in 2022 | – |

Neru does more: grids, macros, Linux and Windows. Hintkey is for people who want a small Mac app that works after one permission dialog.

## Speed

The goal is labels on screen within 150 ms in ordinary apps. So far this has only been measured on a test window with 200 buttons, 40 runs, on an Apple M2 with macOS 26.3:

| | Median | 95th percentile |
| --- | --- | --- |
| Scan | 30 ms | 39 ms |
| Scan, labels and drawing | 33 ms | 42 ms |

Real apps answer more slowly. Their numbers will be added once they have been measured on an idle Mac. To measure one yourself, start this and switch to the app:

```sh
swift run -c release hintkey-bench 30
```

The Hintkey menu also shows how long the last scan took.

## Questions

**Why does it need the Accessibility permission?**
macOS requires it for the three things Hintkey does: reading which buttons are on screen, receiving keys while labels are showing, and clicking.

**Can it see what I type?**
The permission would allow it, so here is what the code does. Outside a mode, each key is compared with your three shortcuts and passed on. Nothing is stored or logged. The contents of text fields are never read. See [`KeyRouter.swift`](Sources/HintkeyCore/KeyRouter.swift) and [`AXElement.swift`](Sources/HintkeyCore/AXElement.swift).

**Does it connect to the internet?**
No. There is no analytics, no account and no networking code. A future version will add update checks, and this answer will say so.

**The shortcut does nothing.**
Open the Hintkey menu. If it says an app is protecting password input, leave the password field. If the permission is on but Hintkey disagrees, remove it from the Accessibility list and add it again.

**Chrome, VS Code or Slack take a moment the first time.**
Those apps describe their pages to other apps only on request. Hintkey makes the request when you first use it in such an app, and takes it back when you have not used it there for ten minutes, because it can confuse window managers. This is new and has only been tested against simulated apps, so reports are welcome.

## For AI agents

Agents that control a Mac usually look at screenshots and guess coordinates. `hintkey` gives them a list instead: every clickable element of an app, with a label, role, title and frame. It is a command line tool and an MCP server, and comes inside the app at `Hintkey.app/Contents/Helpers/hintkey`. From a checkout, use `swift run hintkey-cli`.

```sh
hintkey doctor                                    # is the permission there? If not, which switch?
hintkey apps                                      # running apps and their bundle identifiers
hintkey apps allow com.apple.finder               # a person has to run this one
hintkey list --app com.apple.finder --json
hintkey click f --app com.apple.finder            # a label from the list, or a title
```

```json
{"app":{"allowed":true,"bundle_id":"com.example.mail","name":"Mail"},"complete":true,"elements":[{"frame":{"height":20,"width":80,"x":10,"y":0},"label":"f","role":"AXButton","title":"Send"}],"schema":1,"scroll_areas":[{"frame":{"height":600,"width":400,"x":0,"y":0},"number":1}]}
```

| Command | MCP tool | What it does |
| --- | --- | --- |
| `apps` | `list_apps` | Running apps, and which ones are allowed |
| `list` | `list_elements` | Clickable elements and scroll areas |
| `click` | `click_element` | Click, right-click, double-click or move, by label or title |
| `type` | `type_text` | Type text |
| `scroll` | `scroll` | Scroll one area |
| `focus` | `focus_app` | Bring an app to the front |

`hintkey --help` lists the exit codes. To use the MCP server, add this to the configuration of your client:

```json
{"mcpServers": {"hintkey": {"command": "/Applications/Hintkey.app/Contents/Helpers/hintkey", "args": ["mcp"]}}}
```

**What keeps it in check**

- It can only read and use apps you have allowed. The list starts empty.
- It asks before every action: in the terminal, or through the MCP client. Where nobody can be asked, it does nothing. `--yes` turns the questions off, but not the list.
- Right before a click it looks again. If the element moved, changed or is covered, nothing is clicked.
- Actions are logged in `~/Library/Application Support/Hintkey/agent-log.jsonl`, without typed text or titles.

These are guard rails, not a sandbox. A program that already runs as you can edit the list itself. macOS grants the Accessibility permission to the app that starts `hintkey`, such as your terminal, so everything else in that app gets it as well.

**State:** `doctor`, `apps`, `list` and the MCP server have run against a real Mac and Finder. `click`, `type`, `scroll` and `focus`, with the checks before them, have so far only been tested against a simulated screen. MCP clients have to support [elicitation](https://modelcontextprotocol.io/specification/2025-11-25/client/elicitation) to confirm actions. `type` refuses to work while an input method such as Telex or Pinyin is active.

## Contributing

Bug reports about specific apps are especially useful. See [CONTRIBUTING.md](CONTRIBUTING.md). Coding agents should read [AGENTS.md](AGENTS.md).

## License

[GPL-3.0](LICENSE). You can use, study, change and share Hintkey, and versions you distribute have to stay open too. That keeps it from being repackaged as a closed app. The copyright holder may also offer it under other terms, for example for a paid edition that funds the work, so contributions come with the [terms in CONTRIBUTING.md](CONTRIBUTING.md#license-of-contributions).

The bundled fonts Space Mono, Archivo and Unbounded are under the [SIL Open Font License](design/LICENSES.md).
