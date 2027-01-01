#!/usr/bin/env bash
# Audits the package set Porphyx ships, in a throwaway root: missing libraries (checkrebuild)
# and known vulnerabilities that already have a fix (arch-audit).
# Use: bash tools/offline-repo.sh && bash tools/audit.sh   (report: ~/.cache/porphyx-audit.txt)
set -Eeuo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
SNAP=$(sed -n 's/^PX_SNAPSHOT=//p' porphyx/snapshot.conf | head -n 1)
BASE="$HOME/.cache/porphyx-offline"
REPORT="$HOME/.cache/porphyx-audit.txt"
[ -n "$SNAP" ] && [ -d "$BASE/repo" ] || { echo "ERROR: run bash tools/offline-repo.sh first" >&2; exit 1; }
W=$(mktemp -d "$BASE/audit.XXXXXX")
trap 'sudo rm -rf --one-file-system "$W"' EXIT
mkdir "$W/root"
{
  printf '[options]\nArchitecture = x86_64\nSigLevel = Required DatabaseOptional\nCacheDir = %s\nParallelDownloads = 5\n' "$BASE/cache"
  printf '\n[porphyx]\nServer = https://porphyx.gitlab.io/porphyx/x86_64\n'
  for r in core extra multilib; do
    printf '\n[%s]\nServer = https://archive.archlinux.org/repos/%s/$repo/os/$arch\n' "$r" "$SNAP"
  done
} > "$W/pacman.conf"
mapfile -t PKGS < <(command ls "$BASE/repo" | grep -E '\.pkg\.tar\.[a-z]+$' | sed -E 's/(-[^-]+){3}\.pkg\.tar\.[a-z]+$//')
[ "${#PKGS[@]}" -gt 0 ] || { echo "ERROR: empty offline repo" >&2; exit 1; }
sudo env LC_ALL=C pacstrap -c -M -P -C "$W/pacman.conf" "$W/root" "${PKGS[@]}" rebuild-detector arch-audit
{
  echo "== snapshot $SNAP, ${#PKGS[@]} packages"
  echo "== checkrebuild (missing libraries)"
  sudo env LC_ALL=C arch-chroot "$W/root" checkrebuild -v -i porphyx -i core -i extra -i multilib
  echo "== arch-audit (vulnerable, fix available)"
  found=$(sudo env LC_ALL=C arch-chroot "$W/root" arch-audit --upgradable)
  echo "${found:-none}"
} | tee "$REPORT"
