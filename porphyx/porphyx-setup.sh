#!/usr/bin/env bash
# porphyx-setup.sh — second stage: Umbriel + Noctalia + Luciole + noctalia-greeter + dotfiles (install.sh).
set -Eeuo pipefail
trap 'echo "ERROR: linea $LINENO: $BASH_COMMAND" >&2' ERR
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
export PORPHYX=1
die() { echo "ABORT: $*" >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || die "run as your user, not as root"
command -v sudo >/dev/null 2>&1 || die "sudo is missing"

# no prompts: no PKGBUILD review or per-package confirmation, build with all cores, sudo asked once
export PORPHYX_ASSUME_YES="${PORPHYX_ASSUME_YES:-1}"
# jobs limited by RAM (about 3 GB per job) so rustc and gcc do not hit OOM
_mem_gb=$(( $(awk '/^MemTotal/ {print $2}' /proc/meminfo) / 1048576 ))
_jobs=$(( _mem_gb / 3 )); [ "$_jobs" -ge 1 ] || _jobs=1
[ "$_jobs" -le "$(nproc)" ] || _jobs=$(nproc)
export MAKEFLAGS="${MAKEFLAGS:--j$_jobs}"
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-$_jobs}"
sudo -v
( while kill -0 "$$" 2>/dev/null; do sudo -n -v 2>/dev/null; sleep 50; done ) &
SUDO_KEEP=$!
trap 'kill "$SUDO_KEEP" 2>/dev/null || true' EXIT

echo "== Network =="
# KYU-NET-CHECK: without network, open nmtui to connect and retry
if [ -z "${PORPHYX_NET_OK:-}" ] && ! ping -c1 -W5 archlinux.org >/dev/null 2>&1; then
  echo "No connection. Connect to continue."
  if command -v porphyx-network >/dev/null 2>&1 && command -v whiptail >/dev/null 2>&1; then
    porphyx-network || true
  else
    command -v nmtui >/dev/null 2>&1 && nmtui
  fi
  ping -c1 -W5 archlinux.org >/dev/null 2>&1 || die "no internet; connect and run porphyx setup again"
fi
echo "ok"

echo "== Official packages =="
mapfile -t PKGS < <(sed "s/#.*//" "$HERE/official-packages.txt" | tr -s " \t" "\n" | grep -v "^$")
# KYU-ESSENTIAL: fixed app set and Umbriel only, no questions (essential-packages.txt)
mapfile -t SEL < <(sed "s/#.*//" "$HERE/essential-packages.txt" | tr -s " \t" "\n" | grep -v "^$")
SEL_AUR=(); SEL_FLAT=()
DE_LIST=(umbriel); DE_CHOICE=umbriel; DE_PKGS=(); DE_DM_SERVICE=""; DE_NOCT_FIRST=umbriel; DE_HAS_UMBRIEL=1
echo "Essential set: ${SEL[*]}"
NOCT=0
if [ -n "$DE_NOCT_FIRST" ]; then NOCT=1; fi
if [ "$NOCT" = 1 ]; then mapfile -t -O "${#PKGS[@]}" PKGS < <(sed "s/#.*//" "$HERE/noctalia-packages.txt" | tr -s " \t" "\n" | grep -v "^$"); fi
# multilib (steam/wine)
OFFLINE=0
if [ -e /etc/porphyx/offline-install ]; then OFFLINE=1; fi
if [ "$OFFLINE" = 0 ] && ! grep -q '^\[multilib\]' /etc/pacman.conf; then
  sudo sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' /etc/pacman.conf
  grep -q '^\[multilib\]' /etc/pacman.conf || { echo "ERROR: could not enable multilib" >&2; exit 1; }
fi
# KYU-REPOS: [porphyx] first and the frozen Arch snapshot (porphyx/snapshot.conf); [cachyos] is gone, [porphyx] carries what came from it
sudo bash "$HERE/repos.sh" || echo "WARNING: could not set up the [porphyx] repo and the Arch snapshot, their packages will be skipped" >&2
sudo pacman -Sy >/dev/null 2>&1 || true
_ok=()
for _p in "${SEL[@]}"; do
  if pacman -Si "$_p" >/dev/null 2>&1 || pacman -Sg "$_p" >/dev/null 2>&1; then _ok+=("$_p"); else echo "WARNING: $_p is not in any repo, skipped" >&2; fi
