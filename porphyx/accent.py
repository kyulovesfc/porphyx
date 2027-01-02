#!/usr/bin/env python3
"""Cambia el morado base de Porphyx por el color de enfasis elegido. Uso: accent.py <archivo|carpeta>..."""
import json, os, re, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
BASE = ("8232a1", "9b47b7", "ad5fc6", "ac7acb", "372447")

def table():
    rows = (l.split() for l in (HERE / "accents.conf").read_text().splitlines())
    return {r[0]: r[1] for r in rows if len(r) > 1 and not r[0].startswith("#")}

def current():
    name = os.environ.get("PORPHYX_ACCENT")
    if not name:
        f = Path("/etc/porphyx/accent")
        name = f.read_text().strip() if f.is_file() else "violet"
    return name if name in table() else "violet"

def mix(a, b, t):
    return "".join(f"{round(int(a[i:i+2], 16) * (1 - t) + int(b[i:i+2], 16) * t):02x}" for i in (0, 2, 4))

def is_light(h):
    c = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] > 0.25

def shades(name):
    if name == "mono":
        return ("ffffff", "bfbfbf", "d9d9d9", "a8a8a8", "343434")
    a = table()[name]
    return (a, mix(a, "ffffff", 0.12), mix(a, "ffffff", 0.25), mix(a, "ffffff", 0.4), mix(a, "000000", 0.6))

def swap(text, new):
    vec = lambda h: "vec3(" + ", ".join(f"{int(h[i:i+2], 16) / 255:.3f}" for i in (0, 2, 4)) + ")"
    for lit, col in (("vec3(0.194, 0.075, 0.240)", mix(new[0], "000000", 0.62)),
                     ("vec3(0.510, 0.196, 0.631)", new[0]),
                     ("vec3(0.780, 0.638, 0.834)", mix(new[0], "ffffff", 0.55))):
        text = text.replace(lit, vec(col))
    m = dict(zip(BASE, new))
    return re.sub("|".join(BASE), lambda x: m[x.group(0).lower()], text, flags=re.I)

def recolor(text, name):
    if name == "violet":
        return text
    new = shades(name)
    try:
        p = json.loads(text)
        dark, light = p["dark"], p["light"]
    except (ValueError, KeyError, TypeError):
        return swap(text, new)
    pale = is_light(new[0])
    ldark = mix(new[0], "000000", 0.55) if pale else new[0]
    if name == "mono":
        ldark = "121212"
    d = json.loads(swap(json.dumps(dark), new))
    l = json.loads(swap(json.dumps(light), (ldark,) * 5))
    if pale:
        for k in ("on_primary", "on_secondary", "on_tertiary", "on_hover"):
            d[k] = "#000000"
        d["terminal"]["selection_fg"] = "#000000"
    if name == "red":  # error en ambar para no confundirlo con el enfasis rojo
        d["error"], d["on_error"] = "#ffb000", "#000000"
        l["error"], l["on_error"] = "#8a5a00", "#ffffff"
    p["dark"], p["light"] = d, l
    return json.dumps(p, indent=2) + "\n"

if __name__ == "__main__":
    name = current()
    for arg in sys.argv[1:]:
        root = Path(arg)
        for f in [root] if root.is_file() else sorted(root.rglob("*")):
            if not f.is_file() or ".bak." in str(f):
                continue
            try:
                old = f.read_text()
            except UnicodeDecodeError:
                continue
            out = recolor(old, name)
            if out != old:
                f.write_text(out)
