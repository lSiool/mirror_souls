"""Пути вне репозитория: ComfyUI и инструменты ИИ, Blender, загрузки (CLAUDE.md «Пути»).

На ноутбуке всё лежит на диске D: (D:\\AI, D:\\Blender, D:\\Downloads), на ПК — в ~/D (C:\\Users\\<имя>\\D\\…).
Корень выбирается сам; переопределить — переменными окружения MS_ROOT (общий корень), MS_AI_ROOT, MS_BLENDER,
MS_DOWNLOADS. В Blender-скриптах импорт: sys.path.insert(0, <tools>) или свой путь от __file__.
"""
import os
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


def _root() -> Path:
    env = os.environ.get("MS_ROOT")
    if env:
        return Path(env)
    if Path("D:/AI").is_dir():
        return Path("D:/")
    return Path.home() / "D"


ROOT = _root()
AI = Path(os.environ.get("MS_AI_ROOT") or ROOT / "AI")
BLENDER = Path(os.environ.get("MS_BLENDER") or ROOT / "Blender" / "blender.exe")
DOWNLOADS = Path(os.environ.get("MS_DOWNLOADS") or ROOT / "Downloads")
COMFY = AI / "ComfyUI_windows_portable"
COMFY_TOOLS = AI / "comfy_tools"
COMFY_OUTPUT = COMFY / "ComfyUI" / "output" / "mirror_souls"


if __name__ == "__main__":
    for name in ("REPO", "ROOT", "AI", "BLENDER", "DOWNLOADS", "COMFY", "COMFY_TOOLS"):
        p = globals()[name]
        print(f"{name:12} {p}  {'ok' if p.exists() else 'НЕТ'}")
