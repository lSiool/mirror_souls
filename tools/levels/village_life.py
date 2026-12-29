"""Живая деревня (GAME_DESIGN §8.3): земля для ходьбы, двери, места занятий и вещи у них — в трёх комнатах деревни.
Зовёт build_village.py. Кто здесь живёт и по какому распорядку — data/villagers/, что за занятия — VillagerActs.
Препятствия размечать не надо: VillageNav сам обходит всё, что стоит в комнате. Проверка — набор тестов village:
до каждого места и двери есть путь.
"""
import math

# Куда смотрит: угол по Y, +Z — к камере.
CAMERA, DEEP, RIGHT, LEFT = 0.0, 3.1416, 1.5708, -1.5708


class Life:
    """Узел VillageLife комнаты. parent — "AfterFire" там, где был пожар, иначе "Objects"."""

    def __init__(self, scene, parent, strips):
        self.s, self.at = scene, f"{parent}/VillageLife"
        for key in ("village_life", "village_nav", "village_spot", "village_door"):
            scene.ext[key] = ("Script", f"res://world/village/{key}.gd")
        scene.node("VillageLife", 'type="Node3D"', parent, ['script = ExtResource("village_life")'])
        rows = ", ".join(f'{{"x": Vector2({x0}, {x1}), "z": Vector2({z0}, {z1}), "y": Vector2({y0}, {y1})}}' for x0, x1, z0, z1, y0, y1 in strips)
        scene.node("Nav", 'type="Node3D"', self.at, ['script = ExtResource("village_nav")', f"strips = Array[Dictionary]([{rows}])"])
        for name in ("Spots", "Doors"):
            scene.node(name, 'type="Node3D"', self.at, [])
        self.count = {}

    def spot(self, act, x, z, turn=CAMERA, y=0.0, flag=None):
        """Место для одного: act — занятие, turn — куда лицом."""
        n = self.count[act] = self.count.get(act, 0) + 1
        name = "".join(part.title() for part in act.split("_")) + str(n)
        self.s.node(name, 'type="Marker3D"', f"{self.at}/Spots", [f"position = Vector3({x}, {y}, {z})", f"rotation = Vector3(0, {turn}, 0)",
                    'script = ExtResource("village_spot")', f'act = &"{act}"'] + ([f'need_flag = &"{flag}"'] if flag else []))

    def door(self, name, x, z, to=None, house=None, y=0.0, window=None):
        """Дверь: to — соседняя комната, house — дом; window — окно, где горит свет, пока хозяева дома (от двери)."""
        props = [f"position = Vector3({x}, {y}, {z})", 'script = ExtResource("village_door")']
        props += [f'leads_to = &"{to}"'] if to else []
        props += [f'house = &"{house}"'] if house else []
        props += [f"window = Vector3({window[0]}, {window[1]}, {window[2]})"] if window else []
        self.s.node(name, 'type="Marker3D"', f"{self.at}/Doors", props)


# --- Вещи у мест: примитивы, пока нет моделей ---

def bench(s, parent, name, x, z, y=0.0):
    s.box(parent, f"{name}Seat", (x, y + 0.42, z), (2.2, 0.1, 0.4), "wood")
    for i, dx in enumerate((-0.9, 0.9)):
        s.box(parent, f"{name}Leg{i}", (round(x + dx, 2), y + 0.2, z), (0.12, 0.4, 0.34), "wood_dark")


def chopping_block(s, parent, name, x, z, y=0.0):
    s.cyl(parent, f"{name}Block", (x, round(y + 0.25, 2), z), 0.26, 0.5, "wood", sides=10)
    s.box(parent, f"{name}Log", (x, round(y + 0.62, 2), z), (0.16, 0.26, 0.16), "wood_dark", rot=(0, 0.5, 0))


def log_stack(s, parent, name, x, z, y=0.0):
    for i, (dy, dz) in enumerate(((0.12, -0.13), (0.12, 0.13), (0.33, 0.0))):
        s.cyl(parent, f"{name}{i}", (x, round(y + dy, 2), round(z + dz, 2)), 0.12, 1.2, "wood", rot=(0, 0, 1.5708), sides=8)


