# tools/offline-repo.sh - downloads every package an install can need and builds a self-contained pacman repo from them.
# Use: bash tools/offline-repo.sh        (result in ~/.cache/porphyx-offline/repo)
set -Eeuo pipefail
trap 'echo "ERROR: line $LINENO: $BASH_COMMAND" >&2' ERR
die() { echo "ERROR: $*" >&2; exit 1; }
HERE="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
SNAP=$(sed -n 's/^PX_SNAPSHOT=//p' "$HERE/porphyx/snapshot.conf" | head -n 1)
[ -n "$SNAP" ] || die "no PX_SNAPSHOT"
BASE="$HOME/.cache/porphyx-offline"
CACHE="$BASE/cache"
REPO="$BASE/repo"
mkdir -p "$CACHE"
rm -rf "$REPO"
mkdir -p "$REPO"
W=$(mktemp -d "$BASE/work.XXXXXX")
mkdir -p "$W/db" "$W/check"

PX_MIRROR_PORT=8992 python3 "$HERE/porphyx/porphyx-mirror" >/dev/null 2>&1 &
MIRROR=$!
trap 'kill "$MIRROR" 2>/dev/null || true; sudo rm -rf "$W"' EXIT
sleep 1

{
  printf '[options]\nArchitecture = x86_64\nSigLevel = Required DatabaseOptional\nParallelDownloads = 5\n'
  printf '\n[porphyx]\nServer = https://github.com/kyulovesfc/porphyx/releases/download/repo\n'
  for r in core extra multilib; do
    printf '\n[%s]\nServer = http://127.0.0.1:8992/repos/%s/$repo/os/$arch\nServer = https://archive.archlinux.org/repos/%s/$repo/os/$arch\n' "$r" "$SNAP" "$SNAP"
  done
} > "$W/pacman.conf"

# lists of the repo, plus what the installer scripts add by themselves (kernels, GPU drivers, boot)
{
  for f in iso/target-packages.txt porphyx/essential-packages.txt porphyx/official-packages.txt porphyx/noctalia-packages.txt; do
    sed 's/#.*//' "$HERE/$f"
  done
  echo "linux-lts nvidia-open nvidia-open-lts sbctl amd-ucode intel-ucode wpa_supplicant plymouth accountsservice"
  echo "less xdg-utils desktop-file-utils pacman snapper btrfs-progs dosfstools"
  echo "vulkan-intel lib32-vulkan-intel intel-media-driver vulkan-nouveau lib32-vulkan-nouveau"
  echo "vulkan-swrast lib32-vulkan-swrast vulkan-virtio lib32-vulkan-virtio"
  echo "umbriel xdg-desktop-portal-umbriel luciole lavat oh-my-zsh-git zsh-theme-powerlevel10k-git tty-clock fetch-git"
  echo "linux-cachyos-eac linux-cachyos-eac-nvidia-open cachyos-eac-signing-key porphyx-eac-loader-efi"
} | tr -s ' \t' '\n' | grep -v '^$' | sort -u > "$W/names"

pm() { sudo pacman --config "$W/pacman.conf" --dbpath "$W/db" --cachedir "$CACHE" "$@"; }
pm -Sy
MISSING=()
while read -r p; do
  pm -Si "$p" >/dev/null 2>&1 || pm -Sg "$p" >/dev/null 2>&1 || MISSING+=("$p")
done < "$W/names"
[ "${#MISSING[@]}" = 0 ] || die "not in any repo: ${MISSING[*]}"

mapfile -t NAMES < "$W/names"
pm -Sw --noconfirm "${NAMES[@]}"
pm -Sp --print-format '%f' "${NAMES[@]}" > "$W/files"
while read -r f; do
  cp --reflink=auto "$CACHE/$f" "$REPO/"
done < "$W/files"
repo-add -q "$REPO/offline.db.tar.gz" "$REPO"/*.pkg.tar.* >/dev/null

# proof: the same list must resolve with this repo as the only source
printf '[options]\nArchitecture = x86_64\nSigLevel = Never\n\n[offline]\nServer = file://%s\n' "$REPO" > "$W/offline.conf"
sudo pacman --config "$W/offline.conf" --dbpath "$W/check" -Sy >/dev/null
sudo pacman --config "$W/offline.conf" --dbpath "$W/check" -Sp "${NAMES[@]}" >/dev/null || die "the local repo is not self-contained"

echo "offline repo: $(wc -l < "$W/files") packages, $(du -sh "$REPO" | cut -f1) in $REPO"
