# Prior art

What earlier tools taught us. Numbers are from 19 December 2026. Hintkey contains no code from any of these projects; only their public issues and READMEs were read.

| Project | License | State | Compatible with GPL-3.0 |
| --- | --- | --- | --- |
| [nchudleigh/vimac](https://github.com/nchudleigh/vimac) | GPL-3.0 | 3,698 stars, last push December 2022 | Yes |
| [nchudleigh/homerow](https://github.com/nchudleigh/homerow) | None. The repository is the issue tracker of a closed, paid app and holds no source. | 1,075 stars, 163 open issues | No code to reuse |
| [y3owk1n/neru](https://github.com/y3owk1n/neru) | MIT | 1,025 stars, very active. Go. macOS, Linux, Windows. | Yes, with notice |
| [dccif/KeySteer](https://github.com/dccif/KeySteer) | GPL-3.0 | 103 stars, active. Rust. | Yes |

## What people asked for

V is vimac, H is homerow.

| Request or bug | Issues | In Hintkey |
| --- | --- | --- |
| Hints on every display | H106, H70, V174, V308 | Front window of each display, one overlay per display |
| Shortcut has to be pressed twice, other shortcuts get stuck | H212, H201 | A key-up is swallowed only if its key-down was |
| Labels fail with Japanese, Korean and other input methods | H208, H211, H210 | Keys are read through the ASCII-capable layout |
| Seconds of delay, huge tables | V170, V221, V236, V449 | Parallel scan, visible rows only, short timeouts, deadline |
| Labels change every time | H75, V312 | Labels depend only on position, in reading order |
| Confirming a label with Return is slow | H40, H17 | The last letter clicks |
| Menus close when hints start | H108, V77 | The overlay never takes focus, and open menus are scanned alone |
| Move the pointer without clicking | H51 | ⌥ |
| `gg`, `G`, choice of scroll area, largest area first | V146, H60, V418 | Done |
| Pointer stays where scrolling left it | V116 | Returned when scroll mode ends |
| Return the pointer, or leave it, after a click | V412, V251 | Setting |
| Hotkey should also leave or switch modes | V385 | Done |
| Labels cover each other | V181 | Badges move aside |
| Dock and status items | V179, V76 | Done |
| Frequent analytics calls | H98 | No networking at all |
| ⌃Space is a bad default | V201 | ⌃⌥F |
| Chrome, Electron, Arc, VS Code, Slack, Notion | V78, V342, V347, H31, H124, H133 | Asked for their pages on first use. Not yet tried on the real apps. |
| Exclude apps | H35, H136, V139, V145 | Setting. The shortcuts go straight to those apps. |
| Choose label characters | H28, H37 | Setting |
| Stay in hint mode after a click | H36, H165, H179, V331, V468 | Planned |
| Different scroll keys | H94, H57 | Planned |
| Command-click | V204 | Open question: ⌘ is double-click |
| Drag, select and copy text | V383, H66, H153 | Not planned yet |

`AXManualAccessibility` and `AXEnhancedUserInterface` make Chromium build its tree, but V325, V351 and V382 report broken arrow keys and window managers when they are switched on everywhere. So `WebAccessibility` uses `AXManualAccessibility` for Electron and `AXEnhancedUserInterface` only for other Chromium apps, for one app at a time, and turns them off after ten minutes without use. It leaves them alone if something else, such as VoiceOver, turned them on.
