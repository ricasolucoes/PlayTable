#!/usr/bin/env bash
# Roda o Godot do projeto numa fila: até três processos por vez, perfil descartável.
#
# Uso: tools/one_godot.sh <rótulo> -- <argumentos do godot>
#
# Há três vagas. Cada trava é um diretório com o PID do dono; dono morto
# libera a vez.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LABEL="$1"; shift; [[ "${1:-}" == "--" ]] && shift
BASE="${TMPDIR:-/tmp}/playtable-godot.lock"
LOCK=""
while [[ -z "$LOCK" ]]; do
	for slot in "$BASE" "$BASE.2" "$BASE.3"; do
		if mkdir "$slot" 2>/dev/null; then
			LOCK="$slot"
			break
		fi
		OWNER="$(cat "$slot/pid" 2>/dev/null || true)"
		if [[ -n "$OWNER" ]] && ! kill -0 "$OWNER" 2>/dev/null; then
			rm -f "$slot/pid" "$slot/label"
			rmdir "$slot" 2>/dev/null || true
		fi
	done
	[[ -n "$LOCK" ]] || sleep 1
done
echo "$$" > "$LOCK/pid"; echo "$LABEL" > "$LOCK/label"
PROFILE="$(mktemp -d)"
cleanup() { rm -rf "$PROFILE"; rm -f "$LOCK/pid" "$LOCK/label"; rmdir "$LOCK" 2>/dev/null || true; }
trap cleanup EXIT
GODOT="$("$ROOT/scripts/godot_bin.sh")"
export HOME="$PROFILE" CFFIXED_USER_HOME="$PROFILE" XDG_DATA_HOME="$PROFILE/data"
unset PLAYTABLE_CASINO_URL PLAYTABLE_TOKEN PLAYTABLE_DEVICE_KEY
"$GODOT" "$@"
