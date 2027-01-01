#!/usr/bin/env bash
# Compila el spike Blood de loon-launch (`loon_launch.main`) con la toolchain
# Blood 0.0.30 fijada por `blood/workspace.blood` (toolchains en
# `$HOME/.blood/toolchains/`). Patrón mínimo tomado de PORT
# (`~/Proyectos/port/scripts/build-blood.sh`), sin la parte de --export-rt.
#
# Uso:  scripts/build-blood.sh [SALIDA]
#       SALIDA por defecto: dist/loon-launch-blood
#
# Se compila sobre una copia temporal de `blood/` para no dejar `.blood/` en el
# repo. clang se toma del sistema (o de `$BLOOD_CC` si está fijado).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-dist/loon-launch-blood}"
case "$OUT" in
  /*) ;;
  *) OUT="$ROOT/$OUT" ;;
esac

if [ -n "${BLOOD_CC:-}" ]; then
  resolved_cc="$(command -v "${BLOOD_CC}" 2>/dev/null || true)"
  if [ -z "$resolved_cc" ] || [ ! -x "$resolved_cc" ]; then
    echo "BLOOD_CC=${BLOOD_CC} no es un ejecutable válido" >&2
    exit 1
  fi
  BLOOD_CC="$resolved_cc"
else
  for cand in clang clang-20 clang-19 clang-21; do
    if command -v "$cand" >/dev/null 2>&1; then
      BLOOD_CC="$(command -v "$cand")"
      break
    fi
  done
  if [ -z "${BLOOD_CC:-}" ]; then
    echo "falta clang en PATH (o exporta BLOOD_CC=/ruta/a/clang)" >&2
    exit 1
  fi
fi

BLOOD_BIN="${BLOOD:-}"
if [ -z "$BLOOD_BIN" ]; then
  if [ -x "$HOME/.blood/toolchains/v0.0.30/blood" ]; then
    BLOOD_BIN="$HOME/.blood/toolchains/v0.0.30/blood"
  elif command -v blood >/dev/null 2>&1; then
    BLOOD_BIN="$(command -v blood)"
  else
    echo "blood 0.0.30 no encontrado; exporta BLOOD=/ruta/a/blood" >&2
    exit 1
  fi
fi
if [ ! -x "$BLOOD_BIN" ]; then
  echo "blood no encontrado (probé $BLOOD_BIN); exporta BLOOD=/ruta/a/blood" >&2
  exit 1
fi

WORK="$(mktemp -d)"
cp -a "$ROOT/blood" "$WORK/blood"
chmod -R u+w "$WORK/blood"

export HOME="${HOME:-$WORK}"
export BLOOD_TOOLCHAIN="${BLOOD_TOOLCHAIN:-0.0.30}"
export BLOOD_CC
mkdir -p "$(dirname "$OUT")"
TMP_OUT="$OUT.tmp.$$"
trap 'chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"; rm -f "$TMP_OUT"' EXIT
(
  cd "$WORK/blood"
  "$BLOOD_BIN" build loon_launch.main -o "$TMP_OUT"
)
mv -f "$TMP_OUT" "$OUT"
echo "==> $OUT"
