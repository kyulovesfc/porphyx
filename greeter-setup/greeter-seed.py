#!/usr/bin/env python3
# greeter-seed.py - apariencia inicial del greeter. Idempotente; repara la seccion duplicada.
# Uso: greeter-seed.py [dir_del_greeter] [usuario]
import json, os, re, shutil, sys, tomllib
from pathlib import Path

here = Path(__file__).resolve().parent
gs = Path(sys.argv[1] if len(sys.argv) > 1 else "/var/lib/noctalia-greeter")
gt, sync, wall = gs / "greeter.toml", gs / "sync.toml", gs / "wallpaper.png"
MARK = "# Porphyx: apariencia del greeter"
sys.dont_write_bytecode = True; sys.path.insert(0, str(here.parent / "porphyx")); import accent


def image(default):
    alt = here.parent / "config/accents" / accent.current() / default.name
    return alt if alt.is_file() else default


def parses(text):
    try:
        tomllib.loads(text)
        return True
    except tomllib.TOMLDecodeError:
        return False


def save(path, text):
    tomllib.loads(text)  # nunca se escribe un TOML invalido
    new = not path.exists()
    path.write_text(text)
    if new:
        path.chmod(0o644)
        if os.geteuid() == 0:
            shutil.chown(path, "greeter", "greeter")


if not wall.exists():
    shutil.copyfile(image(here.parent / "config/wallpapers/Porphyx_WPP.png"), wall)
    wall.chmod(0o644)

text = gt.read_text() if gt.exists() else ""
fixed = text
if not parses(fixed) and MARK in fixed:
    fixed = fixed[:fixed.index(MARK)]
app = tomllib.loads(fixed).get("appearance")
if app is None or "wallpaper" not in app:
    frag = (here / "greeter-appearance.toml").read_text()
    if app is not None:
        frag = frag[frag.index("\n[appearance.wallpaper]"):]
    fixed = fixed.rstrip("\n") + "\n\n" + frag
if "clock" not in tomllib.loads(fixed):
    fixed = fixed.rstrip("\n") + '\n\n[clock]\ntime_format = "{:%-I:%M:%S %p}"\ndate_format = "{:%d/%m/%Y}"\n'
if fixed != text:
    save(gt, fixed)
    print("greeter: greeter.toml actualizado")

text = sync.read_text() if sync.exists() else ""
app = tomllib.loads(text).get("appearance", {})
if "palette" not in app and app.get("scheme", "Noctalia") == "Noctalia":
    import sys; sys.dont_write_bytecode = True; sys.path.insert(0, str(here.parent / "porphyx")); import accent
    p = json.loads(accent.recolor((here.parent / "config/noctalia/palettes/Porphyx.json").read_text(), accent.current()))["dark"]
    p["surface_variant"], p["outline"] = p["surface_container"], p["outline_variant"]
    keys = ("primary on_primary secondary on_secondary tertiary on_tertiary error on_error surface on_surface "
            "surface_variant on_surface_variant outline shadow hover on_hover").split()
    head = 'scheme = "Synced"\n' + ("" if "theme_mode" in app else 'theme_mode = "dark"\n')
    text = re.sub(r"(?m)^\s*scheme\s*=.*\n?", "", text)
    if re.search(r"(?m)^\[appearance\]", text):
        text = re.sub(r"(?m)^\[appearance\][^\n]*\n?", lambda m: "[appearance]\n" + head, text, count=1)
    else:
        text += "\n[appearance]\n" + head
    text = text.rstrip("\n") + "\n\n[appearance.palette]\n" + "".join(f'{k} = "{p[k]}"\n' for k in keys)
    save(sync, text)
    print("greeter: paleta Porphyx escrita en sync.toml")

# fuente del greeter
text = sync.read_text() if sync.exists() else ""
if "font_family" not in tomllib.loads(text).get("appearance", {}):
    line = 'font_family = "OpenDyslexic Nerd Font"\n'
    new, n = re.subn(r"(?m)^\[appearance\][ \t]*\n", lambda m: m[0] + line, text, count=1)
    save(sync, new if n else text + "\n[appearance]\n" + line)
    print("greeter: fuente OpenDyslexic")

# foto de perfil: el greeter la lee de AccountsService; despues la actualiza Noctalia al cambiarla
user = sys.argv[2] if len(sys.argv) > 2 else ""
if user and user != "root":
    acc = Path(os.environ.get("PX_ACCOUNTS", "/var/lib/AccountsService"))
    icon, conf = acc / "icons" / user, acc / "users" / user
    text = conf.read_text() if conf.exists() else "[User]\nSystemAccount=false\n"
    current = re.search(r"(?m)^Icon=(.+)$", text)
    if not (current and Path(current[1]).is_file()):
        icon.parent.mkdir(parents=True, exist_ok=True)
        conf.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(image(here / "avatar.png"), icon)
        icon.chmod(0o644)
        text = re.sub(r"(?m)^Icon=.*\n?", "", text)
        conf.write_text(re.sub(r"(?m)^\[User\]\n?", lambda m: f"[User]\nIcon={icon}\n", text, count=1))
        print("greeter: foto de perfil registrada para " + user)
