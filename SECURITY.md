# Security

Hintkey can read the screen's accessibility tree, see key presses and click, so security reports are taken seriously.

Please report vulnerabilities through [a private advisory](https://github.com/gray-seven/hintkey/security/advisories/new), not a public issue. Include the Hintkey and macOS versions and the steps to reproduce.

Only the latest release receives fixes.

## What Hintkey promises

- No network connections.
- Keys are compared with your shortcuts in memory. They are never stored or logged.
- The contents of text fields are not read.
- Logs of the app contain counts and durations only.
- `hintkey`, the tool for AI agents, reads and uses only apps a person has allowed, asks before it acts unless told not to, and logs each action without typed text or titles. These are guard rails, not a sandbox: a program that runs as you can change the list.
