#!/usr/bin/env python3
"""Importa o ícone Android do pacote original sem alterar a arte de origem."""
from pathlib import Path
from zipfile import ZipFile
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "dodge_infinite_walls_adaptive_icons_jogo.zip"
DEST = ROOT / "godot" / "assets"
DEST.mkdir(parents=True, exist_ok=True)

if not SOURCE.is_file():
    print(f"ERRO: pacote original não encontrado: {SOURCE}", file=sys.stderr)
    sys.exit(2)

with ZipFile(SOURCE) as archive:
    names = set(archive.namelist())
    required = "play_store_512.png"
    if required not in names:
        print(f"ERRO: {required} ausente do pacote original.", file=sys.stderr)
        sys.exit(3)
    (DEST / "dodge_icon_original.png").write_bytes(archive.read(required))
    # Mantém os recursos adaptive Android originais para inspeção e futura integração.
    for name in names:
        if name.startswith("res/mipmap-") or name in {
            "res/drawable/ic_launcher_background.xml",
            "res/mipmap-anydpi-v26/ic_launcher.xml",
            "res/mipmap-anydpi-v26/ic_launcher_round.xml",
        }:
            target = DEST / "android_original" / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(archive.read(name))
    if "LEIA-ME.txt" in names:
        (DEST / "LEIA-ME-icon-pack.txt").write_bytes(archive.read("LEIA-ME.txt"))

print("Ícone original e recursos Android extraídos. A arte de origem foi preservada sem alterações.")
