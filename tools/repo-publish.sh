#!/usr/bin/env bash
# Publica paquetes en el repo pacman [porphyx] (release "repo" de GitHub).
# Uso: tools/repo-publish.sh paquete.pkg.tar.zst [...]
# Baja el repo actual, agrega los paquetes con repo-add y sube primero los paquetes y al final la base de datos.
set -Eeuo pipefail
trap 'echo "ERROR: linea $LINENO: $BASH_COMMAND" >&2' ERR
REPO=kyulovesfc/porphyx
TAG=repo
W="${PX_REPO_WORK:-$HOME/porphyx-repo}"
[ "$#" -gt 0 ] || { echo "uso: repo-publish.sh paquete.pkg.tar.zst [...]" >&2; exit 1; }
for t in gh repo-add bsdtar; do command -v "$t" >/dev/null || { echo "ERROR: falta $t" >&2; exit 1; }; done
gh auth status >/dev/null 2>&1 || { echo "ERROR: gh sin sesion (gh auth login)" >&2; exit 1; }
NEW=()
for f in "$@"; do
  case "$f" in *.pkg.tar.zst) ;; *) echo "ERROR: no es un paquete: $f" >&2; exit 1 ;; esac
  [ -f "$f" ] || { echo "ERROR: no existe $f" >&2; exit 1; }
  NEW+=("$(basename "$f")")
done
rm -rf "$W"; mkdir -p "$W"
gh release download "$TAG" -R "$REPO" -D "$W" --pattern '*.pkg.tar.zst' --pattern porphyx.db --pattern porphyx.files
[ -s "$W/porphyx.db" ] && [ -s "$W/porphyx.files" ] || { echo "ERROR: faltan porphyx.db o porphyx.files en el release" >&2; exit 1; }
for f in "$@"; do cp -f "$f" "$W/"; done
cd "$W"
mv porphyx.db porphyx.db.tar.gz
mv porphyx.files porphyx.files.tar.gz
bsdtar -tf porphyx.db.tar.gz >/dev/null || { echo "ERROR: porphyx.db del release no es un archivo valido" >&2; exit 1; }
bsdtar -tf porphyx.files.tar.gz >/dev/null || { echo "ERROR: porphyx.files del release no es un archivo valido" >&2; exit 1; }
repo-add porphyx.db.tar.gz "${NEW[@]}"
cp -f --remove-destination porphyx.db.tar.gz porphyx.db
cp -f --remove-destination porphyx.files.tar.gz porphyx.files
for n in "${NEW[@]}"; do
  pk=$(bsdtar -xOf "$n" .PKGINFO | awk -F' = ' '$1 == "pkgname" {print $2}')
  ver=$(bsdtar -xOf "$n" .PKGINFO | awk -F' = ' '$1 == "pkgver" {print $2}')
  bsdtar -tf porphyx.db | grep -qFx "$pk-$ver/" || { echo "ERROR: $pk-$ver no quedo en porphyx.db" >&2; exit 1; }
  bsdtar -tf porphyx.files | grep -qFx "$pk-$ver/" || { echo "ERROR: $pk-$ver no quedo en porphyx.files" >&2; exit 1; }
done
gh release upload "$TAG" -R "$REPO" --clobber "${NEW[@]}"
gh release upload "$TAG" -R "$REPO" --clobber porphyx.db porphyx.files
echo "publicado en $REPO ($TAG): ${NEW[*]}"
