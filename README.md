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

It needs an internet connection and offers a text UI to connect if there is none. The installer asks for language, keyboard, time zone, disk (btrfs with subvolumes or ext4, zram swap or none), boot splash, computer name, user and root account (same password as the user, disabled, or its own). A summary is shown before anything is written to disk. It does not ask about desktops or apps. `archinstall` only runs underneath as the engine.

Once the base system is installed, the installer runs the desktop stage (`porphyx setup`) inside the new system: it installs Umbriel, Noctalia and a fixed app set, deploys the dotfiles and sets up greetd. Reboot and log in through the Noctalia greeter.

If the desktop stage reports errors, the base system is already installed. Log in on the TTY with your user and run `porphyx setup` again; the log path is shown by the installer.

Optional variables for `porphyx setup`: `PORPHYX_REPO` (clone location, default `~/porphyx`), `PORPHYX_AUR_CACHE` and `PORPHYX_ASSUME_YES=1` (build AUR packages without showing the PKGBUILDs).

### On an existing Arch install

Not tested outside the ISO:

```bash
git clone https://github.com/kyulovesfc/porphyx.git ~/porphyx
bash ~/porphyx/porphyx/porphyx-setup.sh
```

The ISO also carries `porphyx-patch` (in `/opt/porphyx`). On a system that already uses btrfs and systemd-boot, it applies what a clean install ships: Plymouth theme, initramfs hooks, snapshots with boot entries, sbctl signing and ESP permissions. It does not reinstall anything or touch `/home`, and it is idempotent. `sudo porphyx-patch --check` only shows what it would do.

## Boot, snapshots and Secure Boot

**Bootloader.** systemd-boot only. The boot splash menu offers a black screen with no text on boot or shutdown (the default and recommended option) or no splash.

**Kernels.** The Porphyx (EAC) kernel (the CachyOS `linux-cachyos-eac` build) is always installed. It is signed and, with systemd-boot, includes Easy Anti-Cheat support. `linux-lts` is always installed as the safe fallback, and so is the Arch `linux` kernel. The boot menu lists `Porphyx` (Arch kernel), `Porphyx (EAC)` and the LTS entry, in that order; `Porphyx` (Arch kernel) is the default; pick `Porphyx (EAC)` for games that use Easy Anti-Cheat.

**Snapshots.** On btrfs the installer creates the subvolumes `@`, `@home`, `@log`, `@pkg` and `@.snapshots` and configures snapper: 3 daily, 1 weekly and 1 monthly snapshot, plus an initial one after the first boot. Snapshots show up as systemd-boot entries. A snapshot boots as a writable overlay in RAM, so changes made while booted from one are not kept.

**Secure Boot.** For EAC, enroll the keys once with `sudo porphyx-secureboot` (the firmware must be in Setup Mode first: clear the Secure Boot keys in the BIOS). It enrolls the Porphyx keys, the Microsoft keys and, when present, the CachyOS EAC CA. `sudo porphyx-secureboot --check` only reports the state. `sbctl verify` lists the EAC kernel as unsigned: that is expected, because CachyOS signs it. Never run `sbctl sign` on it, or Easy Anti-Cheat rejects the kernel.

**GPU.** The installer detects NVIDIA, AMD, Intel and virtio GPUs and adjusts the driver packages and services to what it finds.

## Porphyx tools

Commands you run yourself on an installed system. Each one with `--check` only reports what it would do.

