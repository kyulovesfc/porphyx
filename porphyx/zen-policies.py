#!/usr/bin/env python3
"""Instala las extensiones de Zen por politica. Se corre como root."""
import json, os, subprocess
from pathlib import Path

repo = Path(__file__).resolve().parent.parent
dest = Path(os.environ.get("PX_POLICIES", "/etc/zen/policies/policies.json"))

base = dest
if not base.is_file():
    files = subprocess.run(["pacman", "-Qlq", "zen-browser-bin"], capture_output=True, text=True).stdout.split()
    base = next((Path(f) for f in files if f.endswith("/distribution/policies.json")), dest)
data = json.loads(base.read_text()) if base.is_file() else {}

ext = data.setdefault("policies", {}).setdefault("ExtensionSettings", {})
for line in (repo / "config/zen/extensions.txt").read_text().split("\n"):
    if line:
        ident, slug = line.split()
        ext[ident] = {"installation_mode": "normal_installed",
                      "default_area": "menupanel",
                      "install_url": f"https://addons.mozilla.org/firefox/downloads/latest/{slug}/latest.xpi"}
dest.parent.mkdir(parents=True, exist_ok=True)
dest.write_text(json.dumps(data, indent=2) + "\n")
dest.chmod(0o644)
