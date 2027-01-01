#!/usr/bin/env python3
"""Extrai e prepara os ícones Android preservando a arte original."""
from pathlib import Path
from zipfile import ZipFile
from io import BytesIO
import re
import sys

from PIL import Image, ImageEnhance, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "dodge_infinite_walls_adaptive_icons_jogo.zip"
DEST = ROOT / "godot" / "assets"
DEST.mkdir(parents=True, exist_ok=True)

if not SOURCE.is_file():
    print(f"ERRO: pacote original não encontrado: {SOURCE}", file=sys.stderr)
    sys.exit(2)

def read_image(archive: ZipFile, path: str) -> Image.Image:
    return Image.open(BytesIO(archive.read(path))).convert("RGBA")

def fit_inside(image: Image.Image, size: int) -> Image.Image:
    image = image.copy()
    image.thumbnail((size, size), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(image, ((size - image.width) // 2, (size - image.height) // 2))
    return canvas

with ZipFile(SOURCE) as archive:
    names = set(archive.namelist())
    main_name = "play_store_512.png"
    if main_name not in names:
        raise SystemExit(f"ERRO: {main_name} ausente no pacote.")

    original = read_image(archive, main_name)
    original.save(DEST / "dodge_icon_original.png")

    # Atualização cosmética conservadora: nitidez, contraste e cor levemente reforçados.
    # O desenho e a composição originais permanecem intactos.
    modern = ImageEnhance.Color(original).enhance(1.06)
    modern = ImageEnhance.Contrast(modern).enhance(1.045)
    modern = ImageEnhance.Sharpness(modern).enhance(1.18)
    modern = fit_inside(modern, 512)
    modern.save(DEST / "dodge_icon_modern.png", optimize=True)

    foreground_path = "res/mipmap-xxxhdpi/ic_launcher_foreground.png"
    foreground = read_image(archive, foreground_path) if foreground_path in names else original
    foreground = fit_inside(foreground, 432)
    foreground.save(DEST / "dodge_icon_foreground.png", optimize=True)

    bg_path = "res/drawable/ic_launcher_background.xml"
    bg_text = archive.read(bg_path).decode("utf-8", errors="replace") if bg_path in names else ""
    hex_colors = re.findall(r"#[0-9A-Fa-f]{6}", bg_text)
    base = tuple(bytes.fromhex(hex_colors[0].lstrip("#"))) + (255,) if hex_colors else (10, 18, 30, 255)
    bg = Image.new("RGBA", (432, 432), base)
    overlay = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    draw.rounded_rectangle((7, 7, 425, 425), radius=92, outline=(255, 255, 255, 24), width=5)
    bg = Image.alpha_composite(bg, overlay)
    bg.save(DEST / "dodge_icon_background.png", optimize=True)

    alpha = foreground.getchannel("A")
    mono = Image.new("RGBA", foreground.size, (255, 255, 255, 0))
    mono.putalpha(alpha)
    mono.save(DEST / "dodge_icon_monochrome.png", optimize=True)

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

print("Ícones original, modernizado e adaptive gerados; arquivos de referência preservados.")
