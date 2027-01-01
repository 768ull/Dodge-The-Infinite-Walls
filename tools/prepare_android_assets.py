#!/usr/bin/env python3
"""Preserva o ícone original e monta a variante moderna para Android."""
from pathlib import Path
from zipfile import ZipFile
from io import BytesIO
import sys

from PIL import Image, ImageEnhance, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "dodge_infinite_walls_adaptive_icons_jogo.zip"
DEST = ROOT / "godot" / "assets"
AI_SOURCE = DEST / "dodge_icon_ai_source.png"
DEST.mkdir(parents=True, exist_ok=True)

if not SOURCE.is_file():
    print(f"ERRO: pacote original não encontrado: {SOURCE}", file=sys.stderr)
    sys.exit(2)
if not AI_SOURCE.is_file():
    print(f"ERRO: arte modernizada não encontrada: {AI_SOURCE}", file=sys.stderr)
    sys.exit(3)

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
        raise SystemExit(f"ERRO: {main_name} ausente no pacote original.")

    # A arte antiga é preservada sem nenhuma alteração.
    original = read_image(archive, main_name)
    original.save(DEST / "dodge_icon_original.png")

    # A arte moderna mantém o rosto de pedra, sobrancelhas, olhos âmbar e dentes.
    ai_art = Image.open(AI_SOURCE).convert("RGBA")
    modern = fit_inside(ai_art, 512)
    modern = ImageEnhance.Sharpness(modern).enhance(1.08)
    modern.save(DEST / "dodge_icon_modern.png", optimize=True)

    # Foreground com margem transparente para respeitar a zona segura adaptativa.
    foreground = fit_inside(modern, 348)
    foreground_canvas = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    foreground_canvas.alpha_composite(foreground, ((432 - 348) // 2, (432 - 348) // 2))
    foreground_canvas.save(DEST / "dodge_icon_foreground.png", optimize=True)

    # Fundo separado e escuro; a moldura quente ecoa a borda do ícone original.
    bg = Image.new("RGBA", (432, 432), (35, 16, 8, 255))
    overlay = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    draw.rounded_rectangle((12, 12, 420, 420), radius=86, outline=(196, 88, 24, 110), width=10)
    draw.rounded_rectangle((27, 27, 405, 405), radius=72, outline=(255, 164, 67, 38), width=3)
    bg = Image.alpha_composite(bg, overlay)
    bg.save(DEST / "dodge_icon_background.png", optimize=True)

    # Monocromático usa as áreas claras do rosto como máscara alfa.
    gray = ImageOps.grayscale(foreground_canvas)
    mask = gray.point(lambda value: 255 if value >= 92 else 0)
    monochrome = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
    monochrome.putalpha(mask)
    monochrome.save(DEST / "dodge_icon_monochrome.png", optimize=True)

    # Mantém os mipmaps e XML Android originais para comparação e reversão.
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

print("Ícone original preservado; variante moderna, foreground, background e monocromático Android gerados.")
