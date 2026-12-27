"""Лист чертежа или рецепта (GAME_DESIGN §8.6): обрывок с рисунком оружия, знаком и следом босса.

Описание листа — art/ui_source/blueprints/<id>.json (по-английски, кроме name):
  name    имя в окне («Меч вампира»)
  weapon  что нарисовано: форма, узнаваемые части
  sheets  {"A": материал листа, …} — до четырёх вариантов; не бумага — {"sheet": материал, "drawn": как на нём сделан
          рисунок}, например «The drawing is burnt deep into the leather…»: иначе лист теряется
  mark    знак происхождения в нижнем углу (печать, металл, коготь, осколок)
  haze    цвет дыма над листом (RRGGBB) — сила босса
  ref     картинка-образец оружия (не обязательно; путь от корня репозитория или полный), без надписей
  seed    число; варианты берут seed, seed+1, …

  python tools/ui/blueprint_sheet.py draw <id> [--only BD] [--seed 7]   четыре варианта и лист сравнения (ComfyUI, ~2 мин)
  python tools/ui/blueprint_sheet.py take <id> B                        выбранный — в art/ и в игру
  python tools/ui/blueprint_sheet.py icons                              все готовые листы art/ → assets/ui/icons/recipe_<id>.png

Черновики — ComfyUI/output/mirror_souls/blueprint_<id>/ (сырые картинки — рядом, blueprint_<id>_<вариант>/). ComfyUI gen3 запускает сам.
"""
import argparse
import io
import json
import subprocess
import sys
import time
import urllib.request
import uuid
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import paths  # noqa: E402

try:
    from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageFont, ImageStat
except ModuleNotFoundError:  # у системного Python нет Pillow — он есть у Python из ComfyUI
    sys.exit(subprocess.call([str(paths.COMFY / "python_embeded" / "python.exe"), __file__, *sys.argv[1:]]))

SOURCE = paths.REPO / "art" / "ui_source" / "blueprints"
ICONS = paths.REPO / "assets" / "ui" / "icons"
HAZE = paths.REPO / "assets" / "ui" / "blueprints" / "haze.png"
COMFY = "http://127.0.0.1:8188"
SIZE = (896, 1152)
ICON = 512  # в окне крупный лист — до 300 точек, на 4К вдвое больше
CELL = (176, 192)

PROMPT = """{sheet} Filling most of the sheet, a bold, dark, high contrast ink drawing of {weapon}, only a flat drawing on \
the sheet, not a real object, drawn tilted diagonally, thick outlines and deep shading.{same} Around it only thin measuring lines \
and compass arcs, no writing at all.{drawn} {mark} The whole object is fully inside the picture with a wide empty margin on every side. \
Isolated on a plain flat light grey background, no table, no shadow, soft even light, dark fantasy game item art, painterly \
semi-realistic, muted palette. No readable letters, no logo, no frame."""

SAME = " The weapon has exactly the same shape and details as in the reference image."


def load(sheet_id):
    path = SOURCE / f"{sheet_id}.json"
    if not path.exists():
        sys.exit(f"Нет описания {path}")
    return json.loads(path.read_text(encoding="utf-8"))


def drafts(sheet_id):
    return paths.COMFY_OUTPUT / f"blueprint_{sheet_id}"


# ------------------------------------------------------------------ рисование и вырезание

def draw(sheet_id, only, seed):
    data = load(sheet_id)
    seed = data.get("seed", 1) if seed is None else seed
    out = drafts(sheet_id)
    out.mkdir(parents=True, exist_ok=True)
    ref = data.get("ref")
    if ref:
        ref = Path(ref) if Path(ref).is_absolute() else paths.REPO / ref
        if not ref.exists():
            sys.exit(f"Нет образца {ref}")
    for i, (key, sheet) in enumerate(sorted(data["sheets"].items())):
        if only and key not in only:
            continue
        sheet, drawn = (sheet, "") if isinstance(sheet, str) else (sheet["sheet"], " " + sheet["drawn"])
        prompt = PROMPT.format(sheet=sheet, drawn=drawn, weapon=data["weapon"], same=SAME if ref else "", mark=data.get("mark", ""))
        asset = f"blueprint_{sheet_id}_{key.lower()}"
        raw = paths.COMFY_OUTPUT / asset
        before = set(raw.glob("*flux3*.png"))
        for attempt in range(3):
            now = seed + i + attempt * 100
            command = [str(paths.COMFY / "python_embeded" / "python.exe"), "-I", "gen3.py", asset, prompt, "--only", "A", "--style", "none", "--no-open",
                       "--width", str(SIZE[0]), "--height", str(SIZE[1]), "--seed", str(now)] + (["--ref", str(ref)] if ref else [])
            subprocess.run(command, cwd=paths.COMFY_TOOLS, check=True, stdout=subprocess.DEVNULL)
            made = sorted(set(raw.glob("*flux3*.png")) - before)
            if not made:
                sys.exit(f"{key}: картинка не появилась — смотри окно ComfyUI")
            sheet_cut = None if _fills(made[-1]) else cut(made[-1])
            print(f"{key}: сид {now}" + ("" if sheet_cut else " — лист во весь кадр или его не видно, ещё раз"), flush=True)
            if sheet_cut:
                sheet_cut.save(out / f"{key}.png")
                break
        else:
            print(f"{key}: три раза без листа — поменяй описание материала (см. «drawn» в шапке)")
    board(sheet_id, data)


