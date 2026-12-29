#!/usr/bin/env bash
# Publica paquetes firmados en el repo pacman [porphyx] (release "repo" de GitHub).
# Uso: tools/repo-publish.sh paquete.pkg.tar.zst [...]   |   tools/repo-publish.sh --resign
# Firma con la llave de porphyx/porphyx.gpg todo lo que lista la base, y sube la base de datos al final.
set -Eeuo pipefail
trap 'echo "ERROR: linea $LINENO: $BASH_COMMAND" >&2' ERR
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO=kyulovesfc/porphyx
TAG=repo
W="${PX_REPO_WORK:-$HOME/porphyx-repo}"
export GPG_TTY="${GPG_TTY:-$(tty || true)}"
RESIGN=0
if [ "${1:-}" = "--resign" ]; then RESIGN=1; shift; fi
[ "$#" -gt 0 ] || [ "$RESIGN" = 1 ] || { echo "uso: repo-publish.sh paquete.pkg.tar.zst [...] | --resign" >&2; exit 1; }
for t in gh gpg repo-add bsdtar; do command -v "$t" >/dev/null || { echo "ERROR: falta $t" >&2; exit 1; }; done
gh auth status >/dev/null 2>&1 || { echo "ERROR: gh sin sesion (gh auth login)" >&2; exit 1; }
KEY="$(gpg --show-keys --with-colons "$HERE/../porphyx/porphyx.gpg" | awk -F: '$1 == "fpr" { print $10; exit }')"
gpg --list-secret-keys "$KEY" >/dev/null 2>&1 || { echo "ERROR: falta la llave privada $KEY" >&2; exit 1; }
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
mapfile -t LISTED < <(bsdtar -xOf porphyx.db.tar.gz '*/desc' | awk '$0 == "%FILENAME%" { getline; print }')
[ "${#LISTED[@]}" -gt 0 ] || { echo "ERROR: la base no lista paquetes" >&2; exit 1; }
ALL=("${LISTED[@]}" "${NEW[@]}")
for n in "${ALL[@]}"; do
  [ -f "$n" ] || { echo "ERROR: el release no tiene $n" >&2; exit 1; }
  gpg --yes --local-user "$KEY" --detach-sign --no-armor "$n"
  gpg --verify "$n.sig" "$n" >/dev/null 2>&1 || { echo "ERROR: firma invalida de $n" >&2; exit 1; }
done
repo-add --include-sigs --sign --key "$KEY" porphyx.db.tar.gz "${ALL[@]}"
for x in db files; do
  cp -f --remove-destination "porphyx.$x.tar.gz" "porphyx.$x"
  cp -f --remove-destination "porphyx.$x.tar.gz.sig" "porphyx.$x.sig"
  gpg --verify "porphyx.$x.sig" "porphyx.$x" >/dev/null 2>&1 || { echo "ERROR: porphyx.$x sin firma valida" >&2; exit 1; }
done
E=$(bsdtar -tf porphyx.db | grep -c '/desc$')
S=$(bsdtar -xOf porphyx.db '*/desc' | grep -cx '%PGPSIG%')
[ "$E" = "$S" ] || { echo "ERROR: $S de $E entradas con firma" >&2; exit 1; }
[ "${#NEW[@]}" = 0 ] || gh release upload "$TAG" -R "$REPO" --clobber "${NEW[@]}"
gh release upload "$TAG" -R "$REPO" --clobber ./*.pkg.tar.zst.sig
gh release upload "$TAG" -R "$REPO" --clobber porphyx.db porphyx.db.sig porphyx.files porphyx.files.sig
bash "$HERE/pages-publish.sh" "$W"
echo "publicado en $REPO ($TAG): $E paquetes firmados"
