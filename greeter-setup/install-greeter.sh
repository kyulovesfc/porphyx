#!/bin/bash
# install-greeter.sh
# Instala y configura noctalia-greeter + greetd como reemplazo de SDDM.
# Requiere noctalia >= 5.0.0-beta.8 (incluye el fix de timeout DNS del
# widget del clima que causaba "greeter exited without creating a session").
set -e

echo "Verificando dependencias..."
pacman -Qi greetd >/dev/null 2>&1 || sudo pacman -S --needed --noconfirm greetd
pacman -Qi noctalia-greeter >/dev/null 2>&1 || sudo pacman -S --needed --noconfirm noctalia-greeter

echo "Copiando config de greetd..."
sudo install -Dm644 "$(dirname "$0")/config.toml" /etc/greetd/config.toml

echo "Corriendo setup del sistema para noctalia-greeter..."
sudo /usr/share/noctalia-greeter/setup_greeter_system.sh

echo "Apariencia del greeter (sin logo, fondo con blur)..."
GT=/var/lib/noctalia-greeter/greeter.toml
FR="$(dirname "$0")/greeter-appearance.toml"
if [ ! -f "$GT" ]; then
  sudo install -Dm644 "$FR" "$GT"
elif ! grep -qE '^\[appearance\.wallpaper\]' "$GT"; then
  { echo; cat "$FR"; } | sudo tee -a "$GT" >/dev/null
fi

echo "Keyring: desbloqueo con la contrasena de login (PAM de greetd)..."
if ! grep -q pam_gnome_keyring /etc/pam.d/greetd; then
  sudo cp -a /etc/pam.d/greetd /etc/pam.d/greetd.bak
  printf 'auth       optional     pam_gnome_keyring.so\nsession    optional     pam_gnome_keyring.so auto_start\n' | sudo tee -a /etc/pam.d/greetd >/dev/null
fi

echo "Deshabilitando SDDM, habilitando greetd..."
sudo systemctl disable --now sddm.service 2>/dev/null || true
sudo systemctl enable greetd.service

echo "Listo. Reinicia para probar."
echo "Rollback si falla: sudo systemctl disable --now greetd && sudo systemctl enable --now sddm"
