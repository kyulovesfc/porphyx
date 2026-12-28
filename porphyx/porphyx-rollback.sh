#!/usr/bin/env bash
# porphyx-rollback.sh - deja como sistema permanente el snapshot que esta arrancado.
# Uso: porphyx rollback [--yes]. El @ actual se conserva como @.broken-<fecha>. /home no se toca.
set -Eeuo pipefail
die() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "corre como root"
[ "$(findmnt -no FSTYPE /)" = overlay ] || die "arranca primero el snapshot al que quieres volver (menu de arranque)"
N="$(grep -oE 'subvol=/?@\.snapshots/[0-9]+/snapshot' /proc/cmdline | grep -oE '[0-9]+' || true)"
[ -n "$N" ] || die "no encuentro el numero de snapshot en la linea de arranque"
mountpoint -q /boot || die "/boot no esta montado"
DEV="$(findmnt -no SOURCE /.snapshots)"; DEV="${DEV%%\[*}"
[ -b "$DEV" ] || die "no encuentro el disco de /.snapshots"

if [ "${1:-}" != --yes ]; then
  read -rp "El snapshot #$N pasa a ser el sistema. Escribe SI para continuar: " R
  [ "$R" = SI ] || die "cancelado"
fi

TOP="$(mktemp -d /run/porphyx-rollback.XXXXXX)"
BK="$(mktemp -d /tmp/porphyx-esp.XXXXXX)"
TOUCHED=0; DONE=0
cleanup() {
  if [ "$DONE" = 0 ]; then
    if [ "$TOUCHED" = 1 ]; then
      cp "$BK"/* /boot/ && echo "kernels de /boot restaurados" >&2
    fi
    if [ -d "$TOP/@" ] && [ -d "$TOP/@.new" ]; then btrfs subvolume delete "$TOP/@.new" >/dev/null || true; fi
  fi
  umount "$TOP" 2>/dev/null && rmdir "$TOP"
  rm -rf "$BK"
}
trap cleanup EXIT
mount -o subvolid=5 "$DEV" "$TOP"

SRC="$TOP/@.snapshots/$N/snapshot"; NEW="$TOP/@.new"
[ -d "$SRC" ] || die "no existe el snapshot #$N"
[ -d "$TOP/@" ] || die "no existe el subvolumen @"
[ ! -e "$NEW" ] || die "ya existe @.new (intento anterior): revisalo antes de seguir"
btrfs subvolume snapshot "$SRC" "$NEW" >/dev/null

# restos del momento en que se tomo el snapshot
rm -f "$NEW/var/lib/pacman/db.lck" "$NEW/var/lib/porphyx/needs-clean-snapshot"
sed -i 's/subvolid=[0-9]*,//' "$NEW/etc/fstab"

# /boot debe llevar los mismos kernels que el sistema restaurado
cp /boot/vmlinuz-* /boot/initramfs-*.img "$BK"/
TOUCHED=1
found=0
for f in "$NEW"/usr/lib/modules/*/pkgbase; do
  [ -f "$f" ] || continue
  d="${f%/pkgbase}"; ver="${d##*/}"; pkg="$(cat "$f")"
  [ -s "$d/vmlinuz" ] || die "el snapshot no trae la imagen del kernel $ver"
  depmod "$ver"
  cp "$d/vmlinuz" "/boot/vmlinuz-$pkg"
  found=1
done
[ "$found" = 1 ] || die "el snapshot no tiene kernels"
mkinitcpio -P || die "mkinitcpio fallo"
for k in /boot/vmlinuz-*; do
  p="${k#/boot/vmlinuz-}"
  [ -s "/boot/initramfs-$p.img" ] || die "initramfs de $p vacio"
done
sync

TS="$(date +%Y%m%d-%H%M%S)"
mv "$TOP/@" "$TOP/@.broken-$TS"
mv "$NEW" "$TOP/@" || { mv "$TOP/@.broken-$TS" "$TOP/@"; die "no se pudo colocar el nuevo @"; }
DONE=1
# the restored kernel starts clean: the entry loses its boot counter
for f in /boot/loader/entries/linux+*.conf; do
  [ -f "$f" ] && mv -f "$f" /boot/loader/entries/linux.conf
done
sync
/usr/local/bin/porphyx-snapshot-entries || echo "AVISO: no se regeneraron las entradas de snapshots" >&2
echo "OK: snapshot #$N restaurado. El sistema anterior quedo en @.broken-$TS. Reinicia y elige Porphyx."
