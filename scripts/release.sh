#!/usr/bin/env bash
# Publica una versión nueva: actualiza los números de versión, crea el tag y lo
# sube. GitHub Actions compila el APK y lo publica; la app se actualiza sola.
#
#   scripts/release.sh 0.2.0
set -euo pipefail
cd "$(dirname "$0")/.."

V="${1:?Uso: scripts/release.sh X.Y.Z}"
if ! [[ "$V" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  echo "Versión inválida: '$V' (formato X.Y.Z)"; exit 1
fi
MAJ=${BASH_REMATCH[1]}; MIN=${BASH_REMATCH[2]}; PAT=${BASH_REMATCH[3]}
(( MIN <= 99 && PAT <= 99 )) || { echo "minor y patch tienen que ser <= 99"; exit 1; }
CODE=$((MAJ * 10000 + MIN * 100 + PAT))

[ "$(git branch --show-current)" = "main" ] || { echo "Hacé los releases desde main"; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "Tenés cambios sin commitear"; exit 1; }
git fetch -q --tags origin
if git rev-parse -q --verify "refs/tags/v$V" >/dev/null; then echo "El tag v$V ya existe"; exit 1; fi
LAST=$(git tag -l 'v*.*.*' --sort=-v:refname | head -1)
if [ -n "$LAST" ] && [ "$(printf '%s\n%s\n' "${LAST#v}" "$V" | sort -V | tail -1)" != "$V" ]; then
  echo "v$V no es mayor que la última versión ($LAST)"; exit 1
fi

sed -i "s/^version: .*/version: $V+$CODE/" app/pubspec.yaml
sed -i "s/^__version__ = .*/__version__ = \"$V\"/" server/nexo_server/__init__.py
git add app/pubspec.yaml server/nexo_server/__init__.py
git diff --cached --quiet || git commit -q -m "Versión $V"   # 1ª versión: puede no haber cambios
git tag -a "v$V" -m "Nexo $V"
git push -q origin main "v$V"

echo "✔ v$V publicada. Seguí la compilación en: https://github.com/rigili27/nexo/actions"
