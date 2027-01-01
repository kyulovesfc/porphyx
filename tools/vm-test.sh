# tools/vm-test.sh - builds the ISO, installs it unattended in its own VM and checks the first boot.
# Use: bash tools/vm-test.sh          (PX_EAC=0 leaves out the EAC kernel, PX_ISO=file skips the build, PX_HEADLESS=1 hides the window, PX_SHOW=1 boots the installed disk afterwards)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
die() { echo "ERROR: $*" >&2; exit 2; }
CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd
VARS=/usr/share/edk2/x64/OVMF_VARS.4m.fd
command -v qemu-system-x86_64 >/dev/null || die "falta qemu"
[ -w /dev/kvm ] || die "sin acceso a /dev/kvm"
[ -r "$CODE" ] && [ -r "$VARS" ] || die "falta edk2-ovmf"

ISO="${PX_ISO:-}"
if [ -z "$ISO" ]; then
  [ -z "$(git status --porcelain)" ] || die "hay cambios sin commit"
  git fetch -q origin dev
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/dev)" ] || die "HEAD no coincide con origin/dev (falta push o pull)"
  PX_AUTOTEST=1 bash iso/build-iso.sh
  ISO=$(command ls -t iso/out/test/Porphyx-*.iso | head -n 1)
fi
[ -r "$ISO" ] || die "no existe la ISO: $ISO"

D="${PX_TEST_DIR:-$HOME/.cache/porphyx-vmtest}"
mkdir -p "$D"
rm -f "$D/disk.qcow2" "$D/vars.fd" "$D/install.log" "$D/boot.log"
qemu-img create -q -f qcow2 "$D/disk.qcow2" 50G
cp "$VARS" "$D/vars.fd"
printf '%s\n' accent=mono lang=es_MX keymap=latam timezone=America/Mexico_City user=prueba password=porphyx "eac=${PX_EAC:-1}" > "$D/answers"
DISPLAY_OPT=gtk; [ -z "${PX_HEADLESS:-}" ] || DISPLAY_OPT=none

# PX_NET=0: the VM has no network card (offline ISO)
NIC="user,model=virtio-net-pci"; [ "${PX_NET:-1}" = 1 ] || NIC=none
vm() { # <log> <time limit> [extra qemu args]
  local log="$1" limit="$2"; shift 2
  timeout "$limit" qemu-system-x86_64 -name porphyx-vmtest -enable-kvm -machine q35 -cpu host -smp 4 -m 8G \
    -drive "if=pflash,format=raw,readonly=on,file=$CODE" -drive "if=pflash,format=raw,file=$D/vars.fd" \
    -drive "if=none,id=hd,format=qcow2,file=$D/disk.qcow2" -device virtio-blk-pci,drive=hd,bootindex=2 \
    -nic "$NIC" -device virtio-vga -display "$DISPLAY_OPT" \
    -device virtio-serial-pci -chardev "file,id=px,path=$log" -device virtserialport,chardev=px,name=px.result \
    "$@"
}
fail() { echo; [ -s "$1" ] && tail -n 40 "$1"; echo "FALLÓ ($2). Log: $1"; exit 1; }

SECONDS=0
echo "== 1/2 instalando (no toques la ventana)"
vm "$D/install.log" 3600 -no-reboot -fw_cfg "name=opt/porphyx/answers,file=$D/answers" \
  -drive "if=none,id=cd,media=cdrom,readonly=on,file=$ISO" -device ide-cd,drive=cd,bootindex=1 || fail "$D/install.log" "la instalación no terminó"
grep -q '^PX INSTALL=ok' "$D/install.log" || fail "$D/install.log" "instalación"
echo "== 2/2 arranques: normal, kernel actualizado y kernel roto (verás panics, es a propósito)"
vm "$D/boot.log" 1500 || fail "$D/boot.log" "el primer arranque no terminó"
grep -q '^PX RESULT=ok' "$D/boot.log" || fail "$D/boot.log" "primer arranque"
grep -E '^(==|AVISO|WARNING|doctor:)' "$D/boot.log" || true
echo "PASÓ en $((SECONDS / 60)) min. Logs: $D"
[ -z "${PX_SHOW:-}" ] || { echo "== revisa la VM (prueba / porphyx) y apagala"; vm "$D/show.log" 86400 || true; }
