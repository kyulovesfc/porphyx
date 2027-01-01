#!/usr/bin/env bash
# porphyx-rollback.sh - deja como sistema permanente el snapshot que esta arrancado.
# Uso: porphyx rollback [--yes]. El @ actual se conserva como @.broken-<fecha>. /home no se toca.
set -Eeuo pipefail
die() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run as root"
[ "$(findmnt -no FSTYPE /)" = overlay ] || die "first boot the snapshot you want to go back to (boot menu)"
N="$(grep -oE 'subvol=/?@\.snapshots/[0-9]+/snapshot' /proc/cmdline | grep -oE '[0-9]+' || true)"
[ -n "$N" ] || die "no snapshot number on the kernel command line"
mountpoint -q /boot || die "/boot is not mounted"
DEV="$(findmnt -no SOURCE /.snapshots)"; DEV="${DEV%%\[*}"
[ -b "$DEV" ] || die "cannot find the disk of /.snapshots"

if [ "${1:-}" != --yes ]; then
  read -rp "Snapshot #$N will become the system. Type YES to continue: " R
  [ "$R" = YES ] || die "cancelled"
fi

TOP="$(mktemp -d /run/porphyx-rollback.XXXXXX)"
BK="$(mktemp -d /tmp/porphyx-esp.XXXXXX)"
TOUCHED=0; DONE=0
cleanup() {
  if [ "$DONE" = 0 ]; then
    if [ "$TOUCHED" = 1 ]; then
      cp "$BK"/* /boot/ && echo "kernels in /boot restored" >&2
    fi
    if [ -d "$TOP/@" ] && [ -d "$TOP/@.new" ]; then btrfs subvolume delete "$TOP/@.new" >/dev/null || true; fi
  fi
  umount "$TOP" 2>/dev/null && rmdir "$TOP"
  rm -rf "$BK"
}
trap cleanup EXIT
mount -o subvolid=5 "$DEV" "$TOP"

SRC="$TOP/@.snapshots/$N/snapshot"; NEW="$TOP/@.new"
[ -d "$SRC" ] || die "snapshot #$N does not exist"
[ -d "$TOP/@" ] || die "subvolume @ does not exist"
[ ! -e "$NEW" ] || die "@.new already exists (earlier attempt): check it before going on"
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
  [ -s "$d/vmlinuz" ] || die "the snapshot has no kernel image for $ver"
  depmod "$ver"
  cp "$d/vmlinuz" "/boot/vmlinuz-$pkg"
  found=1
done
[ "$found" = 1 ] || die "the snapshot has no kernels"
mkinitcpio -P || die "mkinitcpio failed"
for k in /boot/vmlinuz-*; do
  p="${k#/boot/vmlinuz-}"
  [ -s "/boot/initramfs-$p.img" ] || die "empty initramfs for $p"
done
sync

TS="$(date +%Y%m%d-%H%M%S)"
mv "$TOP/@" "$TOP/@.broken-$TS"
mv "$NEW" "$TOP/@" || { mv "$TOP/@.broken-$TS" "$TOP/@"; die "could not put the new @ in place"; }
DONE=1
# the restored kernel starts clean: the entry loses its boot counter
for f in /boot/loader/entries/linux+*.conf; do
  [ -f "$f" ] && mv -f "$f" /boot/loader/entries/linux.conf
done
sync
/usr/local/bin/porphyx-snapshot-entries || echo "WARNING: snapshot entries were not refreshed" >&2
echo "OK: snapshot #$N restored. The previous system is in @.broken-$TS. Reboot and pick Porphyx."
