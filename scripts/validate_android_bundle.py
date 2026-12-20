"""Confere os recursos realmente empacotados pelo Gradle no módulo base."""
import re
import sys
from pathlib import Path
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]


def inventory():
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    catalog = (ROOT / "core/configs/GameCatalog.gd").read_text(encoding="utf-8")
    main = re.search(r'^run/main_scene="res://([^"]+)"', project, re.M)
    games = re.findall(r'"res://(games/[^"]+\.tscn)"', catalog)
    translations = re.findall(r'"res://([^"]+\.translation)"', project)
    if not main or not games or not translations:
        raise ValueError("Não foi possível identificar a cena inicial, o catálogo ou os idiomas.")
    return [main[1], *games], translations


def check(archive, scenes, translations):
    files = {info.filename for info in archive.infolist() if info.file_size}
    assets = "base/assets/"
    extension = "casino_native/casino.gdextension"
    registry = assets + ".godot/extension_list.cfg"
    required = {assets + "project.binary", assets + extension, registry}
    required.update(assets + path for path in translations)
    for abi in ("arm64-v8a", "armeabi-v7a"):
        for library in ("libgodot_android.so", "libplaytable_casino.so"):
            required.add(f"base/lib/{abi}/{library}")
    errors = [f"Ausente ou vazio: {path}" for path in sorted(required - files)]
    if registry in files and "res://" + extension not in archive.read(registry).decode().splitlines():
        errors.append(f"Extensão não registrada: {extension}")
    for scene in scenes:
        # O Godot pode converter .tscn em .scn. Um .remap sem destino
        # também aparece na listagem, mas o jogo falha quando é aberto.
        path = assets + scene
        remap = path + ".remap"
        if remap in files:
            target = re.search(r'^path="res://([^"]+)"', archive.read(remap).decode(), re.M)
            if not target or assets + target[1] not in files:
                errors.append(f"Cena sem destino válido: {scene}")
        elif path not in files:
            errors.append(f"Cena ausente: {scene}")
    return errors


if __name__ == "__main__":
    scenes, translations = inventory()
    with ZipFile(sys.argv[1]) as archive:
        errors = check(archive, scenes, translations)
    if errors:
        sys.exit("\n".join(errors))
    print(f"AAB verificado: {len(scenes)} cenas, {len(translations)} traduções e extensão nas duas ABIs.")
