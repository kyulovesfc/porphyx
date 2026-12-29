#!/usr/bin/env bash
# repos.sh - pacman repos of a Porphyx system: [porphyx] before [core] and a frozen Arch snapshot. Run as root; safe to run again.
# [porphyx] (GitHub release "repo") carries Umbriel, Noctalia, Luciole, lavat, ArtCraft, Zen, Shelly, the pacman Shelly needs
# and the EAC kernel with its NVIDIA module. core, extra and multilib read /etc/pacman.d/porphyx-mirrorlist: one dated
# snapshot of the Arch Linux Archive (porphyx/snapshot.conf). The old [cachyos] repo is removed.
# Usage: repos.sh [--porphyx-only]   (only places [porphyx] before [core])
# Test overrides: PX_PACMAN_CONF, PX_MIRRORLIST, PX_SNAPSHOT_CONF, PX_SKIP_NET
set -uo pipefail
if [ "$(id -u)" -ne 0 ] && [ -z "${PX_PACMAN_CONF:-}" ]; then echo "ERROR: run as root" >&2; exit 1; fi
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${PX_PACMAN_CONF:-/etc/pacman.conf}"
MIRRORLIST="${PX_MIRRORLIST:-/etc/pacman.d/porphyx-mirrorlist}"
SNAP_CONF="${PX_SNAPSHOT_CONF:-$HERE/snapshot.conf}"
PORPHYX_URL=https://porphyx.gitlab.io/porphyx/x86_64
PORPHYX_MIRROR=https://github.com/kyulovesfc/porphyx/releases/download/repo
die() { echo "ERROR: $*" >&2; exit 1; }
# KYU-OFFLINE: during an offline install the only repo is the one of the ISO; the installer runs this again at the end
if [ -z "${PX_PACMAN_CONF:-}" ] && [ -e /etc/porphyx/offline-install ]; then echo "repos: offline install, left for the end"; exit 0; fi

# put FILE MESSAGE: replace $CONF with FILE when they differ (backup first)
put() {
  cmp -s "$1" "$CONF" && return 0
  if cp -p "$CONF" "$CONF.bak.$(date +%s)" && cat "$1" > "$CONF"; then echo "$2"; else die "could not write $CONF"; fi
}

# KYU-KEY: [porphyx] packages are signed; porphyx.gpg (next to this script) is the trust anchor
if [ -z "${PX_PACMAN_CONF:-}" ]; then
  [ -r "$HERE/porphyx.gpg" ] || die "missing $HERE/porphyx.gpg"
  FPR="$(gpg --show-keys --with-colons "$HERE/porphyx.gpg" | awk -F: '$1 == "fpr" { print $10; exit }')"
  [ -n "$FPR" ] || die "no fingerprint in porphyx.gpg"
  if ! pacman-key --list-keys "$FPR" >/dev/null 2>&1; then
    { pacman-key --add "$HERE/porphyx.gpg" && pacman-key --lsign-key "$FPR"; } || die "could not trust the Porphyx key"
  fi
fi

tmp="$(mktemp)" || die "mktemp failed"
# [porphyx] goes before [core]: pacman takes a package from the first repo that has it, so what [porphyx] carries stays pinned
if awk -v url="$PORPHYX_URL" -v alt="$PORPHYX_MIRROR" '
    /^\[porphyx\]$/ { skip=1; next }
    skip && /^\[/ { skip=0 }
    skip { next }
    /^\[core\]$/ && done==0 { print "[porphyx]"; print "SigLevel = Required DatabaseOptional"; print "Server = " url; print "Server = " alt; print ""; done=1 }
    { print }
    END { exit (done == 1) ? 0 : 3 }
  ' "$CONF" > "$tmp"; then
  put "$tmp" "[porphyx] placed before [core] in $CONF"
else
  grep -q '^\[porphyx\]' "$CONF" || printf '\n[porphyx]\nSigLevel = Required DatabaseOptional\nServer = %s\nServer = %s\n' "$PORPHYX_URL" "$PORPHYX_MIRROR" >> "$CONF" || die "could not write $CONF"
  echo "WARNING: no [core] in $CONF, [porphyx] left where it is" >&2
fi
if [ "${1:-}" = "--porphyx-only" ]; then rm -f "$tmp"; exit 0; fi

[ -r "$SNAP_CONF" ] || die "missing $SNAP_CONF"
SNAP="$(sed -n 's/^PX_SNAPSHOT=//p' "$SNAP_CONF" | head -n 1)"
case "$SNAP" in [0-9][0-9][0-9][0-9]/[0-9][0-9]/[0-9][0-9]) ;; *) die "bad PX_SNAPSHOT in $SNAP_CONF: '$SNAP'" ;; esac
if [ -z "${PX_SKIP_NET:-}" ]; then
  curl -fsS --max-time 30 -r 0-0 -o /dev/null "https://archive.archlinux.org/repos/$SNAP/core/os/x86_64/core.db" || die "the Arch snapshot $SNAP is not reachable"
