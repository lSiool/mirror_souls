"""Картинка пьедестала осколка (§8.4) для TRELLIS.2: из концепта автора вырезается пьедестал,
кончик кристалла над ним, летящая крошка и водяной знак закрашиваются цветом фона.

  "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I tools/props/save_shard/prep_concepts.py <папка_вывода>

Кристалл не генерируется: стекло TRELLIS лепит плохо, его строит make_crystal.py в Blender.
"""
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
SRC = os.path.join(ROOT, "art", "concepts", "save_shard", "save_shard_main.jpg")

# Координаты — в пикселях концепта 700×772.
CROP = (30, 395, 670, 772)
PAINT_OUT = [
	(230, 360, 345, 432),  # кончик парящего кристалла над краем чаши
	(365, 360, 400, 392),  # летящая крошка справа
	(520, 690, 700, 772),  # водяной знак
]


def main() -> None:
	out_dir = sys.argv[1] if len(sys.argv) > 1 else "."
	os.makedirs(out_dir, exist_ok=True)
	im = Image.open(SRC).convert("RGB")
	bg = im.getpixel((8, 600))
	draw = ImageDraw.Draw(im)
	for box in PAINT_OUT:
		draw.rectangle(box, fill=bg)
	ped = im.crop(CROP)
	side = max(ped.size) + 80
	square = Image.new("RGB", (side, side), bg)
	square.paste(ped, ((side - ped.width) // 2, (side - ped.height) // 2))
	path = os.path.join(out_dir, "save_shard_pedestal.png")
	square.save(path)
	print(path)


if __name__ == "__main__":
	main()
