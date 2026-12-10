# SleepToggle

A tiny macOS menu bar app for toggling `sudo pmset -a disablesleep`.

- 🫨 — sleep is disabled (the Mac stays awake, even with the lid closed)
- 🥱 — sleep is enabled (normal behavior)

## Features

- **Prevent Sleep** — toggle `disablesleep` on or off by hand at any time.
- **Auto-switch on Charger Plug/Unplug** (on by default) — turns Prevent Sleep on when you connect a charger and off when you disconnect. A manual toggle stays in effect until the next plug/unplug.
- **Launch at Login** (on by default) — start the app automatically when you log in. It is enabled once, the first time the app runs from `/Applications`; if you turn it off, it stays off.

The menu always reads the current state from `pmset -g`, so it stays correct if you change the setting from the terminal.

## Requirements

- macOS 13 or later
- Xcode Command Line Tools (`xcode-select --install`) for `swiftc`

## Build and install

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
