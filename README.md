# Porphyx Linux

A lightweight Arch Linux with a Noctalia desktop: the Umbriel Wayland compositor, the Noctalia v5 shell and a greetd login, installed from its own ISO.

> **Status:** in development. The ISO installs a working system. Umbriel and Noctalia are under active development, so their config schema may change between versions.

## Contents

1. [Quick reference](#quick-reference)
2. [Rules that must not be broken](#rules-that-must-not-be-broken)
3. [Download](#download)
4. [Installation](#installation)
5. [Commands](#commands)
6. [Updates and trust](#updates-and-trust)
7. [Boot, kernels and Secure Boot](#boot-kernels-and-secure-boot)
8. [Snapshots and recovery](#snapshots-and-recovery)
9. [What is included](#what-is-included)
10. [Package sources](#package-sources)
11. [Keybindings](#keybindings)
12. [Development](#development)
13. [Limitations](#limitations)

## Quick reference

| I want to | Run | Changes the system | Source file |
|---|---|---|---|
| Install from the live ISO | `porphyx-install` | Yes, wipes the chosen disk | `iso/overlay/airootfs/opt/porphyx/porphyx-installer` |
| Get new packages | `porphyx update` | Yes | `porphyx/porphyx-update.sh` |
| Preview new packages | `porphyx update --check` | Only pulls `~/porphyx` | `porphyx/porphyx-update.sh` |
| Get new config | `porphyx sync` | User config only | `porphyx/porphyx-sync.sh` |
| Check that it is safe to reboot | `porphyx doctor` | No | `porphyx/porphyx-doctor.sh` |
| Read the recovery guide offline | `porphyx recovery` | No | `docs/recovery.md` |
| Go back to a snapshot | `porphyx rollback` | Yes, replaces `@` | `porphyx/porphyx-rollback.sh` |
| Re-run the desktop stage | `porphyx setup` | Yes | `porphyx/porphyx-setup.sh` |
| Set up Secure Boot | `sudo porphyx-secureboot` | Firmware keys | `iso/overlay/airootfs/opt/porphyx/` |

The `porphyx` dispatcher is `porphyx/porphyx`, installed to `/usr/local/bin/porphyx`. It works on the clone in `~/porphyx` (override with `PORPHYX_REPO`).

## Rules that must not be broken

For anyone, human or AI agent, changing this repo or an installed system.

| Rule | Why |
|---|---|
| Every commit on `main` and `dev` is signed with a key listed in `porphyx/allowed_signers`. | `update` and `sync` refuse anything else. |
| Do not commit, merge or edit from the GitHub web UI. | Those commits are not signed with that key. |
| Land changes on `dev`, test, then push `dev` to `main`. | Installed systems follow `main`. |
| Never run `sbctl sign` on the EAC kernel. | Easy Anti-Cheat rejects it. |
| Move packages only by changing `porphyx/snapshot.conf` or the `[porphyx]` repo, then run `porphyx update`. | The base is pinned to one dated snapshot. |
| Do not merge `pacman.conf.pacnew`. | `repos.sh` manages `pacman.conf`. |
| Commit before building an ISO. | The build reads from `HEAD`. |

## Download

**[Download from SourceForge](https://sourceforge.net/projects/porphyx/files/zephyrus-alpha/)** (UEFI only)

Or from any Linux terminal, which also verifies the signature and the sha256:

```bash
curl -fsSL https://raw.githubusercontent.com/kyulovesfc/porphyx/main/get-iso.sh | bash
```

To write it to a USB stick (it asks you to type `BORRAR` before erasing anything):

```bash
curl -fsSL https://raw.githubusercontent.com/kyulovesfc/porphyx/main/get-iso.sh | USB=/dev/sdX bash
```

The offline ISO (installs without a network, about 4 GB):

```bash
curl -fsSL https://raw.githubusercontent.com/kyulovesfc/porphyx/main/get-iso.sh | KIND=offline bash
```

If GitHub is down, use the same script from the mirror (add `KIND=offline` before `bash` for the offline ISO):

```bash
curl -fsSL https://gitlab.com/porphyx/porphyx/-/raw/main/get-iso.sh | bash
```

## Installation

Boot the ISO and run `porphyx-install`.

It needs internet and offers a text UI to connect. It starts with the accent color and the keyboard, then asks for language, time zone (no preset; keyboard, language and time zone are searchable lists), disk (always btrfs with subvolumes and zram swap), boot splash, computer name, user and root account (same password as the user, disabled, or its own). A summary is shown before anything is written. It does not ask about desktops or apps. `archinstall` runs underneath as the engine. The clock is 12 h with AM/PM: if the chosen locale has no AM/PM text, `LC_TIME` is set to `es_CO` (Spanish), `ar_AE` (Arabic) or `en_US` (any other).

After the base system, the installer runs `porphyx setup` inside it: Umbriel, Noctalia, a fixed app set, the dotfiles and greetd. Reboot and log in through the Noctalia greeter.

If that stage reports errors, the base system is already installed. Log in on a TTY and run `porphyx setup` again; the installer shows the log path.

### On an existing Arch install

Not tested outside the ISO:

```bash
git clone https://github.com/kyulovesfc/porphyx.git ~/porphyx   # mirror: https://gitlab.com/porphyx/porphyx.git
bash ~/porphyx/porphyx/porphyx-setup.sh
```

The ISO also carries `porphyx-patch` (see [Other tools](#other-tools)).

## Commands

Run them as your user; `sudo` is asked when needed.

### porphyx update

`porphyx update [--check]`

1. Pulls `~/porphyx` and verifies the commit signature.
2. Resolves the upgrade on a temporary database. If pacman cannot resolve it, nothing changes.
3. With `--check`, lists the packages and stops. Otherwise, an upgrade does not start below 40% battery while discharging, or with less than 5 GB free on `/` or 150 MB on `/boot` (`PX_FORCE=1` skips this).
4. Applies the repo setup and upgrades packages. If there are packages to upgrade, takes pre and post snapshots.
5. Refreshes the `porphyx` command and the snapshot boot entries.
6. Runs the health check and tells you whether to reboot.

Does not touch `~/.config`.

Installs from older online ISOs may fail with `refusing to merge unrelated histories`. Run once: `git -C ~/porphyx fetch --unshallow`.

### porphyx sync

`porphyx sync [--check]`

Pulls and verifies, then re-applies the repo user config to `~/.config`: Noctalia (palettes, templates, config), Umbriel (config and effects), foot, and Zed and mpv when installed. It validates both configs, reloads the Noctalia palette and templates, and restores backups if validation fails. Replaced files are copied as `.bak.<timestamp>`.

Does not touch packages, `/etc`, gsettings, Noctalia `settings.toml`, `outputs.toml` or `zz-lockscreen.toml`.

### porphyx doctor

`porphyx doctor`

Read-only. Checks that the system can boot again.

| Result | Checks |
|---|---|
| Fails | Missing or damaged kernel or initramfs, kernel and module version mismatch, empty `modules.dep`, missing NVIDIA module for `linux`, broken default boot entry, greetd disabled, desktop packages missing or lacking libraries |
| Warns | NVIDIA module missing for other kernels, kernel without modules, low space in `/boot`, failed units, swapfile inside `@`, stale pacman lock, NetworkManager disabled, invalid Umbriel config |

Exit codes: `0` no failures, `1` do not reboot, `2` not run as root.

### porphyx rollback

`porphyx rollback [--yes]`

Makes the booted snapshot the permanent system. See [Snapshots and recovery](#snapshots-and-recovery).

### porphyx setup

`porphyx setup`

Installs the second-stage packages and dotfiles (runs `install.sh`), the `porphyx` command and the trusted signer file. It uses the existing clone as is; it only clones if there is none. Variables: `PORPHYX_REPO`, `PORPHYX_AUR_CACHE`, `PORPHYX_ASSUME_YES=1` (build AUR packages without showing the PKGBUILDs). Does not touch disk layout, bootloader or kernels.

### Other tools

| Command | What it does |
|---|---|
| `sudo porphyx-secureboot [--check]` | Enrolls the Secure Boot keys. Refuses if a boot file is unsigned. |
| `sudo porphyx-patch [--check]` | Brings an installed btrfs + systemd-boot system up to a clean install: Plymouth theme, initramfs hooks, snapshots, sbctl signing, ESP permissions. Idempotent, leaves packages and `/home`. Lives in `/opt/porphyx` on the ISO. |
| `porphyx-arduino` | Installs Arduino IDE 2 from the AUR. `PORPHYX_ARDUINO_PIN=<AUR commit>` pins a version. |
| `rotate-backups.sh [N]` | Keeps the N most recent backups per file (default 3). |

## Updates and trust

`update` and `sync` fetch, verify the SSH signature against `/etc/porphyx/allowed_signers` and only then merge. An unsigned or unknown commit stops the command and nothing is applied. If GitHub cannot be reached, the code comes from the mirror on GitLab, with the same signature check.

| Protected | Not yet protected |
|---|---|
| Repo changes pulled by `update` and `sync` | The first clone by `porphyx setup` on a system not installed from the ISO |
| The clone made by the installer, and `porphyx setup` afterwards | The `get-iso.sh` script fetched over HTTPS |
| `[porphyx]` packages (GPG, `SigLevel = Required`) | |

The trusted file lives outside the repo so a pulled change cannot replace it. **Forks:** put your own public key in `porphyx/allowed_signers` and in `/etc/porphyx/allowed_signers`, and sign your own packages.

The installer pins the commit the ISO was built from (it falls back to `main` with a warning). Config changes arrive with `sync`, packages with `update`, and installer changes need a new ISO.

## Boot, kernels and Secure Boot

**Bootloader.** systemd-boot only. The splash is either a black screen with no text on boot and shutdown (default) or none.

**Kernels**, in boot menu order:

| Entry | Kernel | Use |
|---|---|---|
| `Porphyx` | Arch `linux` | Default |
| `Porphyx (EAC)` | CachyOS `linux-cachyos-eac`, signed by CachyOS | Games with Easy Anti-Cheat. Optional, the installer asks (default: no) |
| LTS | `linux-lts` | Fallback |

**Automatic fallback.** After a kernel update the `Porphyx` entry gets three boot tries (systemd-boot boot counting). If none succeeds, LTS boots. A hang without a kernel panic still needs a manual power off.

**Secure Boot.** Needed for EAC. Clear the keys in the BIOS (Setup Mode), then run `sudo porphyx-secureboot` once. It enrolls the Porphyx keys, the Microsoft keys and, when present, the CachyOS EAC CA. `sbctl verify` lists the EAC kernel as unsigned: that is expected.

**GPU.** NVIDIA, AMD, Intel and virtio are detected and drivers are adjusted.

## Snapshots and recovery

The installer creates `@`, `@home`, `@log`, `@pkg` and `@.snapshots`. snapper keeps 3 daily, 1 weekly and 1 monthly snapshot, plus a "Clean install" one that is always in the boot menu. Entries are regenerated automatically. Manual snapshot: `sudo snapper -c root create --description "..."`.

A snapshot boots as an overlay in RAM: changes made there are lost on reboot.

To recover a broken system:

1. Reboot and pick a snapshot in the boot menu.
2. Run `porphyx rollback` and type `YES`.
3. Reboot and pick `Porphyx`.

The previous system is kept as the subvolume `@.broken-<date>`; delete it yourself when no longer needed. `/home` is not touched. `/boot` is rebuilt to match the restored kernels, and restored if the rollback fails.

## What is included

| Layer | Component |
|---|---|
| Base | Arch Linux, systemd-boot, btrfs, snapper, NetworkManager, zram swap, PipeWire, Bluetooth, keyd, Plymouth, ufw |
| Desktop | Umbriel with Noctalia, the only session |
| Shell | Noctalia v5: bar, launcher, control center, OSD, lock screen and plugins |
| Login | greetd + noctalia-greeter with blurred background |
| Files | Luciole, Papirus icons |
| Terminal | foot, zsh with oh-my-zsh, powerlevel10k, zoxide, eza and fzf |
| Apps | Zen Browser, Zed, Wine, ArtCraft launcher, Shelly, vim, mpv and imv |

## Package sources

`core`, `extra` and `multilib` follow one dated snapshot of the Arch Linux Archive (`porphyx/snapshot.conf`), so the base only moves when the repo moves it. `porphyx-mirror` downloads in parallel, with the archive as fallback.

The signed `[porphyx]` repo (GitLab Pages, with the GitHub release `repo` as second server) comes before `core`. It carries Umbriel, Noctalia, noctalia-greeter, Luciole, Zen Browser, Shelly and its pacman, ArtCraft, lavat, the zsh theme and the EAC kernel with its NVIDIA module.

### Update policy

- The whole base is frozen to one dated snapshot, moved every three months.
- Before a new date: `bash tools/offline-repo.sh && bash tools/audit.sh`, then a test install in a VM. Check boot (linux, linux-lts, systemd, mkinitcpio, btrfs-progs), display (mesa, NVIDIA, greetd, noctalia-greeter, umbriel, noctalia) and recovery (pacman, glibc, snapper, networkmanager).
- A new date stays one week on `dev` before it reaches `main`.
- Security fixes wait for the next date; a serious one, or a fix you need, moves the date early. Zen can be updated on its own in `[porphyx]` (`tools/repo-fetch.sh --publish zen-browser-bin`).

## Keybindings

`Mod` is Super. Full list in `config/umbriel/config.toml`, editable with `umbriel-keybinds`. The cheatsheet opens at login (any key or click closes it; set `show_cheatsheet = false` to turn that off) and `Mod+Shift+Escape` brings it back.

| Shortcut | Action |
|---|---|
| `Mod+Return` | Terminal (foot) |
| `Mod+Space` / `Mod+S` | Launcher / control center |
| `Mod+B` / `Mod+E` | Zen Browser / Luciole |
| `Mod+Alt+L` | Lock |
| `Mod+Q` | Close window |
| `Mod+Z` | Show or hide the terminal scratchpad |
| `Mod+Shift+Z` | Send window to the scratchpad or bring it back |
| `Mod+M` | Cycle layout (scrolling, dwindle, stacking) |
| `Mod+T` / `Mod+F` | Floating / maximize column |
| `Mod+P` | Pin window |
| `Mod+O` | Overview |
| `Mod+1`..`9` | Go to workspace |
| `Print` | Region screenshot |

Volume, brightness and media keys show an OSD. The power button locks and suspends on a short press and powers off on a long press.

## Development

### Building the ISO

From Arch with `archiso`, `git`, `python` and `sudo`:

```bash
cd ~/porphyx
iso/check-packages.sh   # target-packages.txt resolves on plain Arch
iso/build-iso.sh        # writes to iso/out/
```

### Publishing packages

`tools/repo-publish.sh` publishes `[porphyx]` to GitLab Pages (primary) and to the GitHub release `repo` (second server) and `tools/repo-fetch.sh [--publish]` fetches packages for it. Both need the repo signing key.

### Repository layout

| Path | Description |
|---|---|
| [`install.sh`](install.sh) | Deploys dotfiles and configures the desktop and apps |
| `porphyx/` | The `porphyx` command and its scripts, package lists, `repos.sh`, `snapshot.conf`, `allowed_signers` |
| `iso/` | archiso profile, installer and the tools in `overlay/airootfs/opt/porphyx` |
| `tools/` | Package repo maintenance |
| [`config/`](config/README.md) | Dotfiles |
| [`bin/`](bin/README.md) | Scripts installed to `~/.local/bin` |
| [`greeter-setup/`](greeter-setup/README.md) | greetd, noctalia-greeter and blur |
| `logind/`, `keyd/` | Power button and keyd tweak |
| `assets/` | Cursor theme and foot theme seed |
| [`docs/`](docs/) | Install notes (in Spanish) |

## Limitations

- UEFI only.
- Snapshots and the EAC kernel need systemd-boot.
- EAC needs Secure Boot with the keys enrolled.
- Tested in QEMU/KVM and on one laptop (ASUS TUF A16 FA607NUG: Ryzen 7 7445HS, RTX 4050).
- Not tested: Intel graphics, desktops and other laptops.
- `nvidia-open` does not support NVIDIA cards older than the GTX 16 / RTX 20 series.
- Umbriel and Noctalia config schemas may change.

## License

Porphyx is licensed under the GNU GPL v3.0 or later (see `LICENSE`). Third-party files in this repository (cursor theme, mpv scripts and fonts, Zen mods) keep their own licenses and are not covered by it.
