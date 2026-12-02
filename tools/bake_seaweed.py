#!/usr/bin/env python3
"""Gera sprites em pixel art de algas marinhas flutuantes (Seaweed_0..2.png) em sprites/."""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SPRITES = ROOT / "sprites"

OUTLINE = (18, 38, 28, 255)
DARK = (32, 82, 52, 255)
MID = (56, 128, 72, 255)
LIGHT = (98, 174, 96, 255)
TIP = (146, 208, 118, 255)
FOAM = (210, 240, 245, 180)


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


def draw_frond(d: ImageDraw.ImageDraw, pts: list[tuple[int, int]], width: int, col_main, col_hi) -> None:
	d.line(pts, fill=col_main, width=width)
	hi_pts = [(x, y - 1) for (x, y) in pts]
	d.line(hi_pts, fill=col_hi, width=max(1, width - 1))


def make_seaweed(variant: int) -> None:
	W, H = 48, 48
	img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
	d = ImageDraw.Draw(img)

	# Base / centro na linha d'água (y ~ 32)
	if variant == 0:
		# Touceira larga com folhas onduladas
		d.ellipse([10, 28, 38, 37], fill=DARK)
		d.ellipse([13, 27, 35, 34], fill=MID)
		draw_frond(d, [(18, 31), (13, 25), (9, 21)], 3, MID, LIGHT)
		draw_frond(d, [(23, 30), (21, 22), (24, 16)], 3, DARK, MID)
		draw_frond(d, [(28, 30), (33, 24), (38, 20)], 3, MID, LIGHT)
		draw_frond(d, [(15, 33), (9, 31), (5, 33)], 2, LIGHT, TIP)
		draw_frond(d, [(32, 33), (39, 31), (43, 33)], 2, LIGHT, TIP)
		d.point([(24, 15), (9, 20), (38, 19), (20, 28), (27, 29)], fill=TIP)
	elif variant == 1:
		# Dois ramos entrelaçados flutuando
		d.ellipse([12, 29, 36, 36], fill=DARK)
		draw_frond(d, [(16, 32), (12, 26), (15, 19), (12, 14)], 3, MID, LIGHT)
		draw_frond(d, [(26, 32), (30, 25), (27, 18), (31, 13)], 3, DARK, LIGHT)
		draw_frond(d, [(21, 33), (22, 26), (20, 21)], 2, LIGHT, TIP)
		draw_frond(d, [(31, 33), (37, 30), (41, 28)], 2, MID, LIGHT)
		d.point([(12, 13), (31, 12), (20, 20), (17, 30), (28, 31)], fill=TIP)
	else:
		# Banco denso de algas baixas espalhadas
		d.ellipse([8, 29, 40, 36], fill=DARK)
		d.ellipse([11, 28, 37, 34], fill=MID)
		draw_frond(d, [(12, 31), (7, 26), (10, 22)], 2, MID, LIGHT)
		draw_frond(d, [(20, 30), (18, 23), (22, 19)], 3, LIGHT, TIP)
		draw_frond(d, [(28, 30), (31, 24), (28, 19)], 3, MID, LIGHT)
		draw_frond(d, [(35, 31), (40, 27), (42, 24)], 2, MID, LIGHT)
		d.point([(22, 18), (28, 18), (15, 29), (32, 29), (24, 31)], fill=TIP)

	out = add_outline(img)
	# Pequenos brilhos de água na base
	od = ImageDraw.Draw(out)
	for fx in (12, 19, 28, 35):
		od.point([(fx, 37)], fill=FOAM)
	out.save(SPRITES / f"Seaweed_{variant}.png")


if __name__ == "__main__":
	for v in range(3):
		make_seaweed(v)
	print("Gerados Seaweed_0..2.png em sprites/.")