def saw_horse(s, parent, name, x, z, y=0.0):
    for i, dx in enumerate((-0.6, 0.6)):
        s.box(parent, f"{name}Leg{i}", (round(x + dx, 2), y + 0.35, z), (0.1, 0.7, 0.5), "wood_dark")
    s.box(parent, f"{name}Plank", (x, y + 0.74, z), (2.0, 0.07, 0.24), "wood")


def tub(s, parent, name, x, z, y=0.0):
    s.box(parent, f"{name}Tub", (x, y + 0.27, z), (1.1, 0.54, 0.6), "wood")
    s.box(parent, f"{name}Water", (x, y + 0.55, z), (0.95, 0.02, 0.45), "iron")


# --- Комнаты ---

def street(s):
    d = "AfterFire"
    v = Life(s, d, ((-33.0, -14.0, -9.0, 0.9, 1.2, 1.2), (-14.0, -8.0, -2.2, 0.9, 1.2, 0.0), (-8.0, 33.0, -10.0, 0.9, 0.0, 0.0)))
    v.door("ToFarm", -32.4, -1.0, to="farmyard", y=1.2)
    v.door("ToSquare", 26.4, -0.1, to="village_square")
    v.door("HouseA", -17.3, -4.2, house="house_a", y=1.2, window=(-0.2, 3.6, -0.3))
    v.door("HouseB", -6.0, -5.8, house="house_b", window=(1.6, 3.4, -0.3))
    v.door("HouseD", 19.0, -6.8, house="house_d", window=(0.0, 3.2, -0.3))
    # На пригорке у поленницы героя — дрова
    chopping_block(s, d, "Chop", -15.6, -1.2, 1.2)
    v.spot("chop_wood", -16.3, -1.2, RIGHT, 1.2)
    v.spot("stack_wood", -23.4, -0.8, LEFT, 1.2)
    v.spot("watch", -21.5, -1.2, RIGHT, 1.2)
    # Внизу: верёвка с бельём у дома, лавка, пепелище, пилят у дальнего дома
    tub(s, d, "Wash", -1.6, -3.0)
    v.spot("wash", -1.6, -3.7, CAMERA)
    v.spot("hang", -5.4, -3.0, DEEP)
    v.spot("hang", -3.6, -3.0, DEEP)
    bench(s, d, "Bench", 4.0, -2.7)
    for x in (3.4, 4.6):
        v.spot("sit_bench", x, -2.5)
    v.spot("mourn", 11.0, -4.4, CAMERA)
    v.spot("rake_ash", 12.8, -3.2, LEFT)
    v.spot("rake_ash", -7.8, -4.4, LEFT)
    v.spot("play_stick", 8.4, -2.0, RIGHT)
    saw_horse(s, d, "Saw", 15.6, -4.6)
    v.spot("saw", 15.6, -5.3, CAMERA)
    v.spot("nail_plank", 17.2, -6.8, DEEP)
    v.spot("sweep", 20.4, -1.6, RIGHT)
    v.spot("sweep", 0.8, -1.2, LEFT)
    v.spot("watch", 30.0, -1.4, RIGHT)
    v.spot("watch", 1.4, -5.4, LEFT)


