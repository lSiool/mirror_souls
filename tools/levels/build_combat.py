"""Полигоны боевых механик. combat_range (§6, §8.14): комната-западня с приманкой и волнами врагов, дальше — мимик.
frost_range (§8.2): холодная комната — от костра к костру. Комнаты тестовые — попасть в них можно с тестовой карты
(F4, осколок полигона); по ним ходят наборы tests/suites/ (trap_room, mimic, climate).
Запуск из корня проекта: python tools/levels/build_combat.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from scenery import Scene  # noqa: E402
import backdrop as bd  # noqa: E402

G, D = "Geometry", "Decor"
DUSK = {"bg": (0.035, 0.04, 0.06), "amb": (0.34, 0.37, 0.46), "amb_e": 0.4, "fog": (0.13, 0.14, 0.18), "fog_d": 0.018}
LEFT, RIGHT = -30.0, 60.0
# Зал-западня: стены тумана встают на краях зала, приманка — посреди.
HALL_L, HALL_R = -12.0, 12.0


def combat_range():
    s = Scene("CombatRange", "combat_range", RIGHT - LEFT, DUSK)
    s.wall("WallLeft", (LEFT - 0.5, 8.0, 0), (1, 30, 4.4))
    s.wall("WallRight", (RIGHT + 0.5, 8.0, 0), (1, 30, 4.4))
    s.box(G, "Ground", ((LEFT + RIGHT) / 2, -2.0, 0), (RIGHT - LEFT + 11.0, 4.0, 4.4), "stone", True)
    # Зал: колонны на краях (там встанет туман), у задней стены — укрытия. Приманка — сундук на помосте.
    for i, x in enumerate((HALL_L, HALL_R)):
        s.box(D, f"HallPost{i}", (x, 3.0, -1.9), (0.6, 6.0, 0.6), "stone_dark")
    s.box(D, "HallBeam", (0.0, 6.2, -1.9), (HALL_R - HALL_L + 0.6, 0.4, 0.6), "stone_dark")
    s.box(D, "Dais", (0.0, 0.06, -0.6), (2.4, 0.12, 1.8), "stone_dark")
    s.chest("BaitChest", (0.0, 0.12, -0.8), 60, "")
    # Первая волна — крысы из груд костей, вторая — мародёры из гробов.
    s.ambush("Bones0", (-7.0, 0.0, 0.0), "TrapRat0", "rat", cover=2, held=True)
    s.ambush("Bones1", (7.0, 0.0, 0.0), "TrapRat1", "rat", cover=2, held=True)
    s.ambush("Coffin0", (-9.5, 0.0, 0.0), "TrapHeavy", "bandit_heavy", cover=0, held=True)
    s.ambush("Coffin1", (9.5, 0.0, 0.0), "TrapKnife", "bandit_knife", cover=0, held=True)
    s.chest("RewardChest", (4.0, 0.0, -0.8), 150, "", ("tempered_glass",))
    s.trap_room("TrapRoom", (0.0, 0.0, 0.0), HALL_L, HALL_R, [["Bones0", "Bones1"], ["Coffin0", "Coffin1"]],
                bait="BaitChest", reward="RewardChest")
    s.note("TrapSign", HALL_L - 4.0, 0.0, "Западня", [
        "«Сундук стоит посреди пустого зала, а у стен — гробы и груды костей. Никто не оставляет добро без присмотра.",
        "Откроешь — выходы затянет туманом, и они полезут: сперва мелочь, потом те, кто в гробах. Положи всех — туман уйдёт.»"])
    # Мимик: два сундука рядом — настоящий и тот, у которого крышка «дышит», а замок тусклый.
    s.box(D, "StashShelf", (33.0, 0.06, -0.6), (7.0, 0.12, 1.8), "stone_dark")
    s.chest("HonestChest", (31.0, 0.12, -0.8), 40, "")
    s.mimic("Mimic", (35.0, 0.12, 0.0), 120, items=("tempered_glass",), first=True)
    s.note("MimicSign", 27.0, 0.0, "Два сундука", [
        "«Один из них дышит. Присмотрись к крышке — и к замку: у честного сундука он блестит.",
        "Не уверен — ударь издали. Сундук только стукнет, а тот, другой, взвоет и раскроется раньше времени.»"])
    # Фон: двор на закате.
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
    s.light(D, "HallLight", (0.0, 3.2, 1.2), (0.85, 0.8, 0.7), 0.9, 12.0)
    s.light(D, "StashLight", (33.0, 2.6, 1.4), (0.9, 0.8, 0.6), 0.9, 9.0)
    s.shard("MirrorShard", -26.0, 0.0)
    s.marker("PlayerStart", (-28.0, 0.1, 0))
    Path("world/rooms/combat_range.tscn").write_text(s.text(), encoding="utf-8")


FROST = {"bg": (0.05, 0.06, 0.08), "amb": (0.5, 0.56, 0.66), "amb_e": 0.5, "fog": (0.42, 0.47, 0.55), "fog_d": 0.03}
FROST_L, FROST_R = -30.0, 40.0


def frost_range():
    """Холод: выносливость возвращается медленнее; у костра герой согревается, тепло держится полминуты."""
    s = Scene("FrostRange", "frost_range", FROST_R - FROST_L, FROST, sun_color=(0.7, 0.8, 0.95), sun_energy=0.35)
    s.climate("cold")
    s.wall("WallLeft", (FROST_L - 0.5, 8.0, 0), (1, 30, 4.4))
    s.wall("WallRight", (FROST_R + 0.5, 8.0, 0), (1, 30, 4.4))
    s.box(G, "Ground", ((FROST_L + FROST_R) / 2, -2.0, 0), (FROST_R - FROST_L + 11.0, 4.0, 4.4), "stone", True)
    # Два костра: от первого до второго — 26 м холода, перебежка с запасом тепла.
    s.warm_zone("CampNear", (-16.0, 0.0, 0.0))
    s.warm_zone("CampFar", (10.0, 0.0, 0.0))
    s.enemy("FrostRat", "rat", (26.0, 0.0, 0.0))
    s.note("FrostSign", -22.0, 0.0, "Стужа", [
        "«На холоде руки не слушаются: выдохся — отдышишься не скоро. Не дерись замёрзшим.",
        "Постой у костра — тепло уйдёт с тобой и продержится с полминуты. Дальше — следующий костёр.»"])
    k = bd.Kit(s)
    k.sky(FROST_L, FROST_R, (0.05, 0.06, 0.09), (0.3, 0.34, 0.42))
    k.far_ground(FROST_L, FROST_R)
    k.mountains(FROST_L - 60, FROST_R + 60, -72, -1, 18, 36)
    k.haze(FROST_L, FROST_R, 3, -20, 10, FROST["fog"], 0.4)
    k.haze(FROST_L, FROST_R, 6, -38, 22, FROST["fog"], 0.55)
    k.near_ground(FROST_L, FROST_R)
    k.path_light(FROST_L, FROST_R, 0.0, (0.1, 0.12, 0.15))
    s.shard("MirrorShard", -26.0, 0.0)
    s.marker("PlayerStart", (-28.0, 0.1, 0))
    Path("world/rooms/frost_range.tscn").write_text(s.text(), encoding="utf-8")


combat_range()
frost_range()
