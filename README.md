# Porphyx Linux

A lightweight Arch Linux with a Noctalia desktop: the Umbriel Wayland compositor, the Noctalia v5 shell and a greetd login, installed from its own ISO in two phases.

> **Status:** in development. The new installer is still being tested in a virtual machine; testing on real hardware is pending.

## Download

**[porphyx-latest-x86_64.iso](https://github.com/kyulovesfc/porphyx/releases/download/iso/porphyx-latest-x86_64.iso)** (UEFI only)

Or from any Linux terminal, which also verifies the sha256:

```bash
curl -fsSL https://raw.githubusercontent.com/kyulovesfc/porphyx/main/get-iso.sh | bash
```

To write it straight to a USB stick (it asks you to type `BORRAR` before erasing anything):

```bash
curl -fsSL https://raw.githubusercontent.com/kyulovesfc/porphyx/main/get-iso.sh | USB=/dev/sdX bash
```

## Installation

Porphyx installs in two phases. Both need an internet connection and offer a text UI to connect if there is none.

**Phase 1: base system.** Boot the ISO and run:

```bash
porphyx-install
```

A text installer with one page per step: network, language, keyboard, time zone, disk (btrfs with subvolumes or ext4, zram swap or none), boot splash theme, host name and user, desktops and apps. A summary is shown before anything is written to disk. `archinstall` only runs underneath as the engine. Reboot when it finishes.

**Phase 2: desktop.** Log in on the TTY with your user and run:

```bash
porphyx setup
```

It installs the desktops and apps you picked in phase 1, deploys the dotfiles and sets up greetd. It asks for sudo once. Reboot and pick a session in the Noctalia greeter.

Optional variables: `PORPHYX_REPO` (clone location, default `~/porphyx`), `PORPHYX_AUR_CACHE`, `PORPHYX_ASSUME_YES=1` (build AUR packages without showing the PKGBUILDs), `PORPHYX_DESKTOP="umbriel labwc"` (or `none`), `PORPHYX_APPS`, `PORPHYX_DEFAULTS=1` (skip the menus) and `PORPHYX_RESELECT=1` (choose again instead of using the saved selection).

### On an existing Arch install

Not tested outside the ISO:

```bash
git clone https://github.com/kyulovesfc/porphyx.git ~/porphyx
bash ~/porphyx/porphyx/porphyx-setup.sh
```

## What is included

| Layer | Component |
|---|---|
| Base | Arch Linux, Porphyx EAC kernel (default, CachyOS EAC build) plus `linux-lts` (and optionally the Arch `linux` kernel), systemd-boot, btrfs (with automatic snapper snapshots you can boot from) or ext4, NetworkManager, zram swap, PipeWire, Bluetooth, keyd |
| Desktops | Umbriel and Labwc, both with Noctalia and both preselected. They can be installed side by side |
| Shell | Noctalia v5: bar, launcher, control center, OSD, lock screen and plugins |
| Login | greetd + noctalia-greeter |
| Files | Luciole, Papirus icons |
| Terminal | foot, zsh with oh-my-zsh, powerlevel10k, zoxide, eza and fzf |
| Browser | Zen Browser |
| Packages | Shelly: pacman, AUR and Flatpak manager |
| Extras | flatpak, cava, cmatrix, lavat, tty-clock, playerctl |

Umbriel, powerlevel10k, Zen Browser, Shelly and the EAC kernel come precompiled from the `[cachyos]` pacman repo. Luciole, lavat, oh-my-zsh and ArtCraft come from the `[porphyx]` repo (unsigned, GitHub release `repo`). Flatseal, Spotify, LibreOffice and `linux-lts` come from the official repos, so `porphyx setup` compiles nothing. The AUR is only the fallback if a repo is unreachable.

## Keybindings

`Mod` is the Super key. The full list is in `config/umbriel/config.toml` and can be edited with `umbriel-keybinds`. `Mod+Shift+Escape` opens the cheatsheet.

| Shortcut | Action |
|---|---|
| `Mod+Return` | Terminal (foot) |
| `Mod+Space` / `Mod+S` | Launcher / Noctalia control center |
| `Mod+B` / `Mod+E` | Zen Browser / Luciole |
| `Mod+Alt+L` | Lock session |
| `Mod+Q` | Close window |
| `Mod+Z` | Show or hide the terminal scratchpad |
| `Mod+Shift+Z` | Send the focused window to the scratchpad, or bring it back |
| `Mod+T` / `Mod+F` | Toggle floating / maximize column |
| `Mod+O` | Overview |
| `Mod+1`..`9` | Go to workspace |
| `Print` | Region screenshot |

Volume, brightness and media keys go through Noctalia, with an OSD.

## Building the ISO

From an Arch system with `archiso`, `git`, `python` and `sudo`:

```bash
cd ~/porphyx
iso/check-packages.sh   # check that target-packages.txt resolves on plain Arch
iso/build-iso.sh        # writes the ISO to iso/out/
```

Everything must be committed: `porphyx/porphyx` is taken from `HEAD`.

## Repository layout

| Path | Description |
|---|---|
| [`install.sh`](install.sh) | Deploys dotfiles and configures Umbriel, Noctalia and the apps; called by `porphyx setup` |
| `porphyx/` | The `porphyx` command, `porphyx-setup.sh`, the AUR fallback installer and package lists |
| `iso/` | ISO build: archiso profile, `porphyx-installer` (text installer), branding |
| [`config/`](config/README.md) | Dotfiles: Noctalia, Umbriel, foot, zsh |
| [`bin/`](bin/README.md) | Scripts installed to `~/.local/bin` |
| [`greeter-setup/`](greeter-setup/README.md) | greetd + noctalia-greeter |
| `logind/` | Power button: short press locks and suspends, long press powers off |
| [`docs/`](docs/) | Detailed install notes (in Spanish) |

## Limitations

- The base is fixed for an AMD iGPU and an NVIDIA dGPU (`mesa`, `vulkan-radeon`, `nvidia-open-lts`).
- UEFI only.
- The installer has not been fully tested on real hardware yet.
- Umbriel and Noctalia are under active development and their config schema may change.