def square(s):
    d = "AfterFire"
    v = Life(s, d, ((-19.0, 19.0, -9.5, 0.9, 0.0, 0.0),))
    v.door("ToStreet", -17.5, -1.4, to="village_street")
    v.door("ToChapel", 18.2, -1.2, to="chapel_yard")
    v.door("HouseA", -13.0, -4.8, house="square_a", window=(1.6, 3.4, -0.3))
    v.door("HouseC", 13.5, -5.4, house="square_c", window=(1.7, 1.9, -0.2))
    # Колодец и корыто в другом конце: ведро несут через всю площадь
    v.spot("draw_water", -6.5, -1.6, LEFT)
    v.spot("draw_water", -10.6, -1.7, RIGHT)
    tub(s, d, "Trough", 16.3, -3.7)
    v.spot("pour_water", 15.3, -3.7, RIGHT)
    # Торговый навес
    s.box(d, "StallTable", (12.0, 0.45, -1.8), (2.8, 0.9, 0.7), "wood")
    v.spot("sell", 12.0, -2.6, CAMERA)
    v.spot("buy", 11.3, -1.0, DEEP)
    v.spot("buy", 12.8, -1.0, DEEP)
    # Статуя: перед ней молятся; лавка сбоку
    v.spot("pray", 3.0, -0.95, DEEP)
    v.spot("pray", 0.3, -2.2, RIGHT)
    bench(s, d, "Bench", 7.6, -3.0)
    for x in (7.0, 8.2):
        v.spot("sit_bench", x, -2.8)
    bench(s, d, "BenchWell", -13.0, -3.3)
    for x in (-13.6, -12.4):
        v.spot("sit_bench", x, -3.1)
    tub(s, d, "Wash", -5.2, -3.4)
    v.spot("wash", -5.2, -4.0, CAMERA)
    v.spot("hang", -2.6, -4.0, DEEP)
    v.spot("hang", -0.6, -4.0, DEEP)
    v.spot("rake_ash", -1.9, -2.7, LEFT)
    v.spot("play_stick", -1.2, -1.4, RIGHT)
    v.spot("play_stick", 6.0, -1.6, LEFT)
    v.spot("watch", 16.2, -1.6, RIGHT)
    v.spot("watch", -15.4, -2.6, LEFT)


def yard(s):
    d = "Decor"
    v = Life(s, "Objects", ((-32.0, 25.0, -7.0, 0.9, 0.0, 0.0),))
    v.door("ToSquare", -31.5, -1.2, to="village_square")
    v.door("ToForest", 24.1, -1.7, to="cemetery_gate")
    # Выжившие ночуют в часовне
    v.door("Chapel", -2.5, -0.35, house="chapel")
    # Костёр: сидят кругом, котёл сзади
    for i, (x, z) in enumerate(((16.9, -1.9), (20.1, -1.9), (17.1, -3.0))):
        s.cyl(d, f"CampSeat{i}", (x, 0.2, z), 0.24, 0.4, "wood", sides=10)
    v.spot("sit_fire", 16.9, -1.9, RIGHT)
    v.spot("sit_fire", 20.1, -1.9, LEFT)
    v.spot("sit_fire", 17.1, -3.0, 0.9)
    s.cyl(d, "Cauldron", (18.9, 0.35, -2.75), 0.32, 0.5, "iron", sides=12)
    v.spot("cook", 18.9, -3.5, CAMERA)
    # Дрова к костру
    chopping_block(s, d, "Chop", 22.6, -3.0)
    v.spot("chop_wood", 21.9, -3.0, RIGHT)
    log_stack(s, d, "CampLogs", 20.4, -3.6)
    v.spot("stack_wood", 20.4, -2.95, DEEP)
    v.spot("play_stick", 15.4, -3.4, RIGHT)
    v.spot("watch", 22.9, -1.6, RIGHT)
    v.spot("sweep", 14.6, -4.8, RIGHT)
    # Между травницей и часовней: молятся у дерева с оберегами, плотник сбивает щиты для лесов
    v.spot("pray", -7.4, -1.6, RIGHT)
    saw_horse(s, d, "Saw", -9.4, -2.6)
    v.spot("saw", -9.4, -3.3, CAMERA)
    v.spot("nail_plank", -8.2, -1.3, LEFT)
    v.spot("buy", -13.6, -0.8, DEEP, flag="herbalist_rescued")
    # У кузни
    v.spot("warm_hands", -22.4, -1.5, DEEP)
    v.spot("sweep", -26.4, -1.2, RIGHT)
    v.spot("watch", -29.8, -2.0, LEFT)