done
SEL=("${_ok[@]}")
sudo pacman -Syu --needed --noconfirm --ask 4 base-devel git less xdg-utils desktop-file-utils "${PKGS[@]}" "${SEL[@]}" "${DE_PKGS[@]}"
sudo systemctl enable --now fstrim.timer paccache.timer || echo "WARNING: could not enable the timers" >&2
# KYU-FIREWALL: deny incoming by default; written to ufw.conf so it also works inside the installer chroot
sudo sed -i 's/^ENABLED=.*/ENABLED=yes/' /etc/ufw/ufw.conf && sudo systemctl enable ufw.service || echo "WARNING: could not enable the firewall" >&2
# KYU-KEYD-SIGTERM: keyd exits with 15 on SIGTERM; without this it shows as failed at shutdown
sudo install -Dm644 "$REPO/keyd/10-porphyx-sigterm.conf" /etc/systemd/system/keyd.service.d/10-porphyx-sigterm.conf
sudo systemctl daemon-reload

echo "== Umbriel (from the [porphyx] repo) =="
sudo bash "$HERE/repos.sh" --porphyx-only || echo "WARNING: could not add the [porphyx] repo" >&2
if [ "$DE_HAS_UMBRIEL" = 1 ] && pacman -T umbriel xdg-desktop-portal-umbriel >/dev/null 2>&1; then
  echo "umbriel already installed, skipping."
elif [ "$DE_HAS_UMBRIEL" = 1 ] && sudo pacman -Sy --needed --noconfirm umbriel xdg-desktop-portal-umbriel; then
  :
elif [ "$DE_HAS_UMBRIEL" = 1 ]; then
  die "umbriel and xdg-desktop-portal-umbriel could not be installed from the repos; there is no session without them"
fi
if [ "$NOCT" = 1 ]; then
  sudo pacman -S --needed --noconfirm luciole lavat oh-my-zsh-git zsh-theme-powerlevel10k || echo "WARNING: luciole/lavat are not in the prebuilt repo, trying AUR" >&2
fi
echo "== Flatpak (system: Shelly reads the system installation) =="
FLATHUB=https://dl.flathub.org/repo/flathub.flatpakrepo
if [ "$OFFLINE" = 1 ]; then FLATHUB=/var/lib/porphyx/flathub.flatpakrepo; fi
sudo flatpak remote-add --system --if-not-exists flathub "$FLATHUB" || echo "WARNING: could not add flathub" >&2
if [ "$OFFLINE" = 0 ]; then sudo flatpak update --appstream --system || echo "WARNING: could not sync the flathub catalog" >&2; fi
for a in "${SEL_FLAT[@]}"; do
  sudo flatpak install --system -y --noninteractive flathub "$a" || echo "WARNING: $a not installed" >&2
done
# Shelly ships with Flatpak support off
SJ="$HOME/.config/shelly/settings.json"
mkdir -p "$(dirname "$SJ")"
if [ -f "$SJ" ]; then
  sed -i 's/"FlatPackEnabled": *false/"FlatPackEnabled": true/' "$SJ"
