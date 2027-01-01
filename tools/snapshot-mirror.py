"""Publishes on SourceForge the Arch packages Porphyx ships for the date in porphyx/snapshot.conf.

Use: bash tools/offline-repo.sh && python3 tools/snapshot-mirror.py
SourceForge does not accept ':' in file names, so epochs are stored with '=' instead.
"""
import hashlib, os, pathlib, shutil, subprocess, sys, tarfile, time, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
HOME = pathlib.Path.home()
ARCHIVE = os.environ.get("PX_ARCHIVE", "https://archive.archlinux.org")
FAST = os.environ.get("PX_FAST_MIRROR", "https://fastly.mirror.pkgbuild.com")
PORPHYX = os.environ.get("PX_PORPHYX_URL", "https://porphyx.gitlab.io/porphyx/x86_64")
PUBLIC = "https://downloads.sourceforge.net/project/porphyx"
SRC = pathlib.Path(os.environ.get("PX_OFFLINE_REPO", HOME / ".cache/porphyx-offline/repo"))
STAGE = pathlib.Path(os.environ.get("PX_STAGE", HOME / ".cache/porphyx-mirror-stage"))


def die(msg):
    sys.exit("ERROR: " + msg)


def fetch(urls, dest):
    for url in urls:
        try:
            with urllib.request.urlopen(url, timeout=120) as r, open(str(dest) + ".part", "wb") as f:
                shutil.copyfileobj(r, f)
            os.replace(str(dest) + ".part", dest)
            return True
        except OSError:
            pass
    return False


def entries(db):
    out = {}
    with tarfile.open(db) as t:
        for m in t:
            if m.name.endswith("/desc"):
                lines = t.extractfile(m).read().decode().split("\n")
                out[lines[lines.index("%FILENAME%") + 1]] = lines[lines.index("%SHA256SUM%") + 1]
    return out


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def stage(snap):
    shutil.rmtree(STAGE, ignore_errors=True)
    STAGE.mkdir(parents=True)
    if fetch([PORPHYX + "/porphyx.db"], STAGE / "porphyx.db") is False:
        die("could not download porphyx.db")
    own = entries(STAGE / "porphyx.db")
    (STAGE / "porphyx.db").unlink()
    dirs, dbs = {}, {}
    for repo in ("core", "extra", "multilib"):
        dirs[repo] = STAGE / "tree/arch" / snap / repo / "os/x86_64"
        dirs[repo].mkdir(parents=True)
        db = dirs[repo] / (repo + ".db")
        if fetch([f"{ARCHIVE}/repos/{snap}/{repo}/os/x86_64/{repo}.db"], db) is False:
            die(f"could not download {repo}.db of {snap}")
        dbs[repo] = entries(db)
    files = sorted(p for p in SRC.glob("*.pkg.tar.*") if p.suffix in (".zst", ".xz"))
    count, unknown = 0, []
    for p in files:
        if p.name in own:
            continue
        repo = next((r for r in dbs if p.name in dbs[r]), None)
        if repo is None:
            unknown.append(p.name)
            continue
        if sha256(p) not in (dbs[repo][p.name],):
            die("checksum does not match the snapshot: " + p.name)
        target = dirs[repo] / p.name.replace(":", "=")
        target.symlink_to(p.resolve())
        sig = pathlib.Path(str(target) + ".sig")
        tail = f"{repo}/os/x86_64/{p.name}.sig"
        if fetch([f"{FAST}/{tail}", f"{ARCHIVE}/repos/{snap}/{tail}"], sig) is False:
            die("no signature for " + p.name)
        count += 1
        if count % 100 == 0:
            print(f"  {count} paquetes preparados", flush=True)
    if unknown:
        die(f"{len(unknown)} packages are not in {snap}; run bash tools/offline-repo.sh first: " + " ".join(unknown[:5]))
    if count == 0:
        die(f"no packages in {SRC}; run bash tools/offline-repo.sh first")
    size = sum(p.stat().st_size for p in (STAGE / "tree").rglob("*") if p.is_file())
    print(f"fecha {snap}: {count} paquetes, {size / 1e9:.2f} GB", flush=True)
    return dirs


def upload():
    user = os.environ.get("SF_USER") or subprocess.run(
        ["git", "-C", str(ROOT), "config", "--get", "porphyx.sfuser"], capture_output=True, text=True).stdout.strip()
    if not user:
        die("missing user: git config porphyx.sfuser YOUR_USER")
    key = os.environ.get("SF_KEY", str(HOME / ".ssh/porphyx_sf"))
    base = ["rsync", "-rtL", "--chmod=D755,F644", "--partial", "--info=progress2", "-e", f"ssh -i {key}"]
    dest = f"{user}@frs.sourceforge.net:/home/frs/project/porphyx/"
    # packages first, databases last: a published database means the date is complete
    for extra in (["--exclude=*.db"], []):
        for attempt in (1, 2, 3, 4, 5):
            if subprocess.run(base + extra + [f"{STAGE}/tree/", dest]).returncode == 0:
                break
            if attempt == 5:
                die("upload failed; run this again, it continues where it stopped")
            print("fallo la subida; reintento en 60 s", flush=True)
            time.sleep(60)


def verify(snap, dirs):
    names = [p for d in dirs.values() for p in d.iterdir() if p.name.endswith((".zst", ".xz"))]
    sample = [dirs["core"] / "core.db", next((p for p in names if "=" in p.name), names[0])]
    for p in sample:
        url = f"{PUBLIC}/{p.relative_to(STAGE / 'tree').as_posix()}"
        got = STAGE / "check"
        for attempt in range(15):
            if fetch([url], got) and sha256(got) == sha256(p):
                print("verificado: " + url, flush=True)
                break
            print(f"esperando espejos ({attempt + 1}/15)", flush=True)
            time.sleep(60)
        else:
            die("not served yet: " + url)


def main():
    conf = (ROOT / "porphyx/snapshot.conf").read_text().split("\n")
    snap = next(line.split("=", 1)[1] for line in conf if line.startswith("PX_SNAPSHOT="))
    dirs = stage(snap)
    if os.environ.get("PX_NO_UPLOAD"):
        return
    upload()
    verify(snap, dirs)


main()