def _fills(path):
    """Лист во весь кадр, фона по краям нет."""
    im = Image.open(path).convert("RGB")
    w, h = im.size
    tones = []
    for box in ((0, 0, w, 6), (0, h - 6, w, h), (0, 0, 6, h), (w - 6, 0, w, h)):
        strip = im.crop(box).resize((24, 1) if box[2] - box[0] > 6 else (1, 24), Image.BOX)
        tones += [strip.getpixel((x, y)) for x in range(strip.width) for y in range(strip.height)]
    light = [min(t) > 120 and max(t) - min(t) < 26 for t in tones]  # фон — ровный светло-серый
    return sum(light) < 0.85 * len(light)


def cut(path):
    """Фон долой (BiRefNet в ComfyUI). Рисунок на время маски закрыт цветом листа: иначе «предметом» становится само
    оружие, а лист пропадает. None — листа нет: рисунок прямо на фоне."""
    im = Image.open(path).convert("RGB")
    w, h = im.size
    cover = Image.new("L", im.size, 0)
    ImageDraw.Draw(cover).rounded_rectangle((w * 0.28, h * 0.2, w * 0.72, h * 0.8), 40, fill=255)
    tone = im.crop((int(w * 0.62), int(h * 0.5), int(w * 0.72), int(h * 0.62))).resize((1, 1), Image.BOX).getpixel((0, 0))
    plain = Image.new("RGB", im.size, tuple(int(c * 0.8) for c in tone))
    mask = _matte(Image.composite(plain, im, cover.filter(ImageFilter.GaussianBlur(6))))
    # Лист продолжается и вокруг закрытого места; нет — на картинке одно оружие.
    around = ImageChops.subtract(cover.filter(ImageFilter.MaxFilter(81)), cover.filter(ImageFilter.MaxFilter(25)))
    if ImageStat.Stat(mask, around).mean[0] < 200:
        return None
    mask = ImageChops.lighter(mask, cover)  # под закрытым — точно лист: изредка модель принимает его за дыру
    result = im.convert("RGBA")
    result.putalpha(mask)
    return result.crop(mask.point(lambda v: 255 if v > 20 else 0).getbbox())


def _matte(im):
    name, edge = f"blueprint_{uuid.uuid4().hex[:8]}.png", uuid.uuid4().hex
    raw = io.BytesIO()
    im.save(raw, "PNG")
    head = f'--{edge}\r\nContent-Disposition: form-data; name="image"; filename="{name}"\r\nContent-Type: image/png\r\n\r\n'
    _post("/upload/image", head.encode() + raw.getvalue() + f"\r\n--{edge}--\r\n".encode(), f"multipart/form-data; boundary={edge}")
    graph = {"1": {"class_type": "LoadImage", "inputs": {"image": name}},
             "2": {"class_type": "LoadBackgroundRemovalModel", "inputs": {"bg_removal_name": "birefnet.safetensors"}},
             "3": {"class_type": "RemoveBackground", "inputs": {"bg_removal_model": ["2", 0], "image": ["1", 0]}},
             "4": {"class_type": "MaskToImage", "inputs": {"mask": ["3", 0]}},
             "5": {"class_type": "PreviewImage", "inputs": {"images": ["4", 0]}}}
    job = _post("/prompt", json.dumps({"prompt": graph}).encode(), "application/json")["prompt_id"]
    for _ in range(120):
        done = json.load(urllib.request.urlopen(f"{COMFY}/history/{job}", timeout=30)).get(job, {})
        if done.get("status", {}).get("status_str") == "error":
            sys.exit(f"ComfyUI: {done['status']}")
        if done.get("outputs"):
            file = done["outputs"]["5"]["images"][0]
            url = f"{COMFY}/view?filename={file['filename']}&subfolder={file['subfolder']}&type={file['type']}"
            return Image.open(io.BytesIO(urllib.request.urlopen(url, timeout=30).read())).convert("L").resize(im.size)
        time.sleep(1)
    sys.exit("ComfyUI не вырезал фон за две минуты")


