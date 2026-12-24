# Tandem

**Switch the account Claude Code is signed in as, from the menu bar.**

Tandem keeps the sign-ins of several Claude accounts and swaps the one the
`claude` CLI uses. No browser sign-in each time, and running sessions keep
going: they pick up the new account on their next turn. Usage for the
5-hour and weekly windows is one click away, and the icon can warn you
before an account runs dry.

![Tandem popover](docs/screenshots/popover-default.png)

Tandem is unofficial and not affiliated with Anthropic. It reads and writes
the files and the Keychain entry that Claude Code owns, and it calls
endpoints that are not documented. Any Claude Code release can change them.
Check the terms of your Claude plan before you use it to move between
accounts.

## Install

Build from source. You need Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
git clone https://github.com/TadejPolajnar/tandem.git
cd tandem
brew install xcodegen
xcodegen generate --spec Project.json
xcodebuild -project Tandem.xcodeproj -scheme Tandem -configuration Release -destination 'platform=macOS' build
```

The app is in `~/Library/Developer/Xcode/DerivedData/Tandem-*/Build/Products/Release/`.
Copy `Tandem.app` to `/Applications` and open it. It lives in the menu bar
only. The project also opens in [Bitrig](https://bitrig.app).

macOS ties Keychain access to the app's signature. The default build has an
ad-hoc signature that changes with every build, so macOS asks for your
Keychain password again after an update. Click **Always Allow**. To stop
this, sign with your own certificate. Add these settings to the
`xcodebuild` command:

```bash
CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM=<your team ID>
```

Needs macOS 14 or later and Claude Code signed in with a Claude
subscription. API-key, Bedrock and Vertex setups are not supported.

## First run

1. Open the popover. Your current sign-in shows as **not saved yet**. Click
   **Save as account…** and give it a name and a color.
2. Click **Add account…** to sign in to the next one. Tandem runs
   `claude auth login`, waits for the browser, then restores the account you
   had before, or makes the new one active. Your choice.
3. Click a saved account to switch.

## What you get

- **Switching without a browser.** The tokens of all accounts live in one
  Keychain item that Tandem owns. A switch backs up `~/.claude.json`, writes the
  Keychain entry, changes only the `oauthAccount` key, reads both back and
  rolls back if either does not match. Undo is one click.
- **Running sessions stay safe.** Tandem counts running `claude`
  processes and asks, waits until they go idle, or switches at once.
- **Tokens that do not go stale.** Claude Code renews its tokens while you
  work. Tandem saves the live sign-in back before every switch and on a
  timer.
- **Usage at a glance.** Percent used and reset time for both windows, a
  quota ring in the menu bar if you want one, and an alert at a threshold
  you set. The alert suggests a switch; it never switches on its own.
- **Sign-ins made elsewhere** are noticed and offered for saving. Saved
  sign-ins are checked, and expired ones get a **Sign in again** button.
- **Automation.** Global ⌥⇧1…9 shortcuts, Shortcuts actions, a
  `tandem://use/<account>` URL scheme you enable in Settings, a `switcher`
  command-line tool, a status line file at `~/.claude/switcher/active`, and
  per-terminal config folders.

## Command line

Settings → Advanced installs `switcher`:

```
switcher use <account>     switch Claude Code to a saved account
switcher list              list saved accounts
switcher current           show the active account
switcher env <account>     print an export line for per-terminal mode
```

## Caveats

- Per-terminal mode writes a plain `.credentials.json` into each account's
  config folder under Application Support. Check that your Claude Code
  version reads it when `CLAUDE_CONFIG_DIR` is set.
- `claude auth login` runs as a child process. If your version needs a
  terminal, run it yourself. The add-account window keeps watching for the
  new sign-in.
- Some macOS versions refuse Option-based global hotkeys. Settings →
  Shortcuts tells you when that happens.
- The app is not sandboxed or notarized, and ships with a placeholder bundle
  identifier. Set your own in `Project.json` before you distribute a build.

## Contributing

Issues and pull requests are welcome. Keep changes small, follow
[Conventional Commits](https://www.conventionalcommits.org), and note
anything you could not test. CI builds every push with XcodeGen and
`xcodebuild`.

MIT — see [LICENSE](LICENSE).
