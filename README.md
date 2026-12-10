# SleepToggle

A tiny macOS menu bar app for toggling `sudo pmset -a disablesleep`.

- 🫨 — sleep is disabled (the Mac stays awake, even with the lid closed)
- 🥱 — sleep is enabled (normal behavior)

## Features

- **Prevent Sleep** — toggle `disablesleep` on or off by hand at any time.
- **Auto-switch on Charger Plug/Unplug** (on by default) — turns Prevent Sleep on when you connect a charger and off when you disconnect. A manual toggle stays in effect until the next plug/unplug.
- **Launch at Login** (on by default) — start the app automatically when you log in. It is enabled once, the first time the app runs from `/Applications`; if you turn it off, it stays off.

The menu always reads the current state from `pmset -g`, so it stays correct if you change the setting from the terminal.

## Install from a release

1. Download `SleepToggle.zip` from the [Releases](../../releases) page, unzip it, and move `SleepToggle.app` to `/Applications`.
2. Remove the quarantine flag (see below) and open the app.

### Why macOS blocks the first launch

The app is only ad-hoc signed and not notarized by Apple, so when it's downloaded from the internet macOS adds a quarantine flag and Gatekeeper refuses to open it ("Apple could not verify…"). Either right-click the app → **Open** and confirm, or clear the flag in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/SleepToggle.app
```

This is only needed once per download. Builds you make yourself with `build.sh` aren't quarantined. Getting rid of this step entirely would require signing with a paid Apple Developer ID and notarizing the app.

## Build from source

Requirements:

- macOS 13 or later
- Xcode Command Line Tools (`xcode-select --install`) for `swiftc`

```sh
./build.sh            # builds build/SleepToggle.app
./build.sh --install  # builds and copies it to /Applications
```

If the app is running, quit it before reinstalling, then reopen it from `/Applications`.

## Passwordless toggling (recommended)

`pmset` needs root. Without extra setup, the app shows the macOS admin password dialog on every toggle. To avoid that, run once in a terminal:

```sh
./install-sudoers.sh
```

This adds `/etc/sudoers.d/sleeptoggle`, which lets your user run exactly `pmset -a disablesleep 0` and `pmset -a disablesleep 1` without a password — nothing else. The app tries `sudo -n` first and falls back to the password dialog if the rule isn't installed.

To remove it:

```sh
sudo rm /etc/sudoers.d/sleeptoggle
```

## Notes

- `disablesleep` is a global setting, not per power source, so the app does the charger-based switching itself by listening for power source changes.
- To reposition the icon in the menu bar, ⌘-drag it.