| Command | What it does | What it does not touch |
|---|---|---|
| `porphyx sync [--check]` | Runs `git pull --ff-only` in `~/porphyx` and re-applies the repo's user config to `~/.config`: Noctalia (palettes, templates, config files), Umbriel (config and effects), foot, and Zed and mpv when installed. Then it validates both configs, reloads the Noctalia palette and templates, and restores its backups if a validation fails. Every file it replaces is first copied next to it as `.bak.<timestamp>`. | Packages, `sudo`, `/etc`, gsettings, Noctalia's `settings.toml` (your UI choices), `outputs.toml` and `zz-lockscreen.toml` (they depend on your monitors). |
| `porphyx update [--check]` | Runs `git pull --ff-only` in `~/porphyx`, moves the system to the repo's Arch snapshot and `[porphyx]` packages, takes pre/post snapshots and refreshes the boot entries. `--check` only lists what would be upgraded, without `sudo`. | User config in `~/.config` (use `sync`). |
| `porphyx setup` | Installs the packages and dotfiles of the second stage (runs `install.sh`) and installs the `porphyx` command itself in `/usr/local/bin`. Run it as your user, not as root. | Disk layout, bootloader and kernels. |
| `sudo porphyx-secureboot [--check]` | Enrolls the Porphyx, Microsoft and CachyOS EAC CA keys with `sbctl`, so Easy Anti-Cheat works with the EAC kernel. It refuses to enroll if a boot file is unsigned. | The BIOS: you must put the firmware in Setup Mode yourself. |
| `sudo porphyx-patch [--check]` | Brings an already installed system (btrfs + systemd-boot) up to what a clean install ships: Plymouth theme, initramfs hooks, snapshots with boot entries, sbctl signing and ESP permissions. Idempotent. Lives in `/opt/porphyx` on the ISO. | Packages and `/home`. |
| `porphyx-arduino` | Installs Arduino IDE 2 from the AUR on demand. Optional `PORPHYX_ARDUINO_PIN=<AUR commit>` pins a version. | The base install: Arduino is not part of it. |
| `rotate-backups.sh [N]` | Keeps only the N most recent backups per base file (default 3). Handy for the `.bak.*` files that `sync` and `install.sh` leave behind. | Anything that is not a backup. |

**Snapshots.** `snapper` works as usual (`snapper list`, `sudo snapper -c root create --description "..."`). The boot entries for the latest snapshots are regenerated automatically, so there is nothing to run by hand.

**Getting repo changes without a new ISO.** The installer pins the commit the ISO was built from. After installing, `porphyx sync` brings in config changes (palette, keybinds, Noctalia settings) and `porphyx update` brings in package upgrades. Installer changes need a new ISO.

## What is included

| Layer | Component |
|---|---|
| Base | Arch Linux, systemd-boot, btrfs (with snapper snapshots you can boot from) or ext4, NetworkManager, zram swap, PipeWire, Bluetooth, keyd, Plymouth, ufw |
| Kernels | Arch `linux` (default), Porphyx EAC kernel, `linux-lts` |
| Desktop | Umbriel with Noctalia, the only session |
| Shell | Noctalia v5: bar, launcher, control center, OSD, lock screen and plugins |
| Login | greetd + noctalia-greeter, with a per-output blur on the greeter background |
| Files | Luciole, Papirus icons |
| Terminal | foot, zsh with oh-my-zsh, powerlevel10k, zoxide, eza and fzf |
| Apps | Zen Browser, Zed, Wine, ArtCraft launcher, Shelly, vim, mpv and imv. Anything else is up to you |

## Package sources

`core`, `extra` and `multilib` follow one dated snapshot of the Arch Linux Archive (`porphyx/snapshot.conf`), so the base only moves when the repo moves it. Downloads go through `porphyx-mirror`, a local helper that fetches in parallel, with the archive as fallback.

The `[porphyx]` repo (GitHub release `repo`, signed, `SigLevel = Required`) comes before `core`. It carries Umbriel, Noctalia and noctalia-greeter, Luciole, Zen Browser, Shelly and the pacman it needs, ArtCraft, lavat, the zsh theme and the EAC kernel with its NVIDIA module.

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
| `Mod+M` | Cycle the workspace layout (scrolling, dwindle, stacking) |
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
| `porphyx/` | The `porphyx` command, `porphyx-setup.sh`, the AUR fallback installer, the repo setup (`repos.sh`, `snapshot.conf`) and the package and desktop lists |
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
