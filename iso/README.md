# iso/

ISO de Arch (archiso) con el instalador TUI `porphyx-install` (`opt/porphyx/porphyx-installer`, whiptail con la paleta de Porphyx).
archinstall solo actua como motor (`--silent`) para la base; despues `porphyx-stage` corre `porphyx setup` dentro del sistema
instalado: escritorios (Umbriel/Labwc + Noctalia, GNOME, KDE), apps y noctalia-greeter. Requiere internet y UEFI.

| Archivo | Que es |
|---|---|
| `target-packages.txt` | Paquetes oficiales de la base instalada |
| `gen-config.py` | Genera la base de archinstall.json (hostname porphyx, teclado latam) |
| `check-packages.sh` | Verifica que target-packages.txt resuelva en Arch puro |
| `build-iso.sh` | Arma la ISO en `out/` |
| `overlay/opt/porphyx/` | porphyx-installer, porphyx-network (Wi-Fi/cable), porphyx-stage, plugin.py de archinstall, gpu-config.py |
| `overlay/` (resto) | Launcher porphyx-install, motd, issue, os-release, tema de consola |

Los menus de apps y escritorios (`select-apps.sh`, `select-desktop.sh`, `categories.conf`, `desktops.conf`) se archivan desde `porphyx/` al armar la ISO.