def _post(path, data, kind):
    return json.load(urllib.request.urlopen(urllib.request.Request(COMFY + path, data, {"Content-Type": kind}), timeout=60))


# ------------------------------------------------------------------ лист сравнения: крупно, в клетке у героя, использован

def board(sheet_id, data):
    ready = [k for k in sorted(data["sheets"]) if (drafts(sheet_id) / f"{k}.png").exists()]
    out = Image.new("RGB", (20 + 456 * len(ready), 1000), (11, 14, 18))
    pen = ImageDraw.Draw(out)
    big, small = _font(44), _font(22)
    tint = tuple(int(data.get("haze", "8040c0")[i:i + 2], 16) for i in (0, 2, 4))
    for i, key in enumerate(ready):
        im, x = Image.open(drafts(sheet_id) / f"{key}.png"), 20 + i * 456
        pen.text((x + 4, 10), key, font=big, fill=(242, 204, 133))
        _put(out, im, (x, 70, 420, 600), tint)
        _put(out, im, (x + 20, 720) + CELL, tint)
        _put(out, im, (x + 226, 720) + CELL, None)
        pen.text((x + 72, 930), "у героя", font=small, fill=(255, 237, 209))
        pen.text((x + 268, 930), "использован", font=small, fill=(128, 122, 115))
    path = drafts(sheet_id) / "board.jpg"
    out.save(path, quality=92)
    print(f"Лист сравнения: {path}")


def _font(size):
    try:
        return ImageFont.truetype("constan.ttf", size)  # как в меню (MenuKit)
    except OSError:
        return ImageFont.load_default(size)


def _put(out, im, box, tint):
    k = min(box[2] / im.width, box[3] / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = box[0] + (box[2] - im.width) // 2, box[1] + (box[3] - im.height) // 2
    rgb = im.convert("RGB")
    if tint is None:  # как в ui/blueprint.gdshader
        rgb = ImageEnhance.Brightness(ImageEnhance.Color(rgb).enhance(0.16)).enhance(0.42)
    out.paste(rgb, (x, y), im.getchannel("A"))
    if tint and HAZE.exists():
        h = round(im.height * 0.95)
        smoke = Image.open(HAZE).convert("L")
        smoke = smoke.resize((round(smoke.width * h / smoke.height), h), Image.LANCZOS).point(lambda v: int(v * 0.5))
        glow = Image.merge("RGB", [smoke.point(lambda v, c=c: v * c // 255) for c in tint])
        at = Image.new("RGB", out.size)
        at.paste(glow, (x + (im.width - glow.width) // 2, y - round(h * 0.18)))
        out.paste(ImageChops.screen(out, at))


# ------------------------------------------------------------------ в игру

def take(sheet_id, key):
    source = drafts(sheet_id) / f"{key}.png"
    if not source.exists():
        sys.exit(f"Нет варианта {source}")
    Image.open(source).save(SOURCE / f"{sheet_id}.png", optimize=True)
    icons([sheet_id])


def icons(only=None):
    for source in sorted(SOURCE.glob("*.png")):
        if only and source.stem not in only:
            continue
        im = Image.open(source).convert("RGBA")
        k = ICON / max(im.size)
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
        square = Image.new("RGBA", (ICON, ICON))  # квадрат: значок не тянется там, где у него квадратное место
        square.paste(im, ((ICON - im.width) // 2, (ICON - im.height) // 2))
        square.save(ICONS / f"recipe_{source.stem}.png", optimize=True)
        print(f"assets/ui/icons/recipe_{source.stem}.png")


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    one = commands.add_parser("draw")
    one.add_argument("id")
    one.add_argument("--only", default="")
    one.add_argument("--seed", type=int)
    one = commands.add_parser("take")
    one.add_argument("id")
    one.add_argument("variant")
    commands.add_parser("icons")
    args = parser.parse_args()
    if args.command == "draw":
        draw(args.id, args.only.upper(), args.seed)
    elif args.command == "take":
        take(args.id, args.variant.upper())
    else:
        icons()
