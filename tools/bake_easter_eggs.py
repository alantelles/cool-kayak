#!/usr/bin/env python3
"""Gera o sprite pixel art do Cristo Redentor e extrai criaturas marinhas
de _assets_src/Deep-sea_Creatures/DeepseaCreatures_spritesheet.png para sprites/.
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SPRITES = ROOT / "sprites"
SHEET = ROOT / "_assets_src" / "Deep-sea_Creatures" / "DeepseaCreatures_spritesheet.png"

# Linhas selecionadas da planilha (48x48, 2 quadros por linha)
MARINE_ROWS = [0, 2, 5, 7, 11, 18, 22, 24, 25, 26]


def extract_marine() -> None:
    sheet = Image.open(SHEET).convert("RGBA")
    for idx, row in enumerate(MARINE_ROWS):
        for frame in range(2):
            box = (frame * 48, row * 48, (frame + 1) * 48, (row + 1) * 48)
            crop = sheet.crop(box)
            crop.save(SPRITES / f"Marine_{idx}_{frame}.png")
    print(f"Extraídos {len(MARINE_ROWS)} animais marinhos (2 quadros cada).")


def add_outline(img: Image.Image, outline_col=(28, 34, 42, 255)) -> Image.Image:
    w, h = img.size
    src = img.load()
    out = img.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] > 0:
                continue
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] > 0:
                    dst[x, y] = outline_col
                    break
    return out


def generate_christ() -> None:
    W, H = 80, 112
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = W // 2

    # Paleta pedra escura (rocha na água)
    ROCK_DARK = (54, 60, 68, 255)
    ROCK_MID = (74, 82, 92, 255)
    ROCK_LIGHT = (100, 110, 122, 255)

    # Paleta estátua e pedestal (pedra-sabão clara)
    ST_LIGHT = (242, 244, 246, 255)
    ST_MID = (220, 224, 230, 255)
    ST_SHADE = (188, 194, 204, 255)
    ST_DARK = (152, 160, 172, 255)

    # 1. Rocha arredondada na base (y = 82..108)
    d.ellipse([cx - 21, 82, cx + 21, 112], fill=ROCK_DARK)
    d.ellipse([cx - 18, 83, cx + 10, 105], fill=ROCK_MID)
    d.ellipse([cx - 13, 85, cx + 2, 96], fill=ROCK_LIGHT)
    # Corta a base reta na linha d'água (y >= 107)
    d.rectangle([0, 107, W, H], fill=(0, 0, 0, 0))

    # 2. Pedestal escalonado (y = 66..84)
    d.rectangle([cx - 13, 79, cx + 13, 84], fill=ST_SHADE)
    d.rectangle([cx - 13, 79, cx + 3, 84], fill=ST_MID)
    d.rectangle([cx - 15, 72, cx + 15, 79], fill=ST_MID)
    d.rectangle([cx - 15, 72, cx + 4, 79], fill=ST_LIGHT)
    for bx in (cx - 8, cx, cx + 8):
        d.rectangle([bx - 1, 75, bx, 76], fill=ST_DARK)
    d.rectangle([cx - 11, 68, cx + 11, 72], fill=ST_SHADE)
    d.rectangle([cx - 11, 68, cx + 2, 72], fill=ST_LIGHT)
    d.rectangle([cx - 8, 65, cx + 8, 68], fill=ST_MID)

    # 3. Túnica / corpo (y = 22..65)
    d.polygon([(cx - 8, 65), (cx - 7, 22), (cx + 7, 22), (cx + 8, 65)], fill=ST_MID)
    # Lado iluminado à esquerda e sombra à direita
    d.polygon([(cx - 8, 65), (cx - 7, 22), (cx + 1, 22), (cx + 1, 65)], fill=ST_LIGHT)
    d.polygon([(cx + 2, 65), (cx + 2, 22), (cx + 7, 22), (cx + 8, 65)], fill=ST_SHADE)
    # Dobras verticais na parte inferior da túnica
    for fx in (cx - 5, cx - 2, cx + 2, cx + 5):
        d.line([(fx, 46), (fx, 64)], fill=ST_DARK, width=1)
    # Manto diagonal no peito
    d.polygon([(cx - 7, 23), (cx + 7, 33), (cx + 7, 43), (cx - 7, 32)], fill=ST_SHADE)
    d.line([(cx - 7, 23), (cx + 7, 33)], fill=ST_DARK, width=1)
    d.line([(cx - 6, 32), (cx + 6, 42)], fill=ST_LIGHT, width=1)

    # 4. Braços abertos (y = 21..31, x = 8..72)
    # Braço esquerdo
    d.polygon([(8, 23), (cx - 7, 21), (cx - 7, 28), (22, 30), (9, 27)], fill=ST_LIGHT)
    d.line([(10, 27), (cx - 7, 28)], fill=ST_SHADE, width=1)
    # Braço direito
    d.polygon([(cx + 7, 21), (W - 8, 23), (W - 9, 27), (W - 22, 30), (cx + 7, 28)], fill=ST_MID)
    d.line([(cx + 7, 28), (W - 10, 27)], fill=ST_SHADE, width=1)
    # Mãos
    d.rectangle([5, 23, 8, 26], fill=ST_SHADE)
    d.rectangle([W - 8, 23, W - 5, 26], fill=ST_SHADE)

    # 5. Cabeça e cabelos (y = 9..22)
    d.polygon([(cx - 5, 22), (cx - 4, 12), (cx, 9), (cx + 4, 12), (cx + 5, 22)], fill=ST_SHADE)
    d.ellipse([cx - 4, 10, cx + 3, 19], fill=ST_LIGHT)
    # Rosto levemente sombreado
    d.rectangle([cx - 2, 14, cx, 17], fill=ST_DARK)

    img = add_outline(img)
    img.save(SPRITES / "Cristo_Redentor.png")
    print("Cristo Redentor pixel art salvo em", SPRITES / "Cristo_Redentor.png")


if __name__ == "__main__":
    SPRITES.mkdir(parents=True, exist_ok=True)
    extract_marine()
    generate_christ()
