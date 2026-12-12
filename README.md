# Porphyx Linux

A lightweight Arch Linux with a Noctalia desktop: the Umbriel Wayland compositor, the Noctalia v5 shell and a greetd login, installed from its own ISO.

> **Status:** in development. The ISO installs a working system. Umbriel and Noctalia are under active development, so their config schema may change between versions.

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

Boot the ISO and run:

```bash
porphyx-install
```

It needs an internet connection and offers a text UI to connect if there is none. The installer is a text UI with one page per step: language, keyboard, time zone, disk (btrfs with subvolumes or ext4, zram swap or none), boot splash, kernels, host name and user, root account (same password as the user, disabled, or its own), desktops and apps. A summary is shown before anything is written to disk. `archinstall` only runs underneath as the engine.

Once the base system is installed, the installer runs the desktop stage (`porphyx setup`) inside the new system: it installs the desktops and apps you picked, deploys the dotfiles and sets up greetd. Reboot and pick a session in the Noctalia greeter.

If the desktop stage reports errors, the base system is already installed. Log in on the TTY with your user and run `porphyx setup` again; the log path is shown by the installer.

Optional variables for `porphyx setup`: `PORPHYX_REPO` (clone location, default `~/porphyx`), `PORPHYX_AUR_CACHE`, `PORPHYX_ASSUME_YES=1` (build AUR packages without showing the PKGBUILDs), `PORPHYX_DESKTOP="umbriel labwc"` (or `none`), `PORPHYX_APPS`, `PORPHYX_DEFAULTS=1` (skip the menus) and `PORPHYX_RESELECT=1` (choose again instead of using the saved selection).

### On an existing Arch install

Not tested outside the ISO:

```bash
git clone https://github.com/kyulovesfc/porphyx.git ~/porphyx
bash ~/porphyx/porphyx/porphyx-setup.sh
```

The ISO also carries `porphyx-patch` (in `/opt/porphyx`). On a system that already uses btrfs and systemd-boot, it applies what a clean install ships: Plymouth theme, initramfs hooks, snapshots with boot entries, sbctl signing and ESP permissions. It does not reinstall anything or touch `/home`, and it is idempotent. `sudo porphyx-patch --check` only shows what it would do.

## Boot, snapshots and Secure Boot

**Bootloader.** systemd-boot only. The boot splash menu offers a black screen with no text on boot or shutdown (the default and recommended option), no splash, or the Plymouth themes `bgrt` and `fade-in`.

**Kernels.** The Porphyx kernel (the CachyOS `linux-cachyos-eac` build) is always installed and is the default. It is signed and, with systemd-boot, includes Easy Anti-Cheat support. `linux-lts` is always installed as the safe fallback, and the Arch `linux` kernel is optional.

**Snapshots.** On btrfs the installer creates the subvolumes `@`, `@home`, `@log`, `@pkg` and `@.snapshots` and configures snapper: 3 daily, 1 weekly and 1 monthly snapshot, plus an initial one after the first boot. Snapshots show up as systemd-boot entries. A snapshot boots as a writable overlay in RAM, so changes made while booted from one are not kept.

**Secure Boot.** For EAC, enroll the keys once with `sudo porphyx-secureboot` (the firmware must be in Setup Mode first: clear the Secure Boot keys in the BIOS). It enrolls the Porphyx keys, the Microsoft keys and, when present, the CachyOS EAC CA. `sudo porphyx-secureboot --check` only reports the state.

**GPU.** The installer detects NVIDIA, AMD, Intel and virtio GPUs and adjusts the driver packages and services to what it finds.

## What is included

| Layer | Component |
|---|---|
| Base | Arch Linux, systemd-boot, btrfs (with snapper snapshots you can boot from) or ext4, NetworkManager, zram swap, PipeWire, Bluetooth, keyd, Plymouth |
| Kernels | Porphyx EAC kernel (default), `linux-lts`, optionally the Arch `linux` kernel |
| Desktops | Umbriel and Labwc, both with Noctalia and both preselected. They can be installed side by side |
| Shell | Noctalia v5: bar, launcher, control center, OSD, lock screen and plugins |
| Login | greetd + noctalia-greeter, with a per-output blur on the greeter background |
| Files | Luciole, Papirus icons |
| Terminal | foot, zsh with oh-my-zsh, powerlevel10k, zoxide, eza and fzf |
| Browser | Zen Browser |
| Apps | Chosen by category in the installer: Internet, Multimedia, Development, Games, Graphics, Office, System and Utilities, or none at all with the terminal-only option. Shelly (pacman, AUR and Flatpak manager) is preselected |
| Extras | flatpak, cava, cmatrix, lavat, tty-clock, playerctl |

powerlevel10k, Zen Browser, Shelly and the EAC kernel come precompiled from the `[cachyos]` pacman repo. Umbriel, Noctalia and noctalia-greeter, Luciole, lavat, oh-my-zsh and ArtCraft come from the `[porphyx]` repo (unsigned, GitHub release `repo`); Umbriel, Noctalia and Luciole are frozen builds of the official Arch packages. Flatseal, Spotify, LibreOffice and `linux-lts` come from the official Arch repos, so `porphyx setup` compiles nothing. The AUR is only the fallback if a repo is unreachable.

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
| `Mod+M` | Cycle the workspace layout (dwindle, scrolling, stacking) |
| `Mod+T` / `Mod+F` | Toggle floating / maximize column |
| `Mod+P` | Pin the window |
| `Mod+O` | Overview |
| `Mod+1`..`9` | Go to workspace |
| `Print` | Region screenshot |

Volume, brightness and media keys go through Noctalia, with an OSD. The power button locks and suspends on a short press and powers off on a long press.

## Building the ISO

From an Arch system with `archiso`, `git`, `python` and `sudo`:

```bash
cd ~/porphyx
iso/check-packages.sh   # check that target-packages.txt resolves on plain Arch
iso/build-iso.sh        # writes the ISO to iso/out/
```

Everything must be committed: `porphyx/porphyx` is taken from `HEAD`, and the installer stage installs exactly the commit the ISO was built from.

## Repository layout

| Path | Description |
|---|---|
| [`install.sh`](install.sh) | Deploys dotfiles and configures Umbriel, Noctalia and the apps; called by `porphyx setup` |
| `porphyx/` | The `porphyx` command, `porphyx-setup.sh`, the AUR fallback installer, the repo setup (`cachyos-repo.sh`) and the package and desktop lists |
| `iso/` | ISO build: archiso profile, `porphyx-installer` (text installer) and the tools it ships in `overlay/airootfs/opt/porphyx` (kernels, snapshots, Secure Boot, patch, stage) |
| [`config/`](config/README.md) | Dotfiles: Noctalia, Umbriel, Labwc, foot, zsh |
| [`bin/`](bin/README.md) | Scripts installed to `~/.local/bin` |
| [`greeter-setup/`](greeter-setup/README.md) | greetd + noctalia-greeter and the greeter blur |
| `logind/`, `keyd/` | Power button behavior, and a keyd service tweak |
| `assets/` | Cursor theme and the foot theme seed |
| [`docs/`](docs/) | Detailed install notes (in Spanish) |

## Limitations

- UEFI only.
- Snapshots need the btrfs layout, and both snapshots and the EAC kernel need systemd-boot.
- EAC needs Secure Boot enabled with the keys enrolled (see above).
- Umbriel and Noctalia are under active development and their config schema may change.
