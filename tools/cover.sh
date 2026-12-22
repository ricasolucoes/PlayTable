#!/usr/bin/env bash
# Refaz a capa de um ou mais jogos. Com COVER_OUT=<pasta>, grava só uma prova.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$ROOT/tools/one_godot.sh" cover -- --path "$ROOT" --script tools/render_cover.gd -- "$@"
