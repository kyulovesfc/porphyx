#!/usr/bin/env bash
# porphyx-update.sh - moves this system to the Arch snapshot and [porphyx] packages of the repo.
# Usage: porphyx update [--check]   (--check only resolves the upgrade: no system changes, no sudo)
set -Eeuo pipefail
trap 'echo "ERROR: line $LINENO: $BASH_COMMAND" >&2' ERR
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK=0
case "${1:-}" in "") ;; --check) CHECK=1 ;; *) echo "usage: porphyx update [--check]" >&2; exit 1 ;; esac
[ "$(id -u)" -ne 0 ] || { echo "ERROR: run as your user, sudo is asked when needed" >&2; exit 1; }
for t in pacman fakeroot curl; do command -v "$t" >/dev/null || { echo "ERROR: missing $t" >&2; exit 1; }; done

# 1. resolve on a throwaway database, with the pacman.conf that repos.sh would write
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
cp /etc/pacman.conf "$T/pacman.conf"
PX_PACMAN_CONF="$T/pacman.conf" PX_MIRRORLIST="$T/mirrorlist" bash "$HERE/repos.sh" >/dev/null
mkdir -p "$T/db"; ln -s /var/lib/pacman/local "$T/db/local"
fakeroot -- pacman -Sy --disable-sandbox --config "$T/pacman.conf" --dbpath "$T/db" --logfile /dev/null >/dev/null
if ! pacman -Su --print --print-format '%r/%n %v' --noconfirm --config "$T/pacman.conf" --dbpath "$T/db" >"$T/plan" 2>"$T/err"; then
  cat "$T/plan" "$T/err" >&2
  echo "ERROR: pacman cannot resolve this upgrade: nothing was changed" >&2
  exit 1
fi
N="$(grep -cE '^[a-z0-9-]+/' "$T/plan" || true)"
NEWER="$(grep -c 'is newer than' "$T/err" || true)"
echo "packages to upgrade: $N"
grep -E '^[a-z0-9-]+/' "$T/plan" || true
if [ "$NEWER" -gt 0 ]; then
  echo "WARNING: $NEWER installed packages are newer than the snapshot (they are kept as they are):"
  grep 'is newer than' "$T/err" | head -n 15
fi
if [ "$CHECK" = 1 ]; then exit 0; fi

# preflight: do not start an upgrade on a low battery or a nearly full disk (PX_FORCE=1 skips it)
preflight() {
  local sys="${PX_SYS:-/sys}/class/power_supply" b cap free
  for b in "$sys"/*; do
    [ "$(cat "$b/type" 2>/dev/null)" = Battery ] || continue
    [ "$(cat "$b/scope" 2>/dev/null)" != Device ] || continue
    cap="$(cat "$b/capacity" 2>/dev/null || echo 100)"
    if [ "$(cat "$b/status" 2>/dev/null)" = Discharging ] && [ "${cap:-100}" -lt 40 ]; then
      echo "ERROR: battery at $cap% and discharging: plug in the charger (nothing was changed)" >&2
      return 1
    fi
  done
  while read -r mnt need; do
    free="$(df -Pm "$mnt" | awk 'NR==2{print $4}')"
    if [ "$free" -lt "$need" ]; then
      echo "ERROR: $mnt has $free MB free, $need MB needed (nothing was changed)" >&2
      return 1
    fi
  done <<'EOF'
/ 5120
/boot 150
EOF
}
if [ "$N" -gt 0 ] && [ "${PX_FORCE:-0}" != 1 ]; then preflight || exit 1; fi

# 2. apply
kv() { pacman -Q linux linux-lts linux-cachyos-eac nvidia-utils systemd 2>/dev/null || true; }
BEFORE="$(kv)"
sudo bash "$HERE/repos.sh"
sudo pacman -Sy
sudo pacman -S --needed --noconfirm archlinux-keyring

# snapper pre/post, unless snap-pac already does it
PRE=""
if [ "$N" -gt 0 ] && [ -e /etc/snapper/configs/root ] && ! pacman -Qq snap-pac >/dev/null 2>&1; then
  PRE="$(sudo snapper -c root create --type pre --print-number --cleanup-algorithm number --description "porphyx update")"
fi
RC=0
sudo pacman -Su || RC=$?
if [ -n "$PRE" ]; then
  sudo snapper -c root create --type post --pre-number "$PRE" --cleanup-algorithm number --description "porphyx update" || echo "WARNING: post snapshot not created" >&2
fi
[ -f /etc/porphyx/allowed_signers ] || sudo install -Dm644 "$HERE/allowed_signers" /etc/porphyx/allowed_signers
cmp -s "$HERE/porphyx" /usr/local/bin/porphyx || sudo install -m755 "$HERE/porphyx" /usr/local/bin/porphyx
if [ -x /usr/local/bin/porphyx-snapshot-entries ]; then
  ENTRIES_SRC="$HERE/../iso/overlay/airootfs/opt/porphyx/porphyx-snapshot-entries"
  cmp -s "$ENTRIES_SRC" /usr/local/bin/porphyx-snapshot-entries || sudo install -m755 "$ENTRIES_SRC" /usr/local/bin/porphyx-snapshot-entries
  sudo /usr/local/bin/porphyx-snapshot-entries || echo "WARNING: snapshot boot entries not refreshed" >&2
fi
DOC=0
sudo env PX_PRE="$PRE" bash "$HERE/porphyx-doctor.sh" || DOC=1
[ "$RC" = 0 ] || { echo "ERROR: pacman failed ($RC); pre snapshot: ${PRE:-none}" >&2; exit "$RC"; }

# KYU-PACNEW: pacman.conf is managed by repos.sh; merging its .pacnew would drop [porphyx] and the snapshot
sudo rm -f /etc/pacman.conf.pacnew
NEW="$(sudo find /etc -name '*.pacnew' 2>/dev/null || true)"
if [ -n "$NEW" ]; then echo "review these .pacnew files:"; echo "$NEW"; fi
[ "$DOC" = 0 ] || { echo "ERROR: el sistema se actualizo pero el chequeo de salud fallo" >&2; exit 1; }
if [ "$BEFORE" != "$(kv)" ]; then echo "kernel, NVIDIA or systemd changed: reboot"; fi
echo "system up to date"
