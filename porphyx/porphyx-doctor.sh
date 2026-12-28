#!/usr/bin/env bash
# porphyx-doctor.sh - comprueba que el sistema puede volver a arrancar. Solo lee, no cambia nada.
# Uso: porphyx doctor. Sale con 1 si no conviene reiniciar. PX_ROOT solo es para pruebas.
set -uo pipefail
R="${PX_ROOT:-}"
FAILS=0; WARNS=0
bad()  { echo "FALLA: $*"; FAILS=$((FAILS+1)); }
warn() { echo "AVISO: $*"; WARNS=$((WARNS+1)); }

[ -n "$R" ] || [ "$(id -u)" -eq 0 ] || { echo "ERROR: corre como root" >&2; exit 2; }

nv=0; pacman -Qq nvidia-utils >/dev/null 2>&1 && nv=1
pkgs=" "
for f in "$R"/usr/lib/modules/*/pkgbase; do
  [ -f "$f" ] || continue
  d="${f%/pkgbase}"; ver="${d##*/}"; pkg="$(cat "$f")"; pkgs="$pkgs$pkg "
  k="$R/boot/vmlinuz-$pkg"; i="$R/boot/initramfs-$pkg.img"
  [ -s "$d/modules.dep" ] || bad "modules.dep vacio o ausente para $ver (sudo depmod $ver)"
  if [ ! -s "$k" ]; then
    bad "falta $k o esta vacio"
  else
    info="$(LC_ALL=C file -b "$k" 2>/dev/null)"
    case "$info" in
      *"version $ver "*) ;;
      *"version "*) bad "$k no es de la version $ver que tiene modulos" ;;
    esac
  fi
  if [ ! -s "$i" ]; then
    bad "falta $i o esta vacio (sudo mkinitcpio -P)"
  elif command -v lsinitcpio >/dev/null && ! lsinitcpio "$i" >/dev/null 2>&1; then
    bad "$i esta danado (sudo mkinitcpio -P)"
  fi
  if [ "$nv" = 1 ] && ! modinfo -k "$ver" nvidia >/dev/null 2>&1; then
    if [ "$pkg" = linux ]; then bad "sin modulo NVIDIA para $ver"; else warn "sin modulo NVIDIA para $ver ($pkg)"; fi
  fi
done
[ "$pkgs" != " " ] || bad "no hay ningun kernel con modulos"

for k in "$R"/boot/vmlinuz-*; do
  [ -e "$k" ] || continue
  p="${k##*/vmlinuz-}"
  [[ "$pkgs" == *" $p "* ]] || warn "$k no tiene modulos instalados"
done

E="$R/boot/loader/entries/linux.conf"
for c in "$E" "$R"/boot/loader/entries/linux+*.conf; do
  [ -f "$c" ] && { E="$c"; break; }
done
case "$E" in */linux+0*) warn "el kernel principal agoto sus intentos de arranque: esta entrando LTS" ;; esac
if [ -f "$E" ]; then
  while read -r key path _; do
    case "$key" in
      linux|initrd) [ -s "$R/boot$path" ] || bad "la entrada por defecto apunta a $path, que no existe" ;;
    esac
  done < "$E"
else
  bad "falta la entrada de arranque por defecto ($E)"
fi

free="$(df -Pm "$R/boot" 2>/dev/null | awk 'NR==2{print $4}')"
[ -z "$free" ] || [ "$free" -ge 100 ] || warn "quedan $free MB libres en /boot"

if [ -z "$R" ]; then
  failed="$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
  [ -z "$failed" ] || warn "unidades fallidas: $failed"
  root="$(findmnt -no SOURCE /)"
  while read -r name type _; do
    [ "$type" = file ] && [ "$(findmnt -no SOURCE -T "$name")" = "$root" ] &&
      warn "el swapfile $name esta dentro de @ e impide los snapshots"
  done < <(swapon --show=NAME,TYPE --noheadings 2>/dev/null)
  [ ! -e /var/lib/pacman/db.lck ] || pgrep -x pacman >/dev/null || warn "quedo /var/lib/pacman/db.lck"
fi

if [ "$FAILS" -gt 0 ]; then
  echo "doctor: $FAILS fallas, $WARNS avisos. NO REINICIES sin corregirlas."
  echo "Para volver atras: elige un snapshot${PX_PRE:+ (el #$PX_PRE es el previo)} en el menu de arranque y corre porphyx rollback."
  exit 1
fi
echo "doctor: sin fallas, $WARNS avisos"
