# pages-publish.sh - publica en GitLab Pages el repo [porphyx] de un directorio (rama repo de porphyx/porphyx).
# Uso: bash tools/pages-publish.sh DIRECTORIO
set -Eeuo pipefail
trap 'echo "ERROR: linea $LINENO: $BASH_COMMAND" >&2' ERR
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$(cd "${1:?uso: pages-publish.sh DIRECTORIO}" && pwd)"
R="${PX_PAGES_WORK:-$HOME/.cache/porphyx-gitlab}"
K="$HOME/.ssh/id_ed25519_gitlab"
for t in git git-lfs bsdtar; do command -v "$t" >/dev/null || { echo "ERROR: falta $t" >&2; exit 1; }; done
if [ -f "$K" ]; then
  eval "$(ssh-agent -s)" >/dev/null
  trap 'ssh-agent -k >/dev/null' EXIT
  ssh-add -q "$K"
fi
[ -d "$R/.git" ] || GIT_LFS_SKIP_SMUDGE=1 git clone -q -b repo git@gitlab.com:porphyx/porphyx.git "$R"
mapfile -t LISTED < <(bsdtar -xOf "$SRC/porphyx.db" '*/desc' | awk '$0 == "%FILENAME%" { getline; print }')
[ "${#LISTED[@]}" -gt 0 ] || { echo "ERROR: la base no lista paquetes" >&2; exit 1; }
cd "$R"
git fetch -q origin repo
git reset -q origin/repo
git lfs install --local >/dev/null
git config user.name "$(git -C "$HERE" config user.name)"
git config user.email "$(git -C "$HERE" config user.email)"
git config commit.gpgsign false
rm -rf public/x86_64
mkdir -p public/x86_64
cp -L "$SRC"/porphyx.db "$SRC"/porphyx.db.sig "$SRC"/porphyx.files "$SRC"/porphyx.files.sig public/x86_64/
for f in "${LISTED[@]}"; do cp -L "$SRC/$f" "$SRC/$f.sig" public/x86_64/; done
git add -A
if git diff --cached --quiet; then
  echo "Pages: sin cambios (${#LISTED[@]} paquetes)"
else
  git commit -qm "repo: publicar paquetes"
  git push -q origin HEAD:repo
  echo "Pages: ${#LISTED[@]} paquetes enviados; el despliegue tarda un par de minutos"
fi
