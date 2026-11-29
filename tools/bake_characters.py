#!/usr/bin/env python3
"""Gera sprites de banhistas (4 variações x 8 direções) e do remador (3 ângulos)
a partir de _assets_src/Eris Esra's Character Template 4.2.
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "_assets_src/Eris Esra's Character Template 4.2/16x32/16x32 Rotate-Sheet.png"
OUT = ROOT / "sprites"

# Cores originais do template Eris Esra
C_OUTLINE = (47, 37, 34, 255)
C_SKIN = (250, 243, 232, 255)
C_SKIN_SHADE = (231, 213, 198, 255)
C_BLUSH = (209, 157, 167, 255)
C_PANTS = (185, 179, 161, 255)

SWIMMERS = [
    # skin, skin_shade, blush, hair, suit
    ((246, 214, 184, 255), (218, 178, 146, 255), (225, 140, 140, 255), (72, 46, 32, 255), (230, 57, 70, 255)),
    ((198, 142, 99, 255), (165, 112, 74, 255), (185, 108, 96, 255), (38, 28, 26, 255), (255, 209, 102, 255)),
    ((130, 82, 54, 255), (102, 60, 38, 255), (140, 74, 66, 255), (28, 22, 22, 255), (42, 157, 143, 255)),
    ((252, 224, 200, 255), (224, 186, 158, 255), (235, 150, 155, 255), (218, 158, 58, 255), (69, 123, 157, 255)),
]


RIDERS = [
    # skin, skin_shade, blush, hair, vest, cap
    ((246, 214, 184, 255), (218, 178, 146, 255), (225, 140, 140, 255), (72, 46, 32, 255), (238, 118, 42, 255), (48, 98, 210, 255)),
    ((198, 142, 99, 255), (165, 112, 74, 255), (185, 108, 96, 255), (38, 28, 26, 255), (255, 209, 102, 255), (230, 57, 70, 255)),
    ((130, 82, 54, 255), (102, 60, 38, 255), (140, 74, 66, 255), (28, 22, 22, 255), (42, 157, 143, 255), None),
    ((252, 224, 200, 255), (224, 186, 158, 255), (235, 150, 155, 255), (218, 158, 58, 255), (230, 57, 70, 255), (245, 245, 245, 255)),
]


def recolor_cell(cell: Image.Image, skin, skin_shade, blush, torso_col, outline=(28, 30, 48, 255)) -> Image.Image:
    """Recolore uma célula 48x48 e aplica roupa/cabelo simples no tronco e topo da cabeça."""
    img = cell.copy()
    px = img.load()
    w, h = img.size
    # Identifica o topo da cabeça por coluna para pintar cabelo/touca na parte superior
    top_y = {}
    for x in range(w):
        for y in range(h):
            if px[x, y][3] > 0 and px[x, y] != C_OUTLINE:
                top_y[x] = y
                break
    for y in range(h):
        for x in range(w):
            c = px[x, y]
            if c[3] == 0:
                continue
            if c == C_OUTLINE:
                px[x, y] = outline
            elif c == C_PANTS:
                px[x, y] = torso_col if y >= 36 else skin_shade
            elif c == C_BLUSH:
                px[x, y] = blush
            elif c in (C_SKIN, C_SKIN_SHADE):
                # Tronco abaixo do pescoço (y >= 36) ganha cor de roupa/colete no centro
                if y >= 36 and 20 <= x <= 27:
                    px[x, y] = torso_col
                else:
                    px[x, y] = skin if c == C_SKIN else skin_shade
    return img


def add_hair_or_cap(img: Image.Image, hair_col, cap_col=None) -> None:
    """Pinta cabelo ou boné no topo da cabeça dentro da célula 48x48."""
    px = img.load()
    for x in range(18, 30):
        # Encontra a borda superior da cabeça nessa coluna
        head_top = None
        for y in range(20, 34):
            if px[x, y][3] > 0:
                head_top = y
                break
        if head_top is None:
            continue
        for dy in range(1, 4):
            yy = head_top + dy
            if yy < 32 and px[x, yy][3] > 0 and px[x, yy] != (28, 30, 48, 255):
                px[x, yy] = cap_col if (cap_col and dy <= 2) else hair_col


def bake_swimmers(sheet: Image.Image) -> None:
    for idx, (skin, shade, blush, hair, suit) in enumerate(SWIMMERS):
        for d in range(8):
            cell = sheet.crop((d * 48, 0, (d + 1) * 48, 48))
            col_cell = recolor_cell(cell, skin, shade, blush, suit)
            add_hair_or_cap(col_cell, hair, suit if idx % 2 == 1 else None)
            # Recorta da cintura/peito para cima (y=22..39 -> 17 px de altura)
            upper = col_cell.crop((16, 22, 32, 39))
            canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
            # Ancorado na linha d'água (y=42) para alinhar com SPRITE_ANCHOR_Y=42.3/64
            canvas.paste(upper, (32 - 8, 42 - 17), upper)
            # Linha de espuma na água ao redor do tronco
            draw = ImageDraw.Draw(canvas)
            draw.line([(23, 42), (40, 42)], fill=(215, 245, 255, 220), width=1)
            draw.line([(25, 43), (38, 43)], fill=(150, 220, 245, 180), width=1)
            canvas.save(OUT / f"Swimmer_{idx}_{d:02d}.png")


def bake_riders(sheet: Image.Image) -> None:
    for idx, (skin, shade, blush, hair, vest, cap) in enumerate(RIDERS):
        for d in range(8):
            cell = sheet.crop((d * 48, 0, (d + 1) * 48, 48))
            col_cell = recolor_cell(cell, skin, shade, blush, vest)
            add_hair_or_cap(col_cell, hair, cap)
            upper = col_cell.crop((16, 22, 32, 41))  # 16x19
            canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
            canvas.paste(upper, (32 - 8, 42 - 19), upper)
            canvas.save(OUT / f"Rider_{idx}_{d:02d}.png")


def bake_paddler(sheet: Image.Image) -> None:
    # Colunas: 5 = costas-esquerda, 4 = costas, 3 = costas-direita
    cols = [5, 4, 3]
    skin = (242, 206, 174, 255)
    shade = (212, 170, 138, 255)
    blush = (220, 140, 140, 255)
    vest = (238, 118, 42, 255)   # colete salva-vidas laranja
    cap = (48, 98, 210, 255)     # boné azul
    hair = (64, 42, 28, 255)
    for i, c in enumerate(cols):
        cell = sheet.crop((c * 48, 0, (c + 1) * 48, 48))
        col_cell = recolor_cell(cell, skin, shade, blush, vest)
        add_hair_or_cap(col_cell, hair, cap)
        upper = col_cell.crop((16, 22, 32, 41))  # 16x19
        canvas = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        canvas.paste(upper, (16 - 8, 26 - 19), upper)
        canvas.save(OUT / f"Paddler_{i}.png")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    sheet = Image.open(SRC).convert("RGBA")
    bake_swimmers(sheet)
    bake_riders(sheet)
    bake_paddler(sheet)
    print("Gerados 32 banhistas, 32 pilotos e 3 do remador em", OUT)


if __name__ == "__main__":
    main()
