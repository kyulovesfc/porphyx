# Branding de la ISO sobre el perfil ya copiado. Uso: brand.sh <perfil> <repo>
set -Eeuo pipefail
P="$1"
SRC="$2"
sed -i 's/Arch Linux install medium/Porphyx-Zephyrus installer/g' "$P"/efiboot/loader/entries/*.conf "$P/grub/grub.cfg" "$P/grub/loopback.cfg" "$P"/syslinux/*.cfg
sed -i 's/^MENU TITLE Arch Linux/MENU TITLE Porphyx Linux/' "$P/syslinux/archiso_head.cfg"
sed -i 's/#9033ccff/#90d64ffd/; /MENU COLOR border/ s/#40ffffff/#60d64ffd/; /MENU COLOR sel/ s/#20ffffff/#a09900cc/' "$P/syslinux/archiso_head.cfg"
sed -i 's|^iso_publisher=.*|iso_publisher="Porphyx Linux <https://github.com/kyulovesfc/porphyx>"|' "$P/profiledef.sh"
sed -i 's|^iso_label=.*|iso_label="PORPHYX_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"|' "$P/profiledef.sh"
grep -q '^iso_label="PORPHYX_' "$P/profiledef.sh" || { echo "ERROR: no pude fijar iso_label" >&2; exit 1; }
grep -qx fastfetch "$P/packages.x86_64" || printf '\nfastfetch\n' >> "$P/packages.x86_64"
# KYU-SPLASH-BLACK: splash BIOS negro puro y minimalista (PNG 640x480 en escala de grises, sin dependencias)
python3 - "$P/syslinux/splash.png" <<'PYEOF'
import struct, zlib, sys
w, h = 640, 480
def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
raw = b"".join(b"\x00" + b"\x00" * w for _ in range(h))
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
open(sys.argv[1], "wb").write(png)
PYEOF
echo "branding aplicado"

# KYU-BUILD-MIRRORS: el build usa mirrors rapidos (el primero del mirrorlist del host puede ser lento)
perl -pi -e 's|^Include = /etc/pacman\.d/mirrorlist$|Server = https://fastly.mirror.pkgbuild.com/\$repo/os/\$arch\nServer = https://geo.mirror.pkgbuild.com/\$repo/os/\$arch|' "$P/pacman.conf"
