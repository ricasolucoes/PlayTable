#!/usr/bin/env bash
# Roda só os testes pedidos, na mesma fila das capturas, sem recompilar o Rust.
# A suíte inteira continua sendo `tests/run_gut.sh`.
#
# Uso: tools/test_only.sh test_ludo [test_rules ...]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATUS=0
for name in "$@"; do
	OUT="$("$ROOT/tools/one_godot.sh" "$name" -- --headless --path "$ROOT" -s addons/gut/gut_cmdln.gd "-gselect=$name" 2>&1)" || STATUS=1
	grep -q "Ignoring script" <<< "$OUT" && STATUS=1
	echo "== $name"
	grep -E "SCRIPT ERROR|Parse Error|Ignoring script|\[Failed\]|^ *(Tests|Passing Tests|Failing Tests|Asserts|Risky)" <<< "$OUT" | head -60 || true
	grep -B1 -A3 "\[Failed\]" <<< "$OUT" | head -80 || true
done
exit "$STATUS"
