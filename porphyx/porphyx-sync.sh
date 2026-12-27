#!/usr/bin/env bash
# porphyx-sync.sh - reaplica la config de usuario del repo a ~/.config (Noctalia, Umbriel, foot, Zed, mpv).
# No toca paquetes, sudo, /etc ni gsettings. Respalda con .bak.<ts> lo que cambia.
# Uso: porphyx sync [--check]   (--check solo muestra lo que cambiaria)
set -Eeuo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY=0
if [ "${1:-}" = "--check" ]; then DRY=1; fi
TS=$(date +%s)
BAKS=()
CHANGED=0
C="$REPO_DIR/config"
N="$HOME/.config/noctalia"
U="$HOME/.config/umbriel"

# color de enfasis: se recolorea una copia del repo antes de comparar
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
cp -rT "$C" "$W"; C="$W"
python3 "$REPO_DIR/porphyx/accent.py" "$C/noctalia/palettes" "$C/umbriel" "$C/foot"

render() { local t e; t=$(mktemp); cp "$1" "$t"; shift; for e in "$@"; do sed -i "$e" "$t"; done; echo "$t"; }

put_file() {
  local tmp="$1" dst="$2"
  if [ -e "$dst" ] && cmp -s "$tmp" "$dst"; then rm -f "$tmp"; return 0; fi
  CHANGED=$((CHANGED+1))
  if [ "$DRY" = 1 ]; then echo "  cambiaria: $dst"; rm -f "$tmp"; return 0; fi
  mkdir -p "$(dirname "$dst")"
  if [ -e "$dst" ]; then cp -a "$dst" "$dst.bak.$TS"; BAKS+=("$dst"); fi
  cp "$tmp" "$dst"; rm -f "$tmp"
  echo "  actualizado: $dst"
}

put_dir() {
  local src="$1" dst="$2" d
  [ -d "$src" ] || return 0
  if [ -d "$dst" ]; then
    d=$(diff -rq "$src" "$dst" 2>/dev/null | grep -v "^Only in $dst" || true)
    [ -n "$d" ] || return 0
  fi
  CHANGED=$((CHANGED+1))
  if [ "$DRY" = 1 ]; then echo "  cambiaria: $dst/"; return 0; fi
  if [ -e "$dst" ]; then cp -a "$dst" "$dst.bak.$TS"; BAKS+=("$dst"); fi
  mkdir -p "$dst"; cp -rT "$src" "$dst"
  echo "  actualizado: $dst/"
}

restore() {
  local f
  echo "ERROR: $1; restauro los respaldos" >&2
  for f in "${BAKS[@]}"; do
    if [ -d "$f.bak.$TS" ]; then cp -aT "$f.bak.$TS" "$f"; else cp -a "$f.bak.$TS" "$f"; fi
  done
  exit 1
}

echo "== Noctalia =="
put_dir "$C/noctalia/palettes" "$N/palettes"
put_dir "$C/noctalia/templates" "$N/templates"
put_file "$(render "$C/noctalia/noctalia-full-config.toml" "s|/home/kyu/|$HOME/|g")" "$N/noctalia-full-config.toml"
ZP=$(render "$C/noctalia/zz-porphyx.toml" "s|\"HOME/|\"$HOME/|g")
if grep -q '"HOME/' "$ZP"; then rm -f "$ZP"; echo "ERROR: placeholders sin reemplazar en zz-porphyx.toml" >&2; exit 1; fi
put_file "$ZP" "$N/zz-porphyx.toml"
put_file "$(render "$C/noctalia/zz-settings.toml" "s|/home/kyu/|$HOME/|g")" "$N/zz-settings.toml"

echo "== Umbriel =="
UT=$(render "$C/umbriel/config.toml")
if [ -e "$U/config.toml" ] && grep -Eq 'follows_mouse[[:space:]]*=[[:space:]]*"' "$U/config.toml"; then
  sed -i -E 's/^([[:space:]]*follows_mouse[[:space:]]*=[[:space:]]*)true/\1"always"/; s/^([[:space:]]*follows_mouse[[:space:]]*=[[:space:]]*)false/\1"off"/' "$UT"
fi
put_file "$UT" "$U/config.toml"
put_dir "$C/umbriel/effects" "$U/effects"

echo "== foot, Zed, mpv =="
put_dir "$C/foot" "$HOME/.config/foot"
put_dir "$C/fontconfig" "$HOME/.config/fontconfig"
[ "$DRY" = 1 ] || fc-cache -f >/dev/null 2>&1 || true
if command -v zeditor >/dev/null 2>&1; then put_dir "$C/zed" "$HOME/.config/zed"; fi
if command -v mpv >/dev/null 2>&1; then put_dir "$C/mpv" "$HOME/.config/mpv"; fi

if [ "$DRY" = 1 ]; then echo "check: $CHANGED cambio(s) pendiente(s)"; exit 0; fi
if [ "$CHANGED" -eq 0 ]; then echo "todo al dia"; exit 0; fi

if command -v umbriel >/dev/null 2>&1; then
  umbriel config validate >/dev/null 2>&1 || restore "umbriel config validate fallo"
fi
if command -v noctalia >/dev/null 2>&1; then
  noctalia config validate 2>&1 | grep -q "Config is valid" || restore "noctalia config validate fallo"
  if cur=$(noctalia msg color-scheme-get 2>/dev/null); then
    read -r src name <<< "$cur"
    if [ -n "${src:-}" ] && [ -n "${name:-}" ]; then noctalia msg color-scheme-set "$src" "$name" >/dev/null || true; fi
    noctalia msg templates-apply >/dev/null || true
  fi
fi
echo "sync listo: $CHANGED cambio(s); respaldos .bak.$TS"
