#!/usr/bin/env bash
# Descarga la ISO de Porphyx desde SourceForge y verifica la firma y el sha256.
# Uso:  curl -fsSL https://raw.githubusercontent.com/kyulovesfc/porphyx/main/get-iso.sh | bash
#       (carpeta distinta: ... | bash -s -- /ruta)   (grabar a USB: ... | USB=/dev/sdX bash)
#       (ISO sin internet: ... | KIND=offline bash)
set -eu
PROJECT="porphyx"
KIND="${KIND:-online}"
BASE="https://downloads.sourceforge.net/project/$PROJECT/zephyrus-alpha"
KEY='porphyx namespaces="porphyx-iso" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGYqtWAVzPXhjBbl3BzKNLyh2HPdojFMrxWZwVdJOAnY'
DEST="${1:-$HOME/Downloads}"
die() { echo "ERROR: $*" >&2; exit 1; }
command -v ssh-keygen >/dev/null 2>&1 || die "instala openssh para verificar la firma"
LATEST=$(curl -fsSL "$BASE/latest-$KIND.txt" | head -n 1)
case "$LATEST" in *..*) die "indice no valido" ;; [0-9]*/Porphyx-*.iso) ;; *) die "no hay ISO $KIND publicada" ;; esac
NAME=${LATEST##*/}
mkdir -p "$DEST"; cd "$DEST"
echo "descargando $NAME en $DEST"
n=0
until curl -fL -C - -o "$NAME" "$BASE/$KIND/$LATEST"; do
  n=$((n+1))
  [ "$n" -lt 30 ] || die "la descarga no se completo; vuelve a ejecutar para reanudarla"
  echo "conexion cortada, reanudando ($n/30)"
  sleep 15
done
curl -fsSL -o "$NAME.sha256" "$BASE/$KIND/$LATEST.sha256"
curl -fsSL -o "$NAME.sha256.sig" "$BASE/$KIND/$LATEST.sha256.sig"
S=$(mktemp); trap 'rm -f "$S"' EXIT
printf '%s\n' "$KEY" > "$S"
ssh-keygen -Y verify -f "$S" -I porphyx -n porphyx-iso -s "$NAME.sha256.sig" < "$NAME.sha256" || die "la firma no es valida: no uses esta ISO"
[ "$(awk '{print $2}' "$NAME.sha256")" = "$NAME" ] || die "el sha256 firmado es de otro archivo"
sha256sum -c "$NAME.sha256"
echo "ISO lista: $DEST/$NAME"
if [ -n "${USB:-}" ]; then
  lsblk "$USB" 2>/dev/null || die "dispositivo $USB no existe"
  printf 'Esto BORRA todo en %s. Escribe BORRAR para continuar: ' "$USB"
  read -r ok </dev/tty
  [ "$ok" = "BORRAR" ] || { echo "cancelado"; exit 0; }
  sudo dd if="$NAME" of="$USB" bs=4M status=progress conv=fsync
  sync; echo "USB lista"
fi
