"""Apply the Android pointer adapter to the generated Godot template."""
from pathlib import Path
import sys

root = Path(sys.argv[1]) / "src/main/java"
app = root / "com/godot/game/GodotApp.java"
source = Path(__file__).with_name("PointerActivity.java")
target = root / "org/playtable/input/PointerActivity.java"
before = "class GodotApp extends GodotActivity {"
after = "class GodotApp extends org.playtable.input.PointerActivity {"
code = app.read_text()
if code.count(before) + code.count(after) != 1:
    sys.exit("Template GodotApp incompatível com o adaptador de toque")
if sys.argv[2] == "--check":
    if after not in code or not target.exists() or source.read_bytes() != target.read_bytes():
        sys.exit("Adaptador de toque Android ausente ou desatualizado")
else:
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists() or target.read_bytes() != source.read_bytes():
        target.write_bytes(source.read_bytes())
    if before in code:
        app.write_text(code.replace(before, after))
