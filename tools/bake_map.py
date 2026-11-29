#!/usr/bin/env python3
"""Gera o mapa em pixel art 16-bits da Baía de Itacuruçá (sprites/bay_map.png)
correspondente às 6 rotas de GameData.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import math

OUT = Path(__file__).resolve().parent.parent / "sprites" / "bay_map.png"
W, H = 224, 152

DEEP_SEA = (34, 102, 178, 255)
MID_SEA = (48, 134, 206, 255)
SHALLOW_SEA = (86, 194, 198, 255)
SAND = (240, 214, 150, 255)
GRASS = (76, 160, 72, 255)
GRASS_DARK = (56, 128, 56, 255)
COAST_LINE = (30, 56, 76, 255)
TOWN = (214, 204, 188, 255)
ROOF = (210, 82, 68, 255)


def poly_pts(norm_pts):
    return [(int(round(x * W)), int(round(y * H))) for x, y in norm_pts]


def main() -> None:
    img = Image.new("RGBA", (W, H), DEEP_SEA)
    px = img.load()

    # Ondinhas sutis no mar
    for y in range(H):
        for x in range(W):
            if (x // 6 + y // 4) % 5 == 0 and ((x * 13 + y * 7) % 19 == 0):
                px[x, y] = MID_SEA

    # Polígonos principais correspondentes ao mapa de referência
    north_mainland = poly_pts([
        (0.0, 0.0), (1.0, 0.0), (1.0, 0.22),
        (0.92, 0.21), (0.85, 0.14), (0.76, 0.14), (0.72, 0.155),
        (0.66, 0.15), (0.58, 0.11), (0.49, 0.12), (0.40, 0.13),
        (0.32, 0.12), (0.24, 0.15), (0.14, 0.14), (0.06, 0.135), (0.0, 0.14)
    ])
    east_peninsula = poly_pts([
        (1.0, 0.18), (0.93, 0.22), (0.88, 0.28), (0.83, 0.305),
        (0.79, 0.33), (0.75, 0.40), (0.74, 0.50), (0.77, 0.57),
        (0.835, 0.62), (0.89, 0.66), (0.92, 0.74), (0.88, 0.84),
        (0.85, 0.92), (0.78, 1.0), (1.0, 1.0)
    ])
    ilha_jardim = poly_pts([
        (0.665, 0.45), (0.69, 0.48), (0.67, 0.55), (0.61, 0.60),
        (0.545, 0.615), (0.535, 0.56), (0.57, 0.49), (0.62, 0.46)
    ])
    ilhotas = [
        poly_pts([(0.49, 0.61), (0.515, 0.62), (0.50, 0.67), (0.47, 0.66)]),
        poly_pts([(0.37, 0.71), (0.40, 0.72), (0.39, 0.76), (0.355, 0.75)]),
    ]
    lands = [north_mainland, east_peninsula, ilha_jardim] + ilhotas

    # Máscara de terra para gerar água rasa e areia por distância
    mask = Image.new("L", (W, H), 0)
    md = ImageDraw.Draw(mask)
    for poly in lands:
        md.polygon(poly, fill=255)
    mpx = mask.load()

    # Passagem de água rasa (raio 6 px) e contorno/areia
    for y in range(H):
        for x in range(W):
            if mpx[x, y] == 255:
                continue
            min_d2 = 999
            for dy in range(-7, 8):
                yy = y + dy
                if yy < 0 or yy >= H:
                    continue
                for dx in range(-7, 8):
                    xx = x + dx
                    if 0 <= xx < W and mpx[xx, yy] == 255:
                        d2 = dx * dx + dy * dy
                        if d2 < min_d2:
                            min_d2 = d2
            if min_d2 <= 10:
                px[x, y] = SHALLOW_SEA
            elif min_d2 <= 36:
                px[x, y] = MID_SEA

    draw = ImageDraw.Draw(img)
    for poly in lands:
        draw.polygon(poly, fill=GRASS, outline=COAST_LINE)

    # Faixas de areia e vegetação interna
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            if mpx[x, y] != 255:
                continue
            near_sea = any(
                mpx[x + dx, y + dy] == 0
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1), (-2, 0), (2, 0), (0, -2), (0, 2))
                if 0 <= x + dx < W and 0 <= y + dy < H
            )
            if near_sea and px[x, y] != COAST_LINE:
                px[x, y] = SAND
            elif px[x, y] == GRASS and ((x * 7 + y * 11) % 13 == 0):
                px[x, y] = GRASS_DARK

    # Vilarejos/pontos de referência nos 5 destinos do mapa
    spots = [(0.060, 0.135), (0.725, 0.155), (0.830, 0.305), (0.665, 0.465), (0.835, 0.635), (0.545, 0.615)]
    for sx, sy in spots:
        cx, cy = int(sx * W), int(sy * H)
        draw.rectangle([cx - 3, cy - 3, cx + 3, cy + 1], fill=TOWN, outline=COAST_LINE)
        draw.rectangle([cx - 3, cy - 4, cx + 3, cy - 3], fill=ROOF)

    # Pequena rosa dos ventos no canto inferior esquerdo do mar
    rx, ry = 22, H - 20
    draw.line([(rx - 7, ry), (rx + 7, ry)], fill=(210, 235, 250, 160), width=1)
    draw.line([(rx, ry - 7), (rx, ry + 7)], fill=(210, 235, 250, 160), width=1)
    draw.polygon([(rx, ry - 8), (rx - 2, ry - 3), (rx + 2, ry - 3)], fill=(255, 215, 100, 210))


    # Ilha secreta da mansão: vai apenas para bay_land.png (não aparece no minimapa)
    secret_island = poly_pts([
        (0.255, 0.82), (0.285, 0.81), (0.315, 0.83), (0.32, 0.865),
        (0.295, 0.89), (0.26, 0.885), (0.245, 0.855)
    ])

    # Gera máscara suave de terra/água (sprites/bay_land.png) para o shader 3D e colisão
    lw, lh = W * 2, H * 2
    lmask = Image.new("L", (lw, lh), 0)
    ld = ImageDraw.Draw(lmask)
    for poly in lands + [secret_island]:
        ld.polygon([(x * 2, y * 2) for x, y in poly], fill=255)
    from PIL import ImageFilter
    # Blur suave cria gradiente contínuo na linha da costa (128 = praia)
    smooth = lmask.filter(ImageFilter.GaussianBlur(radius=2.5))
    smooth.save(OUT.parent / "bay_land.png")
    print("Máscara suave salva em", OUT.parent / "bay_land.png")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print("Mapa pixel art salvo em", OUT)


if __name__ == "__main__":
    main()
