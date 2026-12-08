#!/usr/bin/env bash
# cachyos-repo.sh - adds the [porphyx] and [cachyos] pacman repos to this system. Run as root; safe to run again.
# [porphyx]: prebuilt Umbriel (umbriel-git), Luciole, lavat, ArtCraft (GitHub release "repo"). [cachyos]: Zen, Shelly, EAC kernel.
# The installer runs it inside the new system (porphyx-kernels) and porphyx-setup.sh runs it too, so "porphyx setup"
# also works on a system that did not go through the installer stage.
set -uo pipefail
[ "$(id -u)" -eq 0 ] || { echo "ERROR: run as root" >&2; exit 1; }
CONF="${PX_PACMAN_CONF:-/etc/pacman.conf}"
MIRRORLIST="${PX_CACHY_MIRRORLIST:-/etc/pacman.d/cachyos-mirrorlist}"
GNUPG="${PX_GNUPGHOME:-/etc/pacman.d/gnupg}"
KEYID=F3B607488DB35A47
KEYFPR=882DCFE48E2051D48E2562ABF3B607488DB35A47
KEYSERVER=keyserver.ubuntu.com
BASE=https://mirror.cachyos.org/repo/x86_64/cachyos
KEYRING_FALLBACK=cachyos-keyring-20240331-1-any.pkg.tar.zst
MIRRORLIST_FALLBACK=cachyos-mirrorlist-27-1-any.pkg.tar.zst
die() { echo "ERROR: $*" >&2; exit 1; }

# [porphyx] goes before [core]: pacman takes a package from the first repo that has it, so this pins what
# [porphyx] carries (Umbriel, Noctalia) against newer builds in extra. Idempotent; moves an existing block up.
tmp="$(mktemp)" || die "mktemp failed"
if awk '
    /^\[porphyx\]$/ { skip=1; next }
    skip && /^\[/ { skip=0 }
    skip { next }
    /^\[core\]$/ && !done {
      print "[porphyx]"; print "SigLevel = Optional TrustAll"
      print "Server = https://github.com/kyulovesfc/porphyx/releases/download/repo"; print ""; done=1
    }
    { print }
    END { exit done ? 0 : 3 }
  ' "$CONF" > "$tmp"; then
  if ! cmp -s "$tmp" "$CONF"; then
    cat "$tmp" > "$CONF" || die "could not write $CONF"
    echo "[porphyx] placed before [core] in $CONF"
  fi
else
  grep -q '^\[porphyx\]' "$CONF" || printf '\n[porphyx]\nSigLevel = Optional TrustAll\nServer = https://github.com/kyulovesfc/porphyx/releases/download/repo\n' >> "$CONF" || die "could not write $CONF"
  echo "WARNING: no [core] in $CONF, [porphyx] left where it is" >&2
fi
rm -f "$tmp"
[ "${1:-}" = "--porphyx-only" ] && exit 0

if pacman -Qq cachyos-keyring cachyos-mirrorlist >/dev/null 2>&1; then :; else
  echo "== CachyOS key"
  ok=0
  for i in 1 2 3; do
    if pacman-key --recv-keys "$KEYID" --keyserver "$KEYSERVER"; then ok=1; break; fi
    echo "key server failed (try $i of 3)" >&2
    sleep 5
  done
  [ "$ok" = 1 ] || die "could not fetch the CachyOS key from $KEYSERVER"
  # the long key id is the tail of the fingerprint: check the whole fingerprint before trusting it
  gpg --homedir "$GNUPG" --batch --with-colons --fingerprint "$KEYID" 2>/dev/null \
    | awk -F: '$1 == "fpr" { print $10 }' | grep -qx "$KEYFPR" \
    || die "the fetched key does not have the expected fingerprint $KEYFPR"
  pacman-key --lsign-key "$KEYID" || die "could not sign the CachyOS key locally"

  # newest keyring and mirrorlist from the mirror listing; the known versions are the fallback
  LISTING="$(curl -fsSL --retry 3 --max-time 60 "$BASE/" 2>/dev/null || true)"
  pick() {
    local f
    f="$(printf '%s\n' "$LISTING" | grep -oE "$1-[0-9][^\"<> /]*-any\.pkg\.tar\.zst" | sort -uV | tail -n 1)"
    printf '%s' "${f:-$2}"
  }
  KR="$(pick cachyos-keyring "$KEYRING_FALLBACK")"
  ML="$(pick cachyos-mirrorlist "$MIRRORLIST_FALLBACK")"
  echo "== CachyOS keyring and mirrorlist ($KR, $ML)"
  pacman -U --noconfirm "$BASE/$KR" "$BASE/$ML" || die "could not install the CachyOS keyring and mirrorlist"
fi

# the stanza goes in after the mirrorlist exists: an Include of a missing file leaves the repo without servers
if grep -q '^\[cachyos\]' "$CONF"; then :; else
  printf '\n[cachyos]\nInclude = %s\n' "$MIRRORLIST" >> "$CONF"
  echo "[cachyos] added to $CONF"
fi
[ -r "$MIRRORLIST" ] || die "$MIRRORLIST is missing"
pacman -Sy --noconfirm || die "could not sync the package databases"
echo "repos ready: [porphyx] [cachyos]"
