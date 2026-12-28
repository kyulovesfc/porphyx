# tools/aur-to-repo.sh - builds AUR packages in a clean Arch chroot (same snapshot as the ISO) and publishes them to [porphyx].
# Use: bash tools/aur-to-repo.sh package [...]
set -Eeuo pipefail
trap 'echo "ERROR: line $LINENO: $BASH_COMMAND" >&2' ERR
die() { echo "ERROR: $*" >&2; exit 1; }
[ "$#" -gt 0 ] || die "use: bash tools/aur-to-repo.sh package [...]"
HERE="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
MK=/usr/share/devtools/makepkg.conf.d/x86_64.conf
command -v mkarchroot >/dev/null || die "devtools is missing"
grep -q -- '-march=x86-64 ' "$MK" || die "$MK does not build for plain x86-64"
SNAP=$(sed -n 's/^PX_SNAPSHOT=//p' "$HERE/porphyx/snapshot.conf" | head -n 1)
[ -n "$SNAP" ] || die "no PX_SNAPSHOT"
CH="$HOME/.cache/porphyx-chroot"
W=$(mktemp -d "$HOME/.cache/porphyx-aur.XXXXXX")
sudo rm -rf "$CH"
mkdir -p "$CH"

PX_MIRROR_PORT=8992 python3 "$HERE/porphyx/porphyx-mirror" >/dev/null 2>&1 &
trap 'kill %1 2>/dev/null || true' EXIT

{
  printf '[options]\nArchitecture = x86_64\nSigLevel = Required DatabaseOptional\nLocalFileSigLevel = Optional\n'
  for r in core extra; do
    printf '\n[%s]\nServer = http://127.0.0.1:8992/repos/%s/$repo/os/$arch\nServer = https://archive.archlinux.org/repos/%s/$repo/os/$arch\n' "$r" "$SNAP" "$SNAP"
  done
} > "$W/pacman.conf"

mkarchroot -C "$W/pacman.conf" -M "$MK" "$CH/root" base-devel git

BUILT=()
for p in "$@"; do
  git clone -q "https://aur.archlinux.org/$p.git" "$W/$p"
  [ -f "$W/$p/PKGBUILD" ] || die "$p is not in the AUR"
  echo "== PKGBUILD of $p (commit $(git -C "$W/$p" rev-parse --short HEAD))"
  command cat "$W/$p/PKGBUILD"
  ( cd "$W/$p" && PKGDEST="$PWD" makechrootpkg -c -r "$CH" )
  for f in "$W/$p"/*.pkg.tar.zst; do
    case "$(basename "$f")" in *-debug-*) continue ;; esac
    BUILT+=("$f")
  done
done
[ "${#BUILT[@]}" -gt 0 ] || die "nothing was built"

bash "$HERE/tools/repo-publish.sh" "${BUILT[@]}"
sudo rm -rf "$CH" "$W"
echo "published: ${BUILT[*]##*/}"
