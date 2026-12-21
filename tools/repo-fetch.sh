#!/usr/bin/env bash
# repo-fetch.sh - brings newer CachyOS builds of what [porphyx] takes from CachyOS.
# Usage: tools/repo-fetch.sh [--publish] [package ...]
# Without packages: EAC kernel, its NVIDIA module, signing key, pacman and Shelly. Zen is frozen: name it explicitly.
set -Eeuo pipefail
trap 'echo "ERROR: line $LINENO: $BASH_COMMAND" >&2' ERR
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE=https://mirror.cachyos.org/repo/x86_64/cachyos
PORPHYX=https://github.com/kyulovesfc/porphyx/releases/download/repo
KEYFPR=882DCFE48E2051D48E2562ABF3B607488DB35A47
OUT="${PX_FETCH_DIR:-$HOME/porphyx-pkgs/fetch}"
PUBLISH=0; PKGS=()
for a in "$@"; do
  case "$a" in --publish) PUBLISH=1 ;; -*) echo "usage: repo-fetch.sh [--publish] [package ...]" >&2; exit 1 ;; *) PKGS+=("$a") ;; esac
done
[ "${#PKGS[@]}" -gt 0 ] || PKGS=(linux-cachyos-eac linux-cachyos-eac-nvidia-open cachyos-eac-signing-key pacman shelly shelly-flatpak-backend)
for t in curl bsdtar pacman pacman-key fakeroot sha256sum; do command -v "$t" >/dev/null || { echo "ERROR: missing $t" >&2; exit 1; }; done
pacman-key --list-keys "$KEYFPR" >/dev/null 2>&1 || { echo "ERROR: CachyOS key not in the pacman keyring: sudo pacman-key --recv-keys $KEYFPR && sudo pacman-key --lsign-key $KEYFPR" >&2; exit 1; }

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/cachy" "$T/porphyx" "$T/db/local"
curl -fsSL --retry 3 -o "$T/cachyos.db" "$BASE/cachyos.db"
curl -fsSL --retry 3 -o "$T/porphyx.db" "$PORPHYX/porphyx.db"
bsdtar -xf "$T/cachyos.db" -C "$T/cachy"
bsdtar -xf "$T/porphyx.db" -C "$T/porphyx"
field() { awk -v k="%$2%" '$0 == k { getline; print; exit }' "$1"; }
find_desc() {
  local d
  for d in "$1/$2"-*/desc; do
    if [ -f "$d" ] && [ "$(field "$d" NAME)" = "$2" ]; then echo "$d"; return 0; fi
  done
  return 1
}

rm -rf "$OUT"; mkdir -p "$OUT"
FILES=()
for p in "${PKGS[@]}"; do
  c="$(find_desc "$T/cachy" "$p")" || { echo "ERROR: $p is not in the CachyOS repo" >&2; exit 1; }
  new="$(field "$c" VERSION)"; old="-"
  if o="$(find_desc "$T/porphyx" "$p")"; then old="$(field "$o" VERSION)"; fi
  if [ "$new" = "$old" ]; then echo "$p: $old (same)"; continue; fi
  echo "$p: $old -> $new"
  f="$(field "$c" FILENAME)"
  curl -fSL --retry 3 -o "$OUT/$f" "$BASE/$f"
  curl -fsSL --retry 3 -o "$OUT/$f.sig" "$BASE/$f.sig"
  echo "$(field "$c" SHA256SUM)  $OUT/$f" | sha256sum -c --quiet
  pacman-key --verify "$OUT/$f.sig" "$OUT/$f" >/dev/null 2>&1 || { echo "ERROR: bad or untrusted signature: $f" >&2; exit 1; }
  FILES+=("$OUT/$f")
done
if [ "${#FILES[@]}" -eq 0 ]; then echo "[porphyx] is up to date"; exit 0; fi

# gate: everything must install on a clean system with the repo snapshot
cp /etc/pacman.conf "$T/pacman.conf"
PX_PACMAN_CONF="$T/pacman.conf" PX_MIRRORLIST="$T/mirrorlist" bash "$HERE/../porphyx/repos.sh" >/dev/null
fakeroot -- pacman -Sy --disable-sandbox --config "$T/pacman.conf" --dbpath "$T/db" --logfile /dev/null >/dev/null
if ! pacman -U --print --noconfirm --config "$T/pacman.conf" --dbpath "$T/db" "${FILES[@]}" >"$T/plan" 2>&1; then
  cat "$T/plan" >&2
  echo "ERROR: these packages do not resolve against the snapshot (nvidia-utils mismatch?): bump porphyx/snapshot.conf first" >&2
  exit 1
fi
echo "gate ok: ${#FILES[@]} package(s) resolve against the snapshot"
if [ "$PUBLISH" = 1 ]; then "$HERE/repo-publish.sh" "${FILES[@]}"; else echo "downloaded to $OUT (not published: add --publish)"; fi
