#!/usr/bin/env bash
# porphyx-doctor.sh - comprueba que el sistema puede volver a arrancar. Solo lee, no cambia nada.
# Uso: porphyx doctor. Sale con 1 si no conviene reiniciar. PX_ROOT solo es para pruebas.
set -uo pipefail
R="${PX_ROOT:-}"
FAILS=0; WARNS=0
bad()  { echo "FAIL: $*"; FAILS=$((FAILS+1)); }
warn() { echo "WARNING: $*"; WARNS=$((WARNS+1)); }

[ -n "$R" ] || [ "$(id -u)" -eq 0 ] || { echo "ERROR: run as root" >&2; exit 2; }

nv=0; pacman -Qq nvidia-utils >/dev/null 2>&1 && nv=1
pkgs=" "
for f in "$R"/usr/lib/modules/*/pkgbase; do
  [ -f "$f" ] || continue
  d="${f%/pkgbase}"; ver="${d##*/}"; pkg="$(cat "$f")"; pkgs="$pkgs$pkg "
  k="$R/boot/vmlinuz-$pkg"; i="$R/boot/initramfs-$pkg.img"
  [ -s "$d/modules.dep" ] || bad "modules.dep empty or missing for $ver (sudo depmod $ver)"
  if [ ! -s "$k" ]; then
    bad "$k is missing or empty"
  else
    info="$(LC_ALL=C file -b "$k" 2>/dev/null)"
    case "$info" in
      *"version $ver "*) ;;
      *"version "*) bad "$k does not match the module version $ver" ;;
    esac
  fi
  if [ ! -s "$i" ]; then
    bad "$i is missing or empty (sudo mkinitcpio -P)"
  elif command -v lsinitcpio >/dev/null && ! lsinitcpio "$i" >/dev/null 2>&1; then
    bad "$i is damaged (sudo mkinitcpio -P)"
  fi
  if [ "$nv" = 1 ] && ! modinfo -k "$ver" nvidia >/dev/null 2>&1; then
    if [ "$pkg" = linux ]; then bad "no NVIDIA module for $ver"; else warn "no NVIDIA module for $ver ($pkg)"; fi
  fi
done
[ "$pkgs" != " " ] || bad "no kernel with modules found"

for k in "$R"/boot/vmlinuz-*; do
  [ -e "$k" ] || continue
  p="${k##*/vmlinuz-}"
  [[ "$pkgs" == *" $p "* ]] || warn "$k has no installed modules"
done

E="$R/boot/loader/entries/linux.conf"
for c in "$E" "$R"/boot/loader/entries/linux+*.conf; do
  [ -f "$c" ] && { E="$c"; break; }
done
case "$E" in */linux+0*) warn "the main kernel ran out of boot attempts: LTS is booting" ;; esac
if [ -f "$E" ]; then
  while read -r key path _; do
    case "$key" in
      linux|initrd) [ -s "$R/boot$path" ] || bad "the default boot entry points to $path, which does not exist" ;;
    esac
  done < "$E"
else
  bad "the default boot entry is missing ($E)"
fi

free="$(df -Pm "$R/boot" 2>/dev/null | awk 'NR==2{print $4}')"
[ -z "$free" ] || [ "$free" -ge 100 ] || warn "only $free MB free on /boot"

if [ -z "$R" ]; then
  failed="$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
  [ -z "$failed" ] || warn "failed units: $failed"
  root="$(findmnt -no SOURCE /)"
  while read -r name type _; do
    [ "$type" = file ] && [ "$(findmnt -no SOURCE -T "$name")" = "$root" ] &&
      warn "swapfile $name is inside @ and blocks snapshots"
  done < <(swapon --show=NAME,TYPE --noheadings 2>/dev/null)
  [ ! -e /var/lib/pacman/db.lck ] || pgrep -x pacman >/dev/null || warn "stale /var/lib/pacman/db.lck"
fi

# desktop: the session needs these to come up
if [ -z "$R" ]; then
  systemctl is-enabled --quiet greetd 2>/dev/null || bad "greetd is not enabled (sudo systemctl enable greetd)"
  systemctl is-enabled --quiet NetworkManager 2>/dev/null || warn "NetworkManager is not enabled (sudo systemctl enable NetworkManager)"
  for p in umbriel noctalia noctalia-greeter; do
    files="$(pacman -Qlq "$p" 2>/dev/null)" || { bad "$p is not installed"; continue; }
    while read -r bin; do
      [ -f "$bin" ] && [ -x "$bin" ] || continue
      miss="$(ldd "$bin" 2>/dev/null | awk '/not found/{print $1}' | tr '\n' ' ')"
      [ -z "$miss" ] || bad "$bin is missing libraries: $miss"
    done < <(grep '^/usr/bin/' <<<"$files")
  done
  if [ -n "${SUDO_USER:-}" ] && command -v umbriel >/dev/null; then
    sudo -u "$SUDO_USER" -H umbriel config validate >/dev/null 2>&1 ||
      warn "umbriel config is not valid (run: umbriel config validate)"
  fi
fi

if [ "$FAILS" -gt 0 ]; then
  echo "doctor: $FAILS failures, $WARNS warnings. DO NOT REBOOT until they are fixed."
  echo "To go back: pick a snapshot${PX_PRE:+ (#$PX_PRE is the previous one)} in the boot menu and run porphyx rollback. Guide: porphyx recovery"
  exit 1
fi
echo "doctor: no failures, $WARNS warnings"
