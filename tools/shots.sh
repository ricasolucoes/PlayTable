#!/usr/bin/env bash
# Captura telas em lote, com perfil descartável, num só processo do Godot.
#
# Uso:
#   tools/shots.sh <pasta> <LxA> <quadros> <nome=res://cena.tscn[@passos]>...
#   tools/shots.sh /tmp/x 720x1280 60 damas=res://games/damas/CheckersGame.tscn
#
# Só uma captura roda por vez: duas janelas disputando a GPU saem mais lentas
# que uma depois da outra, e a máquina é dividida com outras sessões.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$ROOT/tools/one_godot.sh" "$(basename "$0")" -- --path "$ROOT" --script tools/shot_batch.gd -- "$@"
