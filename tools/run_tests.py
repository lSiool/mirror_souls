#!/usr/bin/env python3
"""Запуск тестов проекта: разбор скриптов, проверки-сцены и наборы tests/suites/*_suite.gd.

Каждый набор — свой процесс Godot со своим пределом времени, так что ошибка в одном не вешает
остальные. Из корня проекта:

    python tools/run_tests.py                 всё быстрое: разбор скриптов, проверки, наборы
    python tools/run_tests.py --ui            только интерфейс: меню, настройки, места сохранения
    python tools/run_tests.py --only save     один набор (можно несколько: --only save tokens)
    python tools/run_tests.py --part forest   одна часть сквозного теста: место игры (можно несколько)
    python tools/run_tests.py --changed       части мест, чьи комнаты изменены, и наборы, где они есть
    python tools/run_tests.py --legacy        всё быстрое и все части сквозного теста
    python tools/run_tests.py --jobs 4        наборы в несколько процессов
    python tools/run_tests.py --list          что есть

Интерфейс (tests/suites/ui/) идёт отдельно: без --ui его не гоняют ни быстрый запуск, ни --legacy.
Godot ищется так: --godot, переменная GODOT, обычные места (Windows автора, /opt/godot в облаке), PATH.
Логи — в папке --logs (по умолчанию <temp>/oskolki_tests). Код выхода 0 — всё прошло.
Только стандартная библиотека.
"""
import argparse
import concurrent.futures
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

GODOT_PLACES = [
    "/c/Program Files/Godot/Godot.exe",
    "C:/Program Files/Godot/Godot.exe",
    "/opt/godot/Godot_v4.7.2-stable_linux.x86_64",
]

# Проверки-сцены: имя → (сцена, признак успеха в выводе, предел в секундах). Сцены, которой ещё
# нет в дереве, в списке нет: проверки добавляются вместе со своей механикой.
CHECKS = {
    "scripts": ("res://tools/check_scripts.tscn", r"^SCRIPTS: OK", 180),
    "enemies": ("res://tools/check_enemies.tscn", r"^ENEMIES: OK", 180),
}
SMOKE = os.path.join(ROOT, "tests", "smoke_test.gd")
PART_LIMIT = 900
# Постоянный шаг: кадр — всегда 1/60 с игры, и без картинки они считаются подряд, не дожидаясь настоящих часов —
# в 5–10 раз быстрее и одинаково на любой машине. Музыка и фон звучат по настоящим часам — их наборам шаг не годится.
STEADY = ["--fixed-fps", "60"]
REAL_TIME = {"suite:music", "suite:ambience"}
SUITE_LIMIT = 420  # сторож самого набора (time_limit) срабатывает раньше; это — на зависший процесс
BAD_LINE = re.compile(r"FAIL|SCRIPT ERROR|ERROR скрипт|TIMEOUT|BROKEN|Parse Error")


def find_godot(given):
    for place in [given, os.environ.get("GODOT")] + GODOT_PLACES:
        if place and os.path.isfile(place):
            return place
    for name in ("godot", "godot4", "Godot.exe"):
        found = shutil.which(name)
        if found:
            return found
    sys.exit("Не найден Godot: укажите --godot или переменную GODOT")


def suites(folder=""):
    """Наборы: имя → файл. Игра — tests/suites, интерфейс — suites("ui")."""
    found = sorted(glob.glob(os.path.join(ROOT, "tests", "suites", folder, "*_suite.gd")))
    return {os.path.basename(path)[: -len("_suite.gd")]: path for path in found}


def parts():
    """Части сквозного теста: имя → его текст (PARTS и функции <имя>_tour в tests/smoke_test.gd)."""
    with open(SMOKE, encoding="utf-8") as file:
        text = file.read()
    table = text[text.index("const PARTS"):]
    names = re.findall(r'&"(\w+)":', table[: table.index("}")])
    bodies = dict(re.findall(r"^func (\w+)_tour\(\) -> void:\n(.*?)(?=^func |\Z)", text, re.S | re.M))
    return {name: bodies[name] for name in names}


def changed_rooms():
    """Комнаты, изменённые с последнего пуша, задетые файлы вне комнат, от которых зависят правила игры, и задет ли интерфейс."""
    def git(*args):
        return subprocess.run(["git", "-C", ROOT] + list(args), capture_output=True, text=True, encoding="utf-8").stdout.splitlines()
    files = set(git("diff", "--name-only", "@{upstream}")) | set(git("ls-files", "--others", "--exclude-standard"))
    rooms = {os.path.basename(f)[:-5] for f in files if f.startswith("world/rooms/") and f.endswith(".tscn")}
    rules = sorted(f for f in files if f.endswith((".gd", ".tres")) and f.startswith(("actors/", "combat/", "systems/", "data/")))
    screens = any(f.startswith(("ui/", "assets/ui/", "systems/save/", "systems/settings", "systems/key_bindings", "tests/suites/ui/"))
                  for f in files)
    return rooms, rules, screens


def checks():
    return [name for name, (scene, _, _) in CHECKS.items()
            if os.path.isfile(os.path.join(ROOT, scene[len("res://"):]))]


