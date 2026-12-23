#!/usr/bin/env bash
# Publica en [porphyx] el systemd-boot firmado por CachyOS, sin su dependencia de systemd
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
# repo-fetch falla a proposito en la resolucion; la descarga ya queda verificada
PX_FETCH_DIR="$t/fetch" "$here/repo-fetch.sh" systemd-boot-cachyos-signed >"$t/log" 2>&1 || true
f=$(find "$t/fetch" -name 'systemd-boot-cachyos-signed-*.pkg.tar.zst' 2>/dev/null | head -n1)
[ -n "$f" ] && pacman-key --verify "$f.sig" "$f" >/dev/null 2>&1 || { cat "$t/log" >&2; echo "ERROR: descarga no verificada" >&2; exit 1; }
ver=$(bsdtar -xOf "$f" .PKGINFO | sed -n 's/^pkgver = //p')
export SRC_PKG="$f"
cat > "$t/PKGBUILD" <<PKG
pkgname=porphyx-eac-loader-efi
pkgver=${ver%-*}
pkgrel=${ver##*-}
pkgdesc="systemd-boot signed by CachyOS for Easy Anti-Cheat"
arch=(any)
license=(LGPL-2.1-or-later)
options=('!strip' '!debug')
PKG
cat >> "$t/PKGBUILD" <<'PKG'
package() {
  bsdtar -xOf "$SRC_PKG" usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed > sd.efi
  sbverify --cert /usr/share/cachyos-eac/cachyos-eac-ca.crt sd.efi
  install -Dm644 sd.efi "$pkgdir/usr/share/porphyx/eac/systemd-bootx64.efi"
}
PKG
(cd "$t" && PKGDEST="$t/out" BUILDDIR="$t/build" makepkg -d)
"$here/repo-publish.sh" "$t"/out/porphyx-eac-loader-efi-*.pkg.tar.*
