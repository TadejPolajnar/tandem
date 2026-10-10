# Tandem

Tandem is a macOS menu bar app that switches the account the Claude Code CLI is signed in as. You do not sign in again in the browser, and running CLI sessions keep going. They pick up the new account on their next turn.

Tandem is an unofficial tool. It is not affiliated with or endorsed by Anthropic. It reads and writes the files and Keychain entry that Claude Code uses, and it calls endpoints that are not documented. Any Claude Code release can change them. Read the terms of service for your Claude plan before you use it to move between accounts.

![Popover with the Work account active and a switch waiting for confirmation](docs/screenshots/popover-confirm.png)

## Features

- **Switch without a browser.** Each saved account keeps its tokens in the app's own Keychain items. A switch backs up `~/.claude.json`, writes the Keychain entry, changes only the `oauthAccount` key, reads both back, and rolls back if either does not match.
- **Running sessions are safe.** Tandem counts running `claude` processes and asks, waits until they go idle, or switches at once. You choose in Settings.
- **Tokens do not go stale.** The live sign-in is saved back before every switch and on a timer, because Claude Code renews its tokens while you work.
- **Usage at a glance.** The 5-hour and weekly windows show percent used and reset time. The menu bar can show a quota ring. An alert fires at a threshold you set, and it only suggests a switch.
- **Add accounts without a terminal.** Tandem runs `claude auth login`, waits for the browser sign-in, then lets you name and color the account.
- **Sign-ins made outside the app** are detected and offered for saving. Saved sign-ins are checked and marked when they expire.
- **Integrations.** Status line file at `~/.claude/switcher/active`, a `tandem://use/<account>` URL scheme (off until you allow it in Settings → Shortcuts), Shortcuts actions, a `switcher` command-line tool, global ⌥⇧1…9 shortcuts, and per-terminal config folders.

| Menu bar | Popover | Add account | Settings |
|---|---|---|---|
| ![Monogram](docs/screenshots/menubar-monogram.png) ![Near limit](docs/screenshots/menubar-near-limit.png) | ![After a switch](docs/screenshots/popover-switched.png) | ![Name the account](docs/screenshots/add-account-name.png) | ![General settings](docs/screenshots/settings-general.png) |

## Requirements

- macOS 14 or later.
- Claude Code signed in with a Claude subscription. API-key, Bedrock, and Vertex setups are not supported.

## Build

The project is described by `Project.json` in the [XcodeGen](https://github.com/yonaskolb/XcodeGen) format.

```sh
brew install xcodegen
xcodegen generate --spec Project.json
xcodebuild -project Tandem.xcodeproj -scheme Tandem -configuration Release -destination 'platform=macOS' build
```

The project also opens in [Bitrig](https://bitrig.app), where `bitrig build` does the same.

## First run

- The first switch asks for Keychain access to the "Claude Code-credentials" item. Click **Always Allow**. Tandem writes that item through the Security framework because the `security` tool truncates lines above 4 KB. A build that is not signed with a stable identity asks again after each rebuild.
- Tandem does not sign in on its own. Add your current account from the popover first.

## How a switch works

1. One switch runs at a time. The menu bar icon dims while a switch waits for idle sessions.
2. The live Keychain entry and `oauthAccount` are saved back into the active account.
3. `~/.claude.json` is backed up to `~/Library/Application Support/Tandem/Backups`.
4. The target tokens replace the `claudeAiOauth` object in the Keychain entry. Other keys in the entry are kept.
5. `~/.claude.json` is rewritten with only `oauthAccount` changed, through a temporary file and `rename`.
6. Both are read back. On a mismatch the previous `oauthAccount` and Keychain data are restored.

## Command-line tool

Settings → Advanced installs `switcher`:

```
switcher use <account>     switch Claude Code to a saved account
switcher list              list saved accounts
switcher current           show the active account
switcher env <account>     print an export line for per-terminal mode
```

## Known limits

- Per-terminal mode writes a plain `.credentials.json` into each account's config folder under Application Support. Check that your Claude Code version reads it when `CLAUDE_CONFIG_DIR` is set.
- `claude auth login` runs as a child process. If your version needs a terminal, run it yourself. The add-account window keeps watching for the new sign-in.
- Global shortcuts are fixed to Option-Shift plus a digit. Some macOS versions refuse Option-based hotkeys; Settings → Shortcuts reports it.
- The app is not sandboxed, not notarized, and uses a placeholder bundle identifier. Set your own identifier in `Project.json` before you distribute a build.

## License

MIT. See [LICENSE](LICENSE).