def run_one(godot, logs, label, scene, good, limit, user_args=()):
    """Один процесс Godot. Возвращает (label, прошёл, секунды, строка итога, путь к логу)."""
    log = os.path.join(logs, label.replace(":", "_") + ".log")
    steady = [] if label in REAL_TIME else STEADY
    cmd = [godot, "--headless"] + steady + ["--path", ROOT, scene]
    if user_args:
        cmd += ["--"] + list(user_args)
    began = time.time()
    hung = False
    with open(log, "w", encoding="utf-8", errors="replace") as out:
        try:
            code = subprocess.run(cmd, stdout=out, stderr=subprocess.STDOUT, timeout=limit).returncode
        except subprocess.TimeoutExpired:
            code, hung = -1, True
    took = time.time() - began
    with open(log, encoding="utf-8", errors="replace") as text:
        lines = text.read().splitlines()
    passed = code == 0 and any(re.search(good, line) for line in lines)
    # Скрипт не разобрался или упал — проверки после него не шли, хотя в итоге может стоять PASS.
    broken = any(line.startswith("SCRIPT ERROR") for line in lines)
    passed = passed and not broken
    verdict = [line for line in lines if re.match(r"^(RESULT|SCRIPTS|ENEMIES):", line)]
    if hung:
        summary = "процесс не вышел за %d с" % limit
    elif verdict:
        summary = verdict[-1] + (", но есть SCRIPT ERROR" if broken else "")
    else:
        summary = "итога нет, код выхода %d" % code
    return label, passed, took, summary, log


def show(result):
    label, passed, took, summary, log = result
    print("%s  %-22s %5.0f с  %s" % ("OK  " if passed else "FAIL", label, took, summary), flush=True)
    if passed:
        return
    with open(log, encoding="utf-8", errors="replace") as text:
        bad = [line for line in text.read().splitlines() if BAD_LINE.search(line)]
    for line in bad[:25]:
        print("        " + line.strip()[:200])
    print("        лог: " + log, flush=True)
    if os.environ.get("GITHUB_ACTIONS"):
        # Аннотация видна в сводке прогона всем, а журнал CI — только после входа в GitHub.
        text = "%0A".join([summary] + [line.strip()[:200] for line in bad[:10]]).replace("\r", "")
        print("::error title=%s::%s" % (label.replace(":", " "), text), flush=True)


def main():
    parser = argparse.ArgumentParser(description="Тесты «Осколков»: разбор скриптов, проверки, наборы")
    parser.add_argument("--only", nargs="+", metavar="ИМЯ", help="только эти наборы (без проверок-сцен)")
    parser.add_argument("--ui", action="store_true", help="только интерфейс: tests/suites/ui")
    parser.add_argument("--part", nargs="+", metavar="МЕСТО", default=[], help="только эти части сквозного теста")
    parser.add_argument("--changed", action="store_true", help="только то, где есть изменённые комнаты")
    parser.add_argument("--legacy", action="store_true", help="ещё и все части сквозного теста")
    parser.add_argument("--jobs", type=int, default=1, help="сколько наборов гонять сразу")
    parser.add_argument("--godot", help="путь к Godot")
    parser.add_argument("--logs", default=os.path.join(tempfile.gettempdir(), "oskolki_tests"))
    parser.add_argument("--list", action="store_true", help="показать наборы и выйти")
    args = parser.parse_args()

    game, screens = suites(), suites("ui")
    known = {**game, **screens}
    places = parts()
    if args.list:
        print("проверки: " + ", ".join(checks()))
        print("наборы:   " + ", ".join(game))
        print("интерфейс: " + ", ".join(screens))
        print("части:    " + ", ".join(places))
        return 0
    wanted = args.only or ([] if args.part else list(screens if args.ui else game))
    tours = list(places) if args.legacy else args.part
    if args.changed:
        rooms, rules, screens_met = changed_rooms()
        if rules:
            print("Задеты правила игры (%s…) — нужен --legacy." % ", ".join(rules[:3]))
        met = lambda text: any('&"%s"' % room in text for room in rooms)
        tours = [name for name, text in places.items() if met(text)]
        wanted = []
        for name, path in known.items():
            with open(path, encoding="utf-8") as file:
                if met(file.read()) or (screens_met and name in screens):
                    wanted.append(name)
        print("Комнаты: %s → %s" % (", ".join(sorted(rooms)) or "нет", ", ".join(wanted + tours) or "ничего"))
    lost = [name for name in tours if name not in places]
    if lost:
        sys.exit("Нет частей: %s. Есть: %s" % (", ".join(lost), ", ".join(places)))
    missing = [name for name in wanted if name not in known]
    if missing:
        sys.exit("Нет наборов: %s. Есть: %s" % (", ".join(missing), ", ".join(known)))

    godot = find_godot(args.godot)
    os.makedirs(args.logs, exist_ok=True)
    results = []

    # Разбор скриптов — первым и отдельно: с ошибкой разбора наборы только зря ждут своего сторожа.
    if not args.only and not args.part:
        for name in checks():
            scene, good, limit = CHECKS[name]
            results.append(run_one(godot, args.logs, "check:" + name, scene, good, limit))
            show(results[-1])
        if not all(result[1] for result in results):
            print("\nПроверки не прошли — наборы не запускались.")
            return 1

    jobs = [("suite:" + name, "res://tests/run_suite.tscn", r"^RESULT: PASS", SUITE_LIMIT, ("suite=" + name,))
            for name in wanted]
    jobs += [("part:" + name, "res://tests/smoke_test.tscn", r"^RESULT: PASS", PART_LIMIT, ("part=" + name,)) for name in tours]
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        futures = [pool.submit(run_one, godot, args.logs, *job) for job in jobs]
        for future in concurrent.futures.as_completed(futures):
            results.append(future.result())
            show(results[-1])

    failed = [result[0] for result in results if not result[1]]
    total = sum(result[2] for result in results)
    print("\n%s: %d из %d, %.0f с" % ("ПРОШЛО" if not failed else "НЕ ПРОШЛО",
                                      len(results) - len(failed), len(results), total))
    if failed:
        print("упали: " + ", ".join(failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
