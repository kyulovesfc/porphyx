#!/usr/bin/env bash
# Arma la ISO: perfil releng de archiso + instalador TUI porphyx-installer (archinstall como motor). El stage corre porphyx setup dentro del sistema instalado.
# Requisito: tener todo commiteado (se copia porphyx/porphyx de HEAD, no del working tree).
set -Eeuo pipefail
trap 'echo "ERROR: linea $LINENO: $BASH_COMMAND" >&2' ERR
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$HERE/.." && pwd)"
W="$HERE/work"
OUT="$HERE/out"
RELENG=/usr/share/archiso/configs/releng

sudo rm -rf "$W"
mkdir -p "$W" "$OUT"
cp -r "$RELENG" "$W/profile"
# KYU-ISO-SNAPSHOT: the live system is built from the same Arch snapshot as the installed one
SNAP=$(sed -n 's/^PX_SNAPSHOT=//p' "$REPO_DIR/porphyx/snapshot.conf" | head -n 1)
[ -n "$SNAP" ] || { echo "ERROR: no PX_SNAPSHOT in porphyx/snapshot.conf" >&2; exit 1; }
sed -i "s|^Include *= */etc/pacman.d/mirrorlist|Server = https://archive.archlinux.org/repos/$SNAP/\$repo/os/\$arch|" "$W/profile/pacman.conf"
PX_MIRROR_PORT=8992 timeout 3600 python3 "$REPO_DIR/porphyx/porphyx-mirror" >/dev/null 2>&1 &
sed -i "s|^Server = https://archive.archlinux.org/repos/$SNAP/.*|Server = http://127.0.0.1:8992/repos/$SNAP/\$repo/os/\$arch\n&|" "$W/profile/pacman.conf"
[ "$(grep -c "^Server = https://archive.archlinux.org/repos/$SNAP/" "$W/profile/pacman.conf")" -ge 2 ] || { echo "ERROR: could not pin the ISO profile to the snapshot" >&2; exit 1; }
sed -i 's|^iso_name=.*|iso_name="Porphyx-Zephyrus-alpha"|; s|^iso_application=.*|iso_application="Porphyx-Zephyrus Live/Installer"|' "$W/profile/profiledef.sh"

A="$W/profile/airootfs/opt/porphyx"
mkdir -p "$A"
git -C "$REPO_DIR" archive --format=tar HEAD porphyx/porphyx porphyx/essential-packages.txt porphyx/repos.sh porphyx/snapshot.conf porphyx/porphyx-mirror porphyx/porphyx.gpg porphyx/accents.conf porphyx/allowed_signers | tar -x -C "$A" --strip-components=1
git -C "$REPO_DIR" rev-parse HEAD > "$A/porphyx-commit"
# PX_REPO_URL (test builds): the stage clones from this URL instead of GitHub, e.g. a local git daemon
[ -z "${PX_REPO_URL:-}" ] || printf '%s\n' "$PX_REPO_URL" > "$A/repo-url"
# KYU-ISO-CFG
python3 "$HERE/gen-config.py" "$HERE" "$A/archinstall.json"
cp -a "$HERE/overlay/." "$W/profile/"
# PX_AUTOTEST=1 (tools/vm-test.sh): keeps the unattended test and builds into out/test, which publish-iso never reads
if [ "${PX_AUTOTEST:-0}" = 1 ]; then OUT="$OUT/test"; mkdir -p "$OUT"; else rm "$A/porphyx-autotest"; fi
sed -i 's|^  \["/usr/local/bin/choose-mirror"\]="0:0:755"|&\n  ["/usr/local/bin/porphyx-install"]="0:0:755"|' "$W/profile/profiledef.sh"
# KYU-ISO-EXEC: installer y stage ejecutables en el live
sed -i 's|^file_permissions=(|&\n  ["/opt/porphyx/porphyx-installer"]="0:0:755"\n  ["/opt/porphyx/porphyx-stage"]="0:0:755"|' "$W/profile/profiledef.sh"


# KYU-ISO-NM: NetworkManager + nmtui en el live (en vez de iwd/networkd)
P="$W/profile"
grep -qx networkmanager "$P/packages.x86_64" || echo networkmanager >> "$P/packages.x86_64"
grep -qx fzf "$P/packages.x86_64" || echo fzf >> "$P/packages.x86_64"
S="$P/airootfs/etc/systemd/system"
rm -f "$S/multi-user.target.wants/iwd.service" \
      "$S/multi-user.target.wants/systemd-networkd.service" \
      "$S/network-online.target.wants/systemd-networkd-wait-online.service" \
      "$S"/sockets.target.wants/systemd-networkd*.socket
ln -sf /usr/lib/systemd/system/NetworkManager.service "$S/multi-user.target.wants/NetworkManager.service"
ln -sf /usr/lib/systemd/system/NetworkManager-dispatcher.service "$S/dbus-org.freedesktop.nm-dispatcher.service"
mkdir -p "$S/network-online.target.wants"
ln -sf /usr/lib/systemd/system/NetworkManager-wait-online.service "$S/network-online.target.wants/NetworkManager-wait-online.service"

# KYU-ISO-BRAND
bash "$HERE/brand.sh" "$W/profile" "$REPO_DIR"
# KYU-ISO-OFFLINE: PX_OFFLINE=1 ships the package repo inside the ISO (/opt/porphyx/repo); zstd because packages are already compressed
if [ "${PX_OFFLINE:-0}" = 1 ]; then
  bash "$REPO_DIR/tools/offline-repo.sh"
  cp -r "$HOME/.cache/porphyx-offline/repo" "$A/repo"
  # a depth 1 clone (like the online install): a git bundle of a shallow repo misses objects
  T=$(mktemp -d)
  git clone -q --depth 1 "file://$REPO_DIR" "$T/porphyx"
  git -C "$T/porphyx" checkout -q -B main
  git -C "$T/porphyx" for-each-ref --format='%(refname:short)' refs/heads | { grep -vx main || true; } | xargs -r git -C "$T/porphyx" branch -q -D
  git -C "$T/porphyx" remote set-head origin -d
  git -C "$T/porphyx" remote remove origin
  rm -rf "$T/porphyx/.git/logs"
  tar -C "$T" --owner=0 --group=0 -cf "$A/porphyx-repo.tar" porphyx
  rm -rf "$T"
  curl -fsSL https://dl.flathub.org/repo/flathub.flatpakrepo -o "$A/flathub.flatpakrepo"
  sed -i "s|^airootfs_image_tool_options=.*|airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '3' '-b' '1M')|; s|^iso_name=.*|iso_name=\"Porphyx-Zephyrus-alpha-offline\"|" "$W/profile/profiledef.sh"
  grep -q "^airootfs_image_tool_options=('-comp' 'zstd'" "$W/profile/profiledef.sh" || { echo "ERROR: could not set the offline image options" >&2; exit 1; }
fi
sudo mkarchiso -v -w "$W/work" -o "$OUT" "$W/profile"
/usr/bin/ls -lh "$OUT"