else
  cat > "$SJ" <<'SHELLYJSON'
{
  "Culture": "",
  "NewInstall": false,
  "NoConfirm": false,
  "AurEnabled": true,
  "AurWarningConfirmed": true,
  "AtollAurEnabled": false,
  "AppImageUpgradeAllRecheck": false,
  "AppImageEnabled": false,
  "FlatPackEnabled": true,
  "FirmwareEnabled": false,
  "RecommendedEnabled": true,
  "ShellyIconsEnabled": true,
  "ShellySearchEnabled": false,
  "DefaultPageDropDown": "packages",
  "NavMode": "sidebar",
  "ThemeMode": "shelly",
  "ThemeVariant": "follow_system",
  "UseSystemTitlebar": false,
  "RoundedWindowCorners": true,
  "WindowLastWidth": 1650,
  "WindowLastHeight": 1027,
  "PackageInstallView": "grid",
  "PackageManagementCascadeDelete": true,
  "PackageManagementRemoveConfigs": false,
  "PackageManagementRemoveOptionalDeps": true,
  "PackageInstallUpgrade": false,
  "PackageInstallShowHidden": false,
  "PackageInstallShowExplicitOnly": false,
  "PackageInstallShowDependsOnly": false,
  "PackageInstallShowDetailPane": false,
  "AurInstallUseChroot": false,
  "AurInstallRunChecks": false,
  "AurInstallShowDetailPane": false,
  "AurInstallDisableDevel": false,
  "AurRemoveCascadeDelete": true,
  "AurUpdateRunChecks": false,
  "AurUpdateShowHidden": false,
  "SearchShowDetailPane": false,
  "TableColumns": [],
  "TrayEnabled": true,
  "TrayAutoStart": false,
  "TrayCheckIntervalHours": 72,
  "UseSymbolicTray": true,
  "TrayIconPath": "",
  "TrayUpdatesIconPath": "",
  "UseUiForUpdate": false,
  "TerminalForUpdate": "",
  "UseWeeklySchedule": false,
  "TrayRunAsCron": true,
  "DaysOfWeek": [],
  "Time": "00:00"
}
SHELLYJSON
fi
echo "== AUR: rest =="
if [ "$OFFLINE" = 1 ]; then sudo pacman -S --needed --noconfirm lavat oh-my-zsh-git zsh-theme-powerlevel10k-git tty-clock fetch-git; fi
for p in oh-my-zsh-git zsh-theme-powerlevel10k-git lavat tty-clock; do
  # an already installed powerlevel10k provides what the -git package would build
  if [ "$p" = zsh-theme-powerlevel10k-git ] && pacman -T zsh-theme-powerlevel10k >/dev/null 2>&1; then continue; fi
  if [ "$NOCT" != 1 ]; then
    case "$p" in oh-my-zsh-git|zsh-theme-powerlevel10k-git|lavat|tty-clock) continue ;; esac
  fi
  # prebuilt in [porphyx] when it has the package, AUR otherwise
  if pacman -Qi "$p" >/dev/null 2>&1; then continue; fi
  if pacman -Si "porphyx/$p" >/dev/null 2>&1 && sudo pacman -S --needed --noconfirm "porphyx/$p"; then continue; fi
  bash "$HERE/aur-install.sh" "$p" || echo "WARNING: $p not installed" >&2
done

# Selected AUR apps: use the prebuilt [porphyx] repo when it has them, build from the AUR otherwise
sudo bash "$HERE/repos.sh" --porphyx-only || echo "WARNING: could not add the [porphyx] repo" >&2
sudo pacman -Sy >/dev/null 2>&1 || true
for p in "${SEL_AUR[@]}"; do
  if pacman -Qi "$p" >/dev/null 2>&1; then continue; fi
  if pacman -Si "porphyx/$p" >/dev/null 2>&1 && sudo pacman -S --needed --noconfirm "porphyx/$p"; then continue; fi
  bash "$HERE/aur-install.sh" "$p" || echo "WARNING: $p not installed" >&2
done

# install.sh calls paru and pacman -S paru (CachyOS); on plain Arch paru does not exist: a shim that uses aur-install.sh
TMPBIN="$(mktemp -d)"
trap 'rm -rf "$TMPBIN"' EXIT
{
  printf '\043\041/usr/bin/env bash\n'
  printf 'args=()\nfor a in "$@"; do case "$a" in -*) ;; *) args+=("$a") ;; esac; done\n'
  printf 'bash "%s/aur-install.sh" "${args[@]}" || echo "WARNING: aur-install failed (continuing)" >&2\nexit 0\n' "$HERE"
} > "$TMPBIN/paru"
chmod +x "$TMPBIN/paru"

# porphyx command (setup, sync) in the system PATH, same commit as the repo
sudo install -Dm644 "$REPO/porphyx/allowed_signers" /etc/porphyx/allowed_signers
sudo install -Dm755 "$REPO/porphyx/porphyx" /usr/local/bin/porphyx || echo "WARNING: could not install /usr/local/bin/porphyx" >&2
echo "== Dotfiles, Noctalia and Umbriel (install.sh) =="
if [ "$NOCT" = 1 ]; then
  PORPHYX_SESSIONS="${DE_LIST[*]}" PORPHYX_SESSION="$DE_NOCT_FIRST" PATH="$TMPBIN:$PATH" bash "$REPO/install.sh"
else
  echo "Vanilla desktop: Porphyx dotfiles skipped."
fi

if [ "${#DE_LIST[@]}" -eq 0 ]; then
  echo "No desktop selected: login screen left as is."
elif [ -z "$DE_DM_SERVICE" ]; then
  echo "== noctalia-greeter =="
  bash "$REPO/greeter-setup/install-greeter.sh"
else
  echo "== Login manager ($DE_DM_SERVICE) =="
  sudo systemctl disable greetd.service 2>/dev/null || true
  sudo systemctl enable "$DE_DM_SERVICE"
fi

echo "✓ porphyx setup finished — reboot to log in through the greeter"
