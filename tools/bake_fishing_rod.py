#!/usr/bin/env python3
"""Gera sprite em pixel art de vara de pescar com molinete, linha e boia (Fishing_Rod.png)."""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SPRITES = ROOT / "sprites"

OUTLINE = (24, 24, 30, 255)
CORK = (198, 152, 96, 255)
WOOD_DARK = (92, 58, 30, 255)
WOOD_MID = (138, 92, 48, 255)
ROD_TIP = (176, 134, 78, 255)
REEL = (212, 174, 72, 255)
LINE_COL = (225, 242, 250, 190)
BOB_RED = (226, 56, 68, 255)
BOB_WHITE = (244, 246, 248, 255)
RIPPLE = (210, 242, 250, 170)


def add_outline(img: Image.Image) -> Image.Image:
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
					dst[x, y] = OUTLINE
					break
	return out


def make_rod() -> None:
	W, H = 36, 36
	img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
	d = ImageDraw.Draw(img)

	# Cabo / empunhadura (canto inferior esquerdo: x=4..9, y=22..18)
	d.line([(4, 22), (8, 19)], fill=CORK, width=2)
	# Molinete
	d.rectangle([7, 20, 9, 22], fill=REEL)
	# Haste da vara subindo e curvando na ponta
	rod_pts = [
		(8, 19), (11, 17), (14, 15), (17, 13),
		(20, 11), (23, 10), (26, 9), (29, 9), (31, 10)
	]
	for i in range(len(rod_pts) - 1):
		col = WOOD_DARK if i < 3 else (WOOD_MID if i < 6 else ROD_TIP)
		w = 2 if i < 4 else 1
		d.line([rod_pts[i], rod_pts[i + 1]], fill=col, width=w)

	# Contorno apenas na vara e boia (antes da linha fina)
	# Boia na água (x=31, y=29..32)
	d.rectangle([30, 29, 32, 30], fill=BOB_RED)
	d.rectangle([30, 31, 32, 31], fill=BOB_WHITE)

	out = add_outline(img)
	od = ImageDraw.Draw(out)

	# Linha de pesca fina (sem contorno grosso) da ponta (31, 10) até a boia (31, 28)
	for y in range(11, 29):
		od.point([(31, y)], fill=LINE_COL)

	# Pequena marola na água ao redor da boia
	for rx in (28, 29, 33, 34):
		od.point([(rx, 32)], fill=RIPPLE)

	out.save(SPRITES / "Fishing_Rod.png")
	print("Gerado sprites/Fishing_Rod.png")


if __name__ == "__main__":
	make_rod()
