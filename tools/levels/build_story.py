"""Полигон сюжета story_range (§9): всё, что даёт сюжетный инструментарий, в одной комнате —
странник с диалогом и необратимым выбором (Npc.timeline, Story.choose), мир, который на выбор отвечает
(FlagShown: тайник появляется, костёр гаснет), катсцена без кода (StoryScene: камера на статую, строки,
диалог, пропуск). Как этим пользоваться — docs/STORY_TOOLKIT.md. Комната тестовая: вход с тестовой
карты (F4), по ней ходит набор tests/suites/story_suite.gd.
Запуск из корня проекта: python tools/levels/build_story.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from scenery import Scene  # noqa: E402
import backdrop as bd  # noqa: E402

G, D, O = "Geometry", "Decor", "Objects"
DUSK = {"bg": (0.035, 0.04, 0.06), "amb": (0.34, 0.37, 0.46), "amb_e": 0.4, "fog": (0.13, 0.14, 0.18), "fog_d": 0.018}
LEFT, RIGHT = -30.0, 40.0
GAVE, KEPT = "choice_stranger_gave", "choice_stranger_kept"


def story_range():
    s = Scene("StoryRange", "story_range", RIGHT - LEFT, DUSK)
    s.use("npc", "Script", "res://world/common/npc.gd")
    s.wall("WallLeft", (LEFT - 0.5, 8.0, 0), (1, 30, 4.4))
    s.wall("WallRight", (RIGHT + 0.5, 8.0, 0), (1, 30, 4.4))
    s.box(G, "Ground", ((LEFT + RIGHT) / 2, -2.0, 0), (RIGHT - LEFT + 11.0, 4.0, 4.4), "stone", True)
    # Странник у костра: диалог с выбором. Реплики lines — запасные, при таймлайне не звучат.
    s.npc("Stranger", -14.0, 0.0, "Странник", ["…"], (0.34, 0.3, 0.24), ['timeline = &"range_stranger"'])
    s.box(D, "StrangerLog", (-14.6, 0.2, -1.3), (1.8, 0.4, 0.5), "wood_dark")
    # Мир отвечает на выбор со следующего захода в комнату (FlagShown смотрит флаг при загрузке).
    s.box(D, "StashStone", (-10.0, 0.7, -1.4), (1.6, 1.4, 1.0), "stone_dark")
    s.flag_shown("Stash", O, GAVE)
    s.instance("StashChest", f"{O}/Stash", "chest", ["position = Vector3(-10, 0, -0.4)", "reward = 80", 'flag_id = &"story_range_stash"'])
    s.flag_shown("CampLit", D, KEPT, when_set=False)
    s.light(f"{D}/CampLit", "CampGlow", (-15.6, 0.9, 0.4), (1.0, 0.62, 0.3), 1.4, 7.0)
    s.box(f"{D}/CampLit", "CampEmbers", (-15.6, 0.12, -0.2), (0.7, 0.24, 0.7), "wood_dark")
    s.flag_shown("CampCold", D, KEPT)
    s.box(f"{D}/CampCold", "CampAsh", (-15.6, 0.05, -0.2), (0.9, 0.1, 0.9), "stone_dark")
    s.note("StrangerSign", -20.0, 0.0, "Выбор", [
        "«У костра сидит путник. Что ты ему ответишь — запомнится навсегда: передумать нельзя.",
        "Уйди и вернись: место будет другим. Поделился — у камня ждёт тайник. Отказал — костёр остыл.»"])
    # Катсцена без кода: герой подходит к статуе — камера уходит на неё, строки, голос.
    s.box(D, "StatueBase", (16.0, 0.3, -1.4), (2.4, 0.6, 1.6), "stone_dark")
    s.box(D, "StatueBody", (16.0, 2.2, -1.4), (1.0, 3.2, 0.8), "stone")
    s.box(D, "StatueHead", (16.0, 4.2, -1.4), (0.7, 0.7, 0.7), "stone")
    s.marker("StatueLook", (16.0, 2.4, 0.0))
    s.story_scene("StatueScene", (11.0, 0.0, 0.0), "range_statue", ["Камень смотрит на тебя.", "И, кажется, дышит."],
                  played="story_range_statue", look_at="../../Spawns/StatueLook", zoom=1.3, timeline="range_statue")
    s.note("StatueSign", 6.0, 0.0, "Сцена", [
        "«Дальше — сцена: управление заберут, камера уйдёт к статуе. Удержи «взаимодействие» — пропустишь.",
        "Пропущенная сцена оставляет мир таким же, как досмотренная.»"])
    k = bd.Kit(s)
    k.sky(LEFT, RIGHT, (0.03, 0.035, 0.055), (0.17, 0.18, 0.23))
    k.far_ground(LEFT, RIGHT)
    k.mountains(LEFT - 60, RIGHT + 60, -72, -1, 14, 30)
    k.firs(LEFT - 40, RIGHT + 40, -40, -52, 10, 18)
    k.haze(LEFT, RIGHT, 3, -20, 10, DUSK["fog"], 0.35)
    k.haze(LEFT, RIGHT, 6, -38, 22, DUSK["fog"], 0.5)
    k.near_ground(LEFT, RIGHT)
    k.path_light(LEFT, RIGHT, 0.0, (0.06, 0.07, 0.09))
    s.lantern_post(D, "Lamp", -25.0, -1.2)
    s.light(D, "StatueLight", (16.0, 4.6, 1.4), (0.7, 0.78, 0.9), 0.9, 10.0)
    s.shard("MirrorShard", -26.0, 0.0)
    s.marker("PlayerStart", (-28.0, 0.1, 0))
    Path("world/rooms/story_range.tscn").write_text(s.text(), encoding="utf-8")


story_range()
