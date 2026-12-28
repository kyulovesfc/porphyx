#!/usr/bin/env bash
# Sube la ISO mas reciente de iso/out a SourceForge, con sha256 y firma.
# Uso: iso/publish-iso.sh [online|offline]
set -euo pipefail
cd "$(dirname "$0")/.."
KIND="${1:-online}"
case "$KIND" in online|offline) ;; *) echo "uso: $0 [online|offline]"; exit 1 ;; esac
SF_USER="${SF_USER:-$(git config --get porphyx.sfuser || true)}"
[ -n "$SF_USER" ] || { echo "ERROR: falta el usuario: git config porphyx.sfuser TU_USUARIO"; exit 1; }
PROJECT=$(sed -n 's/^PROJECT="\(.*\)"$/\1/p' get-iso.sh)
SF_KEY="${SF_KEY:-$HOME/.ssh/porphyx_sf}"
SIGN_KEY="${SIGN_KEY:-$HOME/.ssh/porphyx_sign}"
if [ "$KIND" = offline ]; then
  ISO=$(command ls -t iso/out/Porphyx-*offline*.iso 2>/dev/null | head -n 1 || true)
else
  ISO=$(command ls -t iso/out/Porphyx-*.iso 2>/dev/null | grep -v offline | head -n 1 || true)
fi
[ -n "$ISO" ] || { echo "ERROR: no hay ISO $KIND en iso/out"; exit 1; }
NAME=$(basename "$ISO")
VER=$(printf '%s' "$NAME" | grep -oE '[0-9]{4}\.[0-9]{2}\.[0-9]{2}')
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
D="$T/iso/zephyrus-alpha/$KIND/$VER"
mkdir -p "$D" "$T/latest/zephyrus-alpha"
ln -s "$(readlink -f "$ISO")" "$D/$NAME"
echo "preparando $NAME"
( cd "$D" && sha256sum "$NAME" > "$NAME.sha256" && ssh-keygen -q -Y sign -f "$SIGN_KEY" -n porphyx-iso "$NAME.sha256" )
printf '%s/%s\n' "$VER" "$NAME" > "$T/latest/zephyrus-alpha/latest-$KIND.txt"
DEST="$SF_USER@frs.sourceforge.net:/home/frs/project/$PROJECT/"
up() { rsync -rtL --chmod=D755,F644 --partial --progress -e "ssh -i $SF_KEY" "$1/" "$DEST"; }
up "$T/iso"
up "$T/latest"
echo "publicada: https://sourceforge.net/projects/$PROJECT/files/zephyrus-alpha/$KIND/$VER/"