fi

# one mirrorlist of our own: updates of pacman-mirrorlist or reflector cannot move the system off the snapshot
ml="$(mktemp)" || die "mktemp failed"
{ echo "# Written by porphyx repos.sh from porphyx/snapshot.conf: do not edit by hand."
  printf 'Server = http://127.0.0.1:8991/repos/%s/$repo/os/$arch\n' "$SNAP"
  printf 'Server = https://archive.archlinux.org/repos/%s/$repo/os/$arch\n' "$SNAP"; } > "$ml"
if cmp -s "$ml" "$MIRRORLIST"; then :; elif install -Dm644 "$ml" "$MIRRORLIST"; then echo "snapshot $SNAP written to $MIRRORLIST"; else die "could not write $MIRRORLIST"; fi

# KYU-MIRROR: parallel downloads through porphyx-mirror (per-file fallback); the archive stays as second server
grep -v '^XferCommand.*porphyx-fetch' "$CONF" > "$tmp"
put "$tmp" "porphyx-fetch removed from $CONF"
if [ -z "${PX_PACMAN_CONF:-}" ]; then
  rm -f /usr/local/bin/porphyx-fetch
  install -Dm755 "$HERE/porphyx-mirror" /usr/local/bin/porphyx-mirror || die "could not install porphyx-mirror"
  printf '[Unit]\nDescription=Porphyx loopback mirror socket\n\n[Socket]\nListenStream=127.0.0.1:8991\n\n[Install]\nWantedBy=sockets.target\n' > /etc/systemd/system/porphyx-mirror.socket
  printf '[Unit]\nDescription=Porphyx loopback mirror\n\n[Service]\nExecStart=/usr/local/bin/porphyx-mirror\nDynamicUser=yes\n' > /etc/systemd/system/porphyx-mirror.service
  systemctl daemon-reload >/dev/null 2>&1 || true
  systemctl enable porphyx-mirror.socket || die "could not enable porphyx-mirror.socket"
  systemctl start porphyx-mirror.socket >/dev/null 2>&1 || true
fi

awk -v ml="$MIRRORLIST" '
  /^\[/ { sec=$0 }
  (sec == "[core]" || sec == "[extra]" || sec == "[multilib]") && /^Include[ \t]*=/ { print "Include = " ml; next }
  { print }' "$CONF" > "$tmp"
put "$tmp" "core, extra and multilib follow $MIRRORLIST"
n="$(grep -cx "Include = $MIRRORLIST" "$CONF")"
[ "$n" -ge 2 ] || die "core and extra do not read $MIRRORLIST in $CONF"

# [cachyos] is gone: everything that came from it lives in [porphyx]
awk '/^\[cachyos\]$/ { skip=1; next } skip && /^\[/ { skip=0 } skip { next } { print }' "$CONF" > "$tmp"
put "$tmp" "[cachyos] removed from $CONF"
if [ -z "${PX_PACMAN_CONF:-}" ]; then
  for p in cachyos-keyring cachyos-mirrorlist; do
    if pacman -Qq "$p" >/dev/null 2>&1; then pacman -Rns --noconfirm "$p" || echo "WARNING: could not remove $p" >&2; fi
  done
fi
rm -f "$tmp" "$ml"
# KYU-SYNC: callers install from [porphyx] right after this script
if [ -z "${PX_PACMAN_CONF:-}" ] && [ -z "${PX_SKIP_NET:-}" ]; then pacman -Sy --noconfirm || die "could not sync the package databases"; fi
echo "repos ready: [porphyx] first, Arch snapshot $SNAP"
