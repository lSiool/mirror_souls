"""Деревня героя и часовня (graybox по art/concepts/locations): хижина, улица, дом, площадь, двор часовни, часовня;
мышь и оборотень. Лес — build_forest.py, враги леса и босс — build_enemies.py.
Запуск из корня проекта: python tools/levels/build_village.py
"""
import json
import math
import random
import zlib
from pathlib import Path

import backdrop as bd
import village_life
from scenery import SURFACES, surface_material, surface_textures
from scenery import ladder_props, save_room

MATS = {
    "mud": (0.2, 0.17, 0.15), "stone": (0.27, 0.27, 0.29), "stone_dark": (0.15, 0.15, 0.17),
    "wood": (0.25, 0.17, 0.11), "wood_dark": (0.12, 0.09, 0.07), "thatch": (0.2, 0.16, 0.13),
    "plaster": (0.3, 0.27, 0.23), "iron": (0.09, 0.09, 0.1), "cloth": (0.1, 0.09, 0.12),
    "bedding": (0.36, 0.33, 0.27), "statue": (0.3, 0.32, 0.36), "fir": (0.07, 0.09, 0.11), "earth_dark": (0.05, 0.045, 0.05), "char": (0.035, 0.03, 0.03), "rotten": (0.34, 0.27, 0.17), "fur": (0.09, 0.075, 0.07), "garlic": (0.72, 0.68, 0.58),
    "planks": (0.22, 0.155, 0.105), "boards": (0.17, 0.13, 0.1), "ashlar": (0.24, 0.24, 0.265), "flagstones": (0.2, 0.2, 0.215),
    "stone_trim": (0.25, 0.25, 0.28), "wax": (0.7, 0.62, 0.48),
    "wood_v": (0.25, 0.17, 0.11), "wood_dark_v": (0.12, 0.09, 0.07),   # стойки: волокно вдоль, ставит box()
}
GLOW = {"window": ((1.0, 0.6, 0.25), 2.0), "fire": ((1.0, 0.45, 0.12), 4.0), "moonpane": ((0.3, 0.42, 0.66), 0.55), "stained_blue": ((0.1, 0.2, 0.48), 0.9), "stained_dim": ((0.13, 0.15, 0.3), 0.35), "stained_red": ((0.6, 0.12, 0.1), 1.0), "stained_gold": ((0.75, 0.5, 0.16), 1.0)}

BURN = {"bg": (0.07, 0.022, 0.012), "amb": (0.62, 0.36, 0.26), "amb_e": 0.3, "fog": (0.26, 0.085, 0.035), "fog_d": 0.015}
BURN_IN = {"bg": (0.0, 0.0, 0.0), "amb": (0.6, 0.35, 0.22), "amb_e": 0.3, "fog": (0.03, 0.012, 0.006), "fog_d": 0.004}


WASHLINE = 4.4      # ширина модели белья на верёвке, м (tools/props/village/sizes.json)


# Модели из конвейера ComfyUI → TRELLIS.2 (docs/ART_PIPELINE.md). В файле ~1 м; числа — glb_bounds.py:
# низ модели (min y), высота, центр по x и z.
PROPS = {
    "barrel": ("res://assets/props/barrel/prop_barrel.glb", -0.5, 1.0, 0.0, 0.0),
    "woodpile": ("res://assets/props/woodpile/prop_woodpile.glb", -0.307, 0.615, 0.0, 0.008),
    "cartwheel": ("res://assets/props/cartwheel/prop_cartwheel.glb", -0.5, 1.0, 0.0, 0.003),
    "haystack": ("res://assets/props/haystack/prop_haystack.glb", -0.358, 0.745, -0.002, -0.002),
    "fence": ("res://assets/props/fence/prop_fence.glb", -0.458, 0.916, 0.0, 0.01),
    "deadtree": ("res://assets/props/deadtree/prop_deadtree.glb", -0.496, 0.986, 0.002, -0.01),
    "house_hut": ("res://assets/props/house_hut/prop_house_hut.glb", -0.427, 0.856, 0.002, 0.0),
    "house_twostorey": ("res://assets/props/house_twostorey/prop_house_twostorey.glb", -0.496, 0.994, -0.007, 0.002),
    "house_narrow": ("res://assets/props/house_narrow/prop_house_narrow.glb", -0.492, 0.991, 0.008, -0.003),
    "glass_furnace": ("res://assets/props/glass_furnace/prop_glass_furnace.glb", -0.488, 0.975, 0.0, -0.001),
    "glass_rack": ("res://assets/props/glass_rack/prop_glass_rack.glb", -0.5, 1.0, 0.001, 0.0),
    "glass_counter": ("res://assets/props/glass_counter/prop_glass_counter.glb", -0.339, 0.681, 0.0, 0.001),
    "glass_table": ("res://assets/props/glass_table/prop_glass_table.glb", -0.278, 0.554, 0.0, 0.0),
    "stool": ("res://assets/props/stool/prop_stool.glb", -0.366, 0.733, 0.0, 0.0),
    # шесть склянок в ряд (узлы Flask1…6), дно в нуле; высота — самой высокой
    "glassworks_house": ("res://assets/props/glassworks_house/prop_glassworks_house.glb", -0.466, 0.93, 0.0, 0.0),
    # часовня (модель автора из Tripo, tools/props/chapel/fix_chapel.py): низ в нуле, высота 1, фасад к камере
    "chapel": ("res://assets/props/chapel/prop_chapel.glb", 0.0, 1.0, 0.0, 0.0),
    "flasks": ("res://assets/props/flasks/prop_flasks.glb", 0.0, 0.26, 0.386, 0.0),
}


# Кузня часовни (tools/props/smith, docs/characters/npcs/chapel_smith.md): имя → середина низа, высота и ширина в файле.
SMITHY = {
    "house": ((0.0, 0.0, 0.075), 0.683, 1.0), "forge": ((-0.0015, -0.5, 0.0), 1.001, 0.653), "trough": ((0.0005, -0.257, -0.001), 0.516, 0.999),
    "block": ((-0.001, -0.329, 0.002), 0.657, 0.996), "anvil": ((0.0, -0.216, 0.0), 0.435, 1.0), "table": ((0.0, -0.273, 0.0005), 0.544, 0.588),
    "helmet": ((0.0, -0.437, 0.0), 0.871, 1.0), "hammer": ((0.0, -0.5, 0.0), 1.0, 0.362), "toolbeam": ((0.0005, -0.349, 0.0005), 0.699, 1.001),
    "barrel": ((0.0, -0.5, 0.0), 0.78, 0.75), "short": ((0.0, -0.499, 0.0), 0.998, 0.22), "long": ((0.0, -0.5, 0.0), 1.0, 0.218),
    "spear": ((0.0, -1.311, 0.0), 1.811, 0.204), "shield": ((0.0, -0.501, 0.0), 1.001, 1.0), "sword": ((0.0005, -0.119, 0.0), 0.239, 0.999),
    "grindstone": ((0.0, 0.0, 0.0), 0.904, 1.0),
}

# Дома-модели: поворот, при котором фронтон смотрит в камеру (огонь крыши рассчитан на фронтон, FireSpot.roof),
# карниз и конёк — доли высоты модели (конёк — верх кровли, не трубы: иначе огонь висит над крышей), ширина кровли,
# глубина и сдвиг конька от середины модели — в единицах файла. Сняты с самих моделей: python tools/levels/roof_shape.py
HOUSES = {
    "house_hut": (math.pi, 0.4, 0.93, 0.92, 0.996, 0.0),
    "house_twostorey": (math.pi / 2, 0.585, 0.91, 0.645, 0.934, 0.0),
    "house_narrow": (math.pi, 0.545, 0.855, 0.53, 0.589, 0.045),
}
HOUSE_DEPTH = 3.6  # как у прежней крыши-примитива: дом не подходит к плоскости героя


class Scene:
    def __init__(self, name, room_id, width, center, env, sun_color, sun_energy, burn=None):
        self.name, self.room_id, self.width, self.center = name, room_id, width, center
        self.env, self.sun_color, self.sun_energy, self.burn = env, sun_color, sun_energy, burn
        self.nodes, self.subs, self.used = [], [], set()
        self.editable = []       # экземпляры, у детей которых заданы свои свойства
        self.meshes = 0
        self.ext = {"room": ("Script", "res://world/rooms/room.gd"), "door": ("Script", "res://world/common/room_door.gd"),
                    "pickup": ("Script", "res://world/common/item_pickup.gd"), "origin_gear": ("Script", "res://world/common/origin_gear.gd"), "ladder": ("Script", "res://world/common/ladder.gd"),
                    "intro": ("Script", "res://world/rooms/hut_intro.gd"), "rat": ("PackedScene", "res://actors/enemies/rat.tscn"),
                    "bat": ("PackedScene", "res://actors/enemies/bat.tscn"), "smith": ("PackedScene", "res://actors/enemies/blacksmith.tscn"),
                    "shard": ("PackedScene", "res://world/checkpoints/mirror_shard.tscn"),
                    "fire": ("Script", "res://world/common/fire_spot.gd"), "bgscene": ("Script", "res://world/common/background_scene.gd"),
                    "ambience": ("Script", "res://world/common/burning_ambience.gd"), "npc": ("Script", "res://world/common/npc.gd"),
                    "sayline": ("Script", "res://world/common/say_line.gd"),
                    "mainmirror": ("Script", "res://world/common/main_mirror.gd"), "squareevent": ("Script", "res://world/rooms/square_event.gd"),
                    "wolf": ("PackedScene", "res://actors/enemies/werewolf.tscn"), "glass": ("PackedScene", "res://world/glass/glass_surface.tscn"),
                    "chest": ("PackedScene", "res://world/chest/chest.tscn")}

    def prop(self, parent, name, key, bottom, height, rot=None, depth=1.0):
        """Модель из PROPS дном в точку bottom, высотой height (м). rot — поворот по Y (рад), по умолчанию — от имени;
        depth — сплющить по глубине мира Z (деревья и дома не должны дотягиваться до плоскости героя). Базис в .tscn — по строкам."""
        path, y0, h0, cx, cz = PROPS[key]
        self.ext[key] = ("PackedScene", path)
        if rot is None:
            rot = (zlib.crc32(name.encode()) % 360) * math.pi / 180
        k, c, sn = height / h0, math.cos(rot), math.sin(rot)
        rows = ((c * k, 0.0, sn * k), (0.0, k, 0.0), (-sn * k * depth, 0.0, c * k * depth))
        local = (cx, y0, cz)
        origin = [bottom[i] - sum(rows[i][j] * local[j] for j in range(3)) for i in range(3)]
        vals = ", ".join(f"{v:.4f}".rstrip("0").rstrip(".") if v else "0" for row in rows for v in row)
        org = ", ".join(f"{v:.3f}" for v in origin)
        self.nodes.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("{key}")]\ntransform = Transform3D({vals}, {org})')

    def thing(self, parent, name, key, at, turn=0.0, scale=1.0, tilt=0.0):
        """Бытовая вещь из assets/props/village (tools/props/village): модель в метрах, середина низа — в точку at.
        turn — поворот по Y, tilt — крен, в градусах."""
        self.ext[f"v_{key}"] = ("PackedScene", f"res://assets/props/village/prop_{key}.glb")
        a, b = math.radians(turn), math.radians(tilt)
        ca, sa, cb, sb = math.cos(a) * scale, math.sin(a) * scale, math.cos(b), math.sin(b)
        rows = (ca * cb, -ca * sb, sa, scale * sb, scale * cb, 0.0, -sa * cb, sa * sb, ca)
        self.nodes.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("v_{key}")]\n'
                          f'transform = Transform3D({", ".join(f"{v + 0.0:.4f}" for v in rows)}, {", ".join(f"{v:.3f}" for v in at)})')

    def candles(self, parent, name, key, at, turn=0.0, energy=1.2, rng=5.0):
        """Подсвечник или люстра с живыми огоньками: фитили — из рецепта модели."""
        self.thing(parent, name, key, at, turn)
        with open(f"assets/props/village/prop_{key}_materials.json", encoding="utf-8") as f:
            wicks = json.load(f)["flames"]
        self.flames(f"{parent}/{name}", "Flames", (0, 0, 0), wicks, energy, rng)

    def flames(self, parent, name, at, wicks, energy=1.2, rng=5.0):
        """Огоньки свечей (CandleFlames): wicks — фитили от точки at."""
        self.ext["candle_flames"] = ("Script", "res://world/common/candle_flames.gd")
        self.node(name, 'type="Node3D"', parent, [f"position = Vector3({at[0]}, {at[1]}, {at[2]})", 'script = ExtResource("candle_flames")',
                  f"wicks = PackedVector3Array({', '.join(str(v) for wick in wicks for v in wick)})", f"light_energy = {energy}", f"light_range = {rng}"])

    def smithy(self, parent, name, key, at, scale, turn=(0, 0, 0), mid=False, tall=1.0):
        """Предмет кузни (SMITHY) серединой низа (mid — серединой) в точку at. turn — рыскание, наклон, крен в градусах: оружие
        в бочке и щит у неё стоят наклонно, одного поворота по Y (prop) мало. tall — вытянуть по высоте."""
        (cx, y0, cz), h0, _w = SMITHY[key]
        self.ext[f"smith_{key}"] = ("PackedScene", f"res://assets/props/smith/prop_smith_{key}.glb")
        (ca, sa), (cb, sb), (cc, sc) = ((math.cos(math.radians(a)), math.sin(math.radians(a))) for a in turn)
        ry, rx, rz = ((ca, 0, sa), (0, 1, 0), (-sa, 0, ca)), ((1, 0, 0), (0, cb, -sb), (0, sb, cb)), ((cc, sc, 0), (-sc, cc, 0), (0, 0, 1))

        def mul(a, b):
            return [[sum(a[i][n] * b[n][j] for n in range(3)) for j in range(3)] for i in range(3)]

        rows = [[v * scale * (tall if j == 1 else 1.0) for j, v in enumerate(row)] for row in mul(mul(ry, rx), rz)]
        local = (cx, y0 + (h0 / 2 if mid else 0), cz)
        origin = [at[i] - sum(rows[i][j] * local[j] for j in range(3)) for i in range(3)]
        vals = ", ".join(f"{v + 0.0:.4f}" for row in rows for v in row)
        self.nodes.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("smith_{key}")]\n'
                          f'transform = Transform3D({vals}, {", ".join(f"{v:.3f}" for v in origin)})')

    def breakable(self, name, key, pos, height, size, stuff=0, hits=1, echoes=0, solid=False):
        """Разрушаемый предмет (world/props/breakable.gd) на плоскости героя. stuff: 0 дерево, 1 глина, 2 плетёнка, 3 кость.
        solid=False — не преграждает путь (первый проход: не мешать маршрутам смоук-теста)."""
        path, y0, h0, _cx, _cz = PROPS[key]
        self.ext[key] = ("PackedScene", path)
        self.ext["breakable"] = ("Script", "res://world/props/breakable.gd")
        turn = round((zlib.crc32(name.encode()) % 360) * math.pi / 180, 3)
        self.node(name, 'type="StaticBody3D"', "Objects", [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})", 'script = ExtResource("breakable")',
                  f'model = ExtResource("{key}")', f"model_bottom = {y0}", f"model_height = {h0}", f"height = {height}",
                  f"model_turn = {turn}", f"size = Vector3({size[0]}, {size[1]}, {size[2]})", f"solid = {str(solid).lower()}",
                  f"stuff = {stuff}", f"hits = {hits}", f"echoes = {echoes}"])

    def mat(self, name):
        self.used.add(name)
        return f'SubResource("Mat_{name}")'

    def node(self, name, kind, parent, props, extra=""):
        lines = [f'[node name="{name}" {kind} parent="{parent}"{extra}]'] + props
        self.nodes.append("\n".join(lines))

    def box(self, parent, name, pos, size, mat, collide=False, rot=None):
        if mat in ("wood", "wood_dark") and size[1] > max(size[0], size[2]):
            mat += "_v"
        props = [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})"]
        if rot is not None:
            props.append(f"rotation = Vector3({rot[0]}, {rot[1]}, {rot[2]})")
        if collide:
            props.append("use_collision = true")
        props += [f"size = Vector3({size[0]}, {size[1]}, {size[2]})", f"material = {self.mat(mat)}"]
        self.node(name, 'type="CSGBox3D"', parent, props)

    def cyl(self, parent, name, pos, radius, height, mat, rot=None, sides=12, cone=False):
        props = [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})"]
        if rot is not None:
            props.append(f"rotation = Vector3({rot[0]}, {rot[1]}, {rot[2]})")
        props += [f"radius = {radius}", f"height = {height}", f"sides = {sides}"]
        if cone:
            props.append("cone = true")
        props.append(f"material = {self.mat(mat)}")
        self.node(name, 'type="CSGCylinder3D"', parent, props)

    def sphere(self, parent, name, pos, radius, mat):
        self.node(name, 'type="CSGSphere3D"', parent, [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})",
                                                         f"radius = {radius}", f"material = {self.mat(mat)}"])

    def roof(self, parent, name, pos, size, mat="thatch"):
        self.meshes += 1
        sid = f"Roof_{self.meshes}"
        self.subs.append(f'[sub_resource type="PrismMesh" id="{sid}"]\nmaterial = {self.mat(mat)}\nsize = Vector3({size[0]}, {size[1]}, {size[2]})')
        self.node(name, 'type="MeshInstance3D"', parent, [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})", f'mesh = SubResource("{sid}")'])

    def light(self, parent, name, pos, color, energy, rng, shadow=False):
        props = [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})", f"light_color = Color({color[0]}, {color[1]}, {color[2]}, 1)",
                 f"light_energy = {energy}", f"omni_range = {rng}"]
        if shadow:
            props.append("shadow_enabled = true")
        self.node(name, 'type="OmniLight3D"', parent, props)

    def spot(self, parent, name, pos, to, color, energy, rng, angle, picture=None, haze=1.0):
        """Прожектор из pos в точку to; picture — рисунок пятна (ext_resource), haze — насколько луч виден в воздухе."""
        back = [a - b for a, b in zip(pos, to)]
        size = math.sqrt(sum(v * v for v in back))
        z = [v / size for v in back]
        x = (1.0, 0.0, 0.0)
        y = [z[1] * x[2] - z[2] * x[1], z[2] * x[0] - z[0] * x[2], z[0] * x[1] - z[1] * x[0]]
        rows = [v + 0.0 for k in range(3) for v in (x[k], y[k], z[k])]
        props = [f'transform = Transform3D({", ".join(f"{v:.5f}" for v in rows)}, {pos[0]}, {pos[1]}, {pos[2]})',
                 f"light_color = Color({color[0]}, {color[1]}, {color[2]}, 1)", f"light_energy = {energy}", f"light_volumetric_fog_energy = {haze}"]
        if picture:
            props.append(f'light_projector = ExtResource("{picture}")')
        props += ["shadow_enabled = true", f"spot_range = {rng}", "spot_attenuation = 0.5", f"spot_angle = {angle}", "spot_angle_attenuation = 0.4"]
        self.node(name, 'type="SpotLight3D"', parent, props)

    def marker(self, name, pos):
        self.node(name, 'type="Marker3D"', "Spawns", [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})"])

    def wall(self, name, pos, size, parent="Geometry"):
        """Невидимая стена края комнаты: только коллизия; дальше видны земля и фон (§2.2)."""
        self.meshes += 1
        sid = f"Wall_{self.meshes}"
        self.subs.append(f'[sub_resource type="BoxShape3D" id="{sid}"]\nsize = Vector3({size[0]}, {size[1]}, {size[2]})')
        self.node(name, 'type="StaticBody3D"', parent, [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})"])
        self.node("Shape", 'type="CollisionShape3D"', f"{parent}/{name}", [f'shape = SubResource("{sid}")'])

    def house(self, parent, name, x, z, w, h, roof_h, windows=(), plaster="plaster", ground=0.0, fire=None, model=None):
        if model:
            # Модель высотой h + roof_h, фронтоном к камере, глубиной HOUSE_DEPTH. Огонь — по крыше модели.
            rot, eave, ridge, gable_w, depth, aside = HOUSES[model]
            height = h + roof_h
            k = height / PROPS[model][2]
            self.prop(parent, name, model, (x, ground, z), height, rot=rot, depth=HOUSE_DEPTH / (depth * k))
            if fire and self.burn:
                roof_size = (round(gable_w * k, 3), round((ridge - eave) * height, 3), HOUSE_DEPTH)
                self.fire(f"{name}RoofFire", (round(x + aside * k, 3), round(ground + eave * height, 3), z), roof_size, *fire,
                          roof=zlib.crc32(f"{name}{x}{z}".encode()) % 10000)
            return
        self.box(parent, f"{name}Wall", (x, ground + h / 2, z), (w, h, 3), plaster)
        self.roof(parent, f"{name}Roof", (x, ground + h + roof_h / 2, z), (w + 1.2, roof_h, 3.6))
        if fire and self.burn:
            # Крыша горит: у каждого дома пожар свой — раскладку языков задаёт зерно (FireSpot.roof_seed).
            self.fire(f"{name}RoofFire", (x, ground + h, z), (w + 1.2, roof_h, 3.6), *fire, roof=zlib.crc32(f"{name}{x}{z}".encode()) % 10000)
        for b, off in enumerate((-w / 2 + 0.15, w / 2 - 0.15)):
            self.box(parent, f"{name}Post{b}", (x + off, ground + h / 2, z + 1.55), (0.25, h, 0.15), "wood_dark")
        self.box(parent, f"{name}Beam", (x, ground + h * 0.55, z + 1.55), (w, 0.2, 0.15), "wood_dark")
        for i, (wx, wy) in enumerate(windows):
            pane = (x + wx, ground + wy, z + 1.53)
            if self.burn:
                # В пожаре из окон рвётся огонь, после него они чёрные: живых в домах нет.
                self.box("Burning", f"{name}Window{i}", pane, (0.8, 1.0, 0.08), "window")
                self.box("AfterFire", f"{name}Window{i}", pane, (0.8, 1.0, 0.08), "char")
            else:
                self.box(parent, f"{name}Window{i}", pane, (0.8, 1.0, 0.08), "window")

    def fence(self, parent, name, x0, x1, z, y=0.0, step=0.7):
        h = 1.45
        w = PROPS["fence"][2] and h / PROPS["fence"][2] * 0.999  # ширина секции при высоте h
        n = max(1, round((x1 - x0) / w))
        for i in range(n):
            cx = x0 + (x1 - x0) * (i + 0.5) / n
            self.prop(parent, f"{name}{i}", "fence", (round(cx, 3), y, z), h, rot=math.pi * (i % 2))

    def wheel(self, parent, name, x, y, z, r):
        if r >= 0.6:
            self.prop(parent, name, "cartwheel", (x, round(y - r, 3), z), round(2 * r, 3), rot=0.0)
            return
        for i in range(10):
            a = i * math.tau / 10
            self.box(parent, f"{name}Rim{i}", (round(x + r * math.cos(a), 3), round(y + r * math.sin(a), 3), z),
                     (round(r * 0.68, 3), 0.13, 0.1), "wood_dark", rot=(0, 0, round(a + math.pi / 2, 4)))
        for i in range(3):
            self.box(parent, f"{name}Spoke{i}", (x, y, z), (round(r * 2, 3), 0.08, 0.07), "wood_dark", rot=(0, 0, round(i * math.pi / 3 + 0.3, 4)))

    def dead_tree(self, parent, name, x, z, h, ground=0.0):
        self.prop(parent, name, "deadtree", (x, ground, z), h, depth=0.5)

    def lantern_post(self, parent, name, x, z, ground=0.0, side=1):
        # Модель prop_lanternpost (ComfyUI → TRELLIS.2): в файле ~1 м, перекладина вдоль +Z. Поворот на 90° по Y кладёт её вдоль ±X (side),
        # масштаб ×4 ≈ 4 м. Основание столба в файле на z = -0.032, лампа на z = +0.224, y ≈ 0 (середина высоты). Базис в .tscn — по строкам.
        self.ext["lantern"] = ("PackedScene", "res://assets/props/lanternpost/prop_lanternpost.glb")
        k = 4.0
        ox, oy = x + side * 0.032 * k, ground + 0.498 * k
        self.nodes.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("lantern")]\n'
                          f'transform = Transform3D(0, 0, {side * k}, 0, {k}, 0, {-side * k}, 0, 0, {round(ox, 3)}, {round(oy, 3)}, {z})')
        self.light(parent, f"{name}Light", (round(x + side * 1.0, 3), ground + 1.8, z + 0.8), (1.0, 0.6, 0.28), 1.3, 6.5)

    def woodpile(self, parent, name, x, z, ground=0.0, columns=5):
        self.prop(parent, name, "woodpile", (round(x + columns * 0.19, 3), ground, z), 1.1, rot=0.0)

    def wash_line(self, parent, name, x0, x1, z, ground=0.0, turn=0.0):
        """Верёвка с бельём между x0 и x1, посередине (ширина модели — WASHLINE)."""
        self.thing(parent, name, "washline", (round((x0 + x1) / 2, 2), ground, z), turn=turn, scale=round(min(1.1, (x1 - x0) / WASHLINE), 3))

    def garlic(self, parent, name, x, y, z):
        """Вязанка чеснока: y — где подвешена."""
        self.thing(parent, name, "garlic", (x, round(y - 0.95, 2), z), turn=zlib.crc32(name.encode()) % 360)

    def hung_lantern(self, parent, name, at, turn=0.0, kind=0, energy=0.8, rng=4.5):
        """Фонарь на железном крюке (WallLantern): at — у столба или стены, turn — куда крюк, градусы (0 — вправо, -90 — к камере)."""
        self.ext["wall_lantern"] = ("Script", "res://world/common/wall_lantern.gd")
        self.node(name, 'type="Node3D"', parent, ['script = ExtResource("wall_lantern")', f"position = Vector3({at[0]}, {at[1]}, {at[2]})",
                  f"rotation = Vector3(0, {math.radians(turn):.4f}, 0)", f"kind = {kind}", f"light_energy = {energy}", f"light_range = {rng}"])

    def small_fire(self, parent, name, at, size, energy, rng):
        """Небольшой огонь очага или костра, без столба дыма (FireSpot.in_hearth)."""
        self.ext["fire"] = ("Script", "res://world/common/fire_spot.gd")
        self.node(name, 'type="Node3D"', parent, ['script = ExtResource("fire")', f"position = Vector3({at[0]}, {at[1]}, {at[2]})",
                  f"size = Vector3({size[0]}, {size[1]}, {size[2]})", f"light_energy = {energy}", f"light_range = {rng}", "in_hearth = true"])

    def rocks(self, parent, name, x, y, z, scale=1.0):
        self.thing(parent, name, "rocks", (x, y, z), turn=zlib.crc32(name.encode()) % 360, scale=scale)

    def crow(self, parent, name, x, y, z, turn=0.0):
        self.thing(parent, name, "crow", (x, y, z), turn=turn)

    def near_land(self, x0, x1, y):
        """Ближняя земля перед героем: камера смотрит на неё сверху (как Kit.near_ground, но с фактурой)."""
        self.box("Decor/Foreground", f"NearLand{len(self.nodes)}", ((x0 + x1) / 2, y - 1.0, 10.1), (x1 - x0, 2.0, 15.8), "earth_dark")

    def front(self, kit, x0, x1, ground=lambda x: 0.0, skip=(), seed=1):
        """Передний план деревни (§2.2): полосы сухой травы и редкие вещи — забор, колесо, камни, бочка. Всё низкое: герой виден."""
        rng = random.Random(seed)
        x = x0
        while x < x1:
            w = rng.uniform(5.0, 9.0)
            if not any(a < x + w and x < b for a, b in skip):
                z, h = rng.uniform(2.7, 3.3), rng.uniform(1.0, 1.5)
                kit.card("Foreground", "sil_grass", "straw", round(x, 2), round(x + w, 2), round(z, 2), ground(x + w / 2) - 0.45, round(h, 2), shift=round(rng.random(), 2))
            x += w + rng.uniform(0.0, 3.0)
        x, i = x0 + rng.uniform(2, 6), 0
        while x < x1:
            if not any(a <= x <= b for a, b in skip):
                z, y, kind = round(rng.uniform(4.0, 5.2), 2), ground(x) - 0.25, rng.choice(("fence", "rocks", "wheel", "fence", "barrel"))
                at = round(x, 2)
                if kind == "fence":
                    self.prop("Decor/Foreground", f"Front{i}", "fence", (at, y - 0.35, z), 1.45, rot=math.pi * rng.randrange(2))
                elif kind == "rocks":
                    self.rocks("Decor/Foreground", f"Front{i}", at, y, z, scale=round(rng.uniform(0.8, 1.3), 2))
                elif kind == "wheel":
                    self.prop("Decor/Foreground", f"Front{i}", "cartwheel", (at, y - 0.3, z), 1.3, rot=0.0)
                else:
                    self.prop("Decor/Foreground", f"Front{i}", "barrel", (at, y - 0.2, z), 0.95)
                i += 1
            x += rng.uniform(8.0, 14.0)

    def fire(self, name, pos, size=(1.6, 2.2, 0.6), energy=2.2, rng=8.0, roof=None):
        self.node(name, 'type="Node3D"', "Burning", [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})", 'script = ExtResource("fire")',
                  f"size = Vector3({size[0]}, {size[1]}, {size[2]})", f"light_energy = {energy}", f"light_range = {rng}"]
                  + (["roof = true", f"roof_seed = {roof}"] if roof is not None else []))

    def scene_bg(self, name, pos, kind, rng=15.0):
        self.node(name, 'type="Node3D"', "Burning", [f"position = Vector3({pos[0]}, {pos[1]}, {pos[2]})", 'script = ExtResource("bgscene")',
                  f"kind = {kind}", f"trigger_range = {rng}"])

    def ambience(self, calls=(), every=12.0):
        quoted = ", ".join(f'"{c}"' for c in calls)
        self.node("Ambience", 'type="Node"', "Burning", ['script = ExtResource("ambience")', f"calls = PackedStringArray({quoted})", f"every = {every}"])

    def env_text(self, sid, e):
        return (f'[sub_resource type="Environment" id="{sid}"]\nbackground_mode = 1\nbackground_color = Color({e["bg"][0]}, {e["bg"][1]}, {e["bg"][2]}, 1)\n'
                f'ambient_light_source = 2\nambient_light_color = Color({e["amb"][0]}, {e["amb"][1]}, {e["amb"][2]}, 1)\nambient_light_energy = {e["amb_e"]}\n'
                f'tonemap_mode = 2\nglow_enabled = true\nglow_intensity = 0.7\nglow_bloom = 0.06\nfog_enabled = true\n'
                f'fog_light_color = Color({e["fog"][0]}, {e["fog"][1]}, {e["fog"][2]}, 1)\nfog_density = {e["fog_d"]}' + e.get("more", ""))

    def text(self):
        self.ext.update(surface_textures(self.used))
        ext = []
        for key, (kind, path) in self.ext.items():
            ext.append(f'[ext_resource type="{kind}" path="{path}" id="{key}"]')
        subs = []
        for name in sorted(self.used):
            if name in SURFACES:
                subs.append(surface_material(name, MATS[name]))
            elif name in MATS:
                c = MATS[name]
                subs.append(f'[sub_resource type="StandardMaterial3D" id="Mat_{name}"]\nalbedo_color = Color({c[0]}, {c[1]}, {c[2]}, 1)\nroughness = 0.95')
            else:
                c, e = GLOW[name]
                subs.append(f'[sub_resource type="StandardMaterial3D" id="Mat_{name}"]\nalbedo_color = Color({c[0]}, {c[1]}, {c[2]}, 1)\nemission_enabled = true\nemission = Color({c[0]}, {c[1]}, {c[2]}, 1)\nemission_energy_multiplier = {e}')
        subs.append(self.env_text("Env_room", self.env))
        if self.burn:
            subs.append(self.env_text("Env_burn", self.burn))
        subs += self.subs
        head = [f'[gd_scene load_steps={len(ext) + len(subs) + 1} format=3]'] + ext + subs
        root = (f'[node name="{self.name}" type="Node3D"]\nscript = ExtResource("room")\nroom_id = &"{self.room_id}"\ncenter_x = {self.center}\nwidth = {self.width}\n'
                f'mood = SubResource("Env_room")\nsun_color = Color({self.sun_color[0]}, {self.sun_color[1]}, {self.sun_color[2]}, 1)\nsun_energy = {self.sun_energy}')
        if self.burn:
            root += '\nburning_until = &"fire_out"\nburning_mood = SubResource("Env_burn")'
        names = ("Geometry", "Decor", "Spawns", "Objects") + (("Burning", "AfterFire") if self.burn else ())
        containers = [f'[node name="{c}" type="Node3D" parent="."]' for c in names]
        editable = [f'[editable path="{path}"]' for path in self.editable]
        return "\n\n".join(head + [root] + containers + self.nodes + editable) + "\n"


def door(s, name, x, y, target, spawn, prompt, extra=()):
    props = [f"position = Vector3({x}, {y}, 0)", 'script = ExtResource("door")', f'target_room = &"{target}"',
             f'target_spawn = NodePath("{spawn}")', f'open_prompt = "{prompt}"'] + list(extra)
    if "slab = false" not in extra:
        s.ext["v_door"] = ("PackedScene", "res://assets/props/village/prop_door.glb")
        props.append('look = ExtResource("v_door")')
    s.node(name, 'type="Area3D"', "Objects", props)


# ---------------------------------------------------------------- Хижина
hut = Scene("VillageHut", "village_hut", 16.0, 0.0,
            {"bg": (0.0, 0.0, 0.0), "amb": (0.4, 0.3, 0.24), "amb_e": 0.28, "fog": (0.012, 0.009, 0.007), "fog_d": 0.004},
            (0.5, 0.6, 0.8), 0.0, BURN_IN)
g, d = "Geometry", "Decor"
hut.box(g, "Floor", (0, -1, 0), (17, 2, 4), "planks", True)
hut.box(g, "WallLeft", (-8.5, 3, 0), (1, 8, 4), "stone_dark", True)
hut.box(g, "WallRight", (8.5, 3, 0), (1, 8, 4), "stone_dark", True)
hut.box(g, "Ceiling", (0, 6.5, 0), (18, 1, 4), "wood_dark", True)
hut.box(d, "BackWall", (0, 3, -2.2), (17, 7, 0.4), "plaster")
for i, x in enumerate((-6.5, -3.0, 0.0, 3.0, 6.5)):
    hut.box(d, f"Post{i}", (x, 3, -1.9), (0.3, 6, 0.3), "wood")
for i, y in enumerate((1.9, 4.4)):
    hut.box(d, f"Rail{i}", (0, y, -1.95), (16, 0.2, 0.15), "wood")
for i, x in enumerate((-5, 0, 5)):
    hut.box(d, f"Rafter{i}", (x, 5.1, -0.6), (0.3, 0.3, 3.2), "wood")
# Кровать: слева, откуда герой встаёт
hut.thing(d, "Bed", "bed", (-5.7, 0, -1.05))
# Очаг
hut.thing(d, "Hearth", "hearth", (-2.0, 0, -1.5))
hut.box(d, "Chimney", (-2.13, 4.6, -1.62), (0.86, 2.8, 0.55), "stone_dark")
hut.small_fire(d, "HearthFire", (-2.15, 0.24, -1.3), (0.8, 0.85, 0.3), 0.8, 4.0)
hut.light(d, "FireLight", (-2.0, 1.1, -0.5), (1.0, 0.55, 0.22), 2.6, 9.0, True)
# Стол со свечой и полка
hut.thing(d, "Table", "table", (1.0, 0, -1.2))
hut.box(d, "Candle", (0.35, 1.03, -1.1), (0.05, 0.14, 0.05), "garlic")
hut.flames(d, "CandleFlame", (0.35, 1.1, -1.1), [(0, 0, 0)], 0.9, 4.0)
hut.light(d, "CandleLight", (1.3, 1.6, -0.8), (1.0, 0.65, 0.35), 0.9, 4.0)
hut.thing(d, "Shelf", "shelf", (1.0, 2.2, -1.75))
# Окно: холодный свет снаружи
hut.box("AfterFire", "Window", (4.0, 2.9, -1.96), (1.6, 1.9, 0.08), "moonpane")
hut.light("AfterFire", "WindowLight", (4.0, 2.6, -0.8), (0.5, 0.65, 0.95), 1.1, 6.0)
hut.box("Burning", "WindowFire", (4.0, 2.9, -1.96), (1.6, 1.9, 0.08), "fire")
for i, (x, y, w, h) in enumerate(((3.17, 2.9, 0.12, 2.05), (4.83, 2.9, 0.12, 2.05), (4.0, 3.87, 1.8, 0.12), (4.0, 1.93, 1.95, 0.14), (4.0, 2.9, 0.07, 1.9), (4.0, 3.2, 1.6, 0.06))):
    hut.box(d, f"WindowFrame{i}", (x, y, -1.9), (w, h, 0.12), "wood_dark")
hut.fire("WindowFlames", (4.0, 2.0, -1.85), (1.2, 1.6, 0.3), 2.0, 7.0)
hut.ambience()
# Прялка и бочка у двери
hut.thing(d, "SpinWheel", "spinwheel", (5.3, 0, -1.2), turn=15)
hut.thing(d, "Buckets", "pumpjug", (3.4, 0, -1.45), scale=0.8)
hut.prop(d, "Barrel", "barrel", (-7.3, 0.5 - 0.5, -1.2), 1.1)
# Чеснок под балкой
for i, (x, y) in enumerate(((-7.3, 4.8), (-6.95, 4.7), (6.9, 4.8), (7.25, 4.65))):
    hut.garlic(d, f"Garlic{i}", x, y, -1.6)
hut.marker("PlayerStart", (-5.7, 0.1, 0))
hut.marker("FromStreet", (6.0, 0.1, 0))
door(hut, "DoorToStreet", 7.0, 0, "village_street", "Spawns/FromHut", "Выйти наружу")
hut.node("Intro", 'type="Node"', "Objects", ['script = ExtResource("intro")'])
# Вещи героя у очага (§8.9): просыпается в рубахе, одежду и оружие берёт и надевает сам — у каждого происхождения свои.
hut.node("Gear", 'type="Area3D"', "Objects", ["position = Vector3(-3.95, 0, 0)", 'script = ExtResource("origin_gear")'])

# ---------------------------------------------------------------- Улица
st = Scene("VillageStreet", "village_street", 64.0, 0.0,
           {"bg": (0.045, 0.055, 0.095), "amb": (0.36, 0.41, 0.56), "amb_e": 0.5, "fog": (0.12, 0.14, 0.215), "fog_d": 0.014},
           (0.6, 0.68, 0.9), 0.6, BURN)
# Земля: хижина на пригорке, тропа спускается к площади
st.box(g, "GroundHigh", (-38.5, -1.3, 0), (49, 5, 4.4), "mud", True)
slope = math.atan2(1.2, 6.0)
st.box(g, "Ramp", (-11.0, 0.1, 0), (6.2, 1.0, 4.4), "mud", True, rot=(0, 0, -round(slope, 4)))
st.box(g, "GroundLow", (26.5, -2, 0), (73, 4, 4.4), "mud", True)
st.box(d, "RampBase", (-12.0, -2, 0), (5.0, 4, 4.4), "mud")
st.wall("WallLeft", (-33.5, 6, 0), (1, 20, 4.4))
st.wall("WallRight", (33.5, 6, 0), (1, 20, 4.4))
# Края улицы — дома, а не стены: деревня продолжается за кадр.
st.house(d, "EdgeHouseL", -38.0, -1.8, 8, 4.4, 3.6, ground=1.2, fire=(3.0, 11.0), model="house_twostorey")
st.house(d, "EdgeHouseR", 38.5, -2.0, 8, 4.6, 3.8, fire=(3.0, 11.0), model="house_narrow")
# Препятствия на тропе
# Телега: герой стоит на её дне, поэтому коллизия — по дно, борта выше неё
st.wall("Cart", (-4.0, 0.41, 0), (2.9, 0.82, 1.4))
st.thing(d, "CartBody", "cart", (-4.0, 0, 0))
# Хижина героя и дома
ROOF_FIRE = (3.0, 11.0)
st.house(d, "HeroHut", -28.0, -2.5, 8, 4.2, 3.4, windows=((-2.2, 2.2),), ground=1.2, fire=ROOF_FIRE, model="house_hut")
st.house(d, "HouseA", -18.0, -6.5, 7, 4.5, 3.8, windows=((1.5, 3.0),), ground=1.2, fire=ROOF_FIRE, model="house_narrow")
st.house(d, "HouseB", -6.0, -8.0, 8, 5.0, 4.0, windows=((-2.0, 3.0), (2.0, 1.8)), fire=ROOF_FIRE, model="house_twostorey")
st.house(d, "HouseC", 8.0, -11.0, 8, 4.5, 4.0, windows=((0, 2.8),), fire=ROOF_FIRE, model="house_hut")
st.house(d, "HouseD", 19.0, -9.0, 7, 4.2, 3.6, windows=((-1.5, 2.2),), fire=ROOF_FIRE, model="house_narrow")
st.house(d, "HouseFar", -14.0, -18.0, 9, 5.0, 4.5, windows=((0, 3.0),), fire=ROOF_FIRE, model="house_twostorey")
st.house(d, "HouseFar2", 14.0, -20.0, 10, 5.0, 5.0, windows=((3, 3.0),), fire=ROOF_FIRE, model="house_hut")
# Дом, откуда кричали: справа, главная цель улицы
st.house(d, "ScreamHouse", 26.5, -2.5, 9, 5.2, 4.6, windows=((-2.8, 3.6), (2.6, 3.6)), plaster="stone", model="house_twostorey")
st.hung_lantern(d, "ScreamLantern", (24.6, 2.9, -1.05), turn=-90)
st.light(d, "ScreamLight", (24.6, 2.6, 0.2), (1.0, 0.6, 0.28), 2.0, 7.0)
st.light(d, "HutWindowLight", (-30.2, 3.4, 0.2), (1.0, 0.6, 0.28), 1.0, 5.0)
# Вывеска-колесо на столбе (как на референсе)
st.thing(d, "SignPost", "signpost", (-12.6, 0.9, -1.6))
# Заборы: сзади вдоль тропы и тёмные перед камерой
# В заборе калитка: через неё ходят к дому за ним (village_life.py)
st.fence(d, "FenceBack", -24, -19.6, -1.8, 1.2)
st.fence(d, "FenceBackB", -17.4, -14, -1.8, 1.2)
st.fence(d, "FenceBack2", -8, 1, -1.9)
st.fence(d, "FenceFront", -21, -15, 2.4, 1.2, 1.0)
st.fence(d, "FenceFront2", 14, 21, 2.4, 0.0, 1.0)
# Конец деревни закрыт: выйти можно только через дом
st.thing(d, "EndCart", "cart", (32.6, 0.25, 0.1), turn=74, tilt=24)
st.thing(d, "EndCrateA", "crate", (31.3, 0, 1.0), turn=20)
st.thing(d, "EndCrateB", "crate", (31.5, 0, -1.3), turn=-12)
st.thing(d, "EndCrateC", "crate", (31.6, 0.98, -1.2), turn=31, scale=0.8)
st.prop(d, "EndBarrel", "barrel", (30.9, 0, -0.35), 1.05)
st.prop(d, "EndWood", "woodpile", (33.4, 0.0, -1.9), 1.7)
# Фон и передний план (tools/levels/backdrop.py): второй ряд домов, зарево и дым, горы на западе, шпиль часовни на востоке.
STREET_NIGHT = (0.16, 0.19, 0.3)
k = bd.Kit(st)
bd.village(k, -33, 33, STREET_NIGHT, burn=BURN["fog"], spire_x=62.0, mill_x=-80.0)
st.marker("FromHut", (-28.0, 1.3, 0))
st.marker("FromHouse", (26.5, 0.1, 0))
st.marker("FromFarm", (-30.0, 1.3, 0))
door(st, "DoorToHut", -28.0, 1.2, "village_hut", "Spawns/FromStreet", "Войти в хижину")
# Калитка за хижиной — на скотный двор и в Поля (§8.13); пока горит деревня, туда не пройти.
door(st, "DoorToFarm", -31.2, 1.2, "farmyard", "Spawns/FromStreet", "На скотный двор",
     ['required_flag = &"fire_out"', 'locked_text = "За околицей всё в дыму. Пока горит, не пройти."'])
# Дом открыт и безоружному (автор, 2026-12-27): запертая дверь читалась как поломка, а ополченца с мечом не пускала за бруском.
door(st, "DoorToHouse", 26.5, 0, "village_house", "Spawns/FromStreet", "Войти в дом")
# Поленница у стены хижины. Топоры похватали жители, когда услышали крики, — остались только дрова.
# Прочный брусок прислонён к стопке: первое оружие, его видно по тёплому блику (§8.9).
for i, (y, z, length) in enumerate(((0.12, -0.85, 1.6), (0.12, -0.61, 1.6), (0.33, -0.73, 1.5), (0.33, -0.49, 1.4), (0.54, -0.67, 1.2))):
    st.cyl(d, f"Woodpile{i}", (-25.3, 1.2 + y, z), 0.12, length, "wood", rot=(0, 0, round(math.pi / 2, 4)), sides=8)
st.node("Stick", 'type="Area3D"', "Objects", ["position = Vector3(-24.9, 1.2, 0)", 'script = ExtResource("pickup")', 'weapon_id = &"stick"',
                                                'flag = &"got_stick"', 'pickup_prompt = "Взять брусок"',
                                                'pickup_line = "«Всё равно сгорит. А так мне будет спокойнее.»"',
                                                "look_size = Vector3(0.14, 1.3, 0.14)", "look_color = Color(0.36, 0.25, 0.15, 1)",
                                                "look_rotation = Vector3(-0.3, 0, 0.12)", "look_offset = Vector3(0, 0, -0.25)"])
st.node("NeedWeapon", 'type="Area3D"', "Objects", ["position = Vector3(-28.0, 1.2, 0)", 'script = ExtResource("sayline")',
                                                     'text = "«Голыми руками не помочь…»"', "unarmed_only = true"])

# Деревня в огне (крыши горят у домов выше): тени дерутся на фоне, в одном месте человек становится зверем, в другом отползает
for i, (x, y, z) in enumerate(((-24.0, 1.2, -3.2), (-9.5, 0.0, -2.8), (3.0, 0.0, -2.6), (11.0, 0.0, -3.2), (21.0, 0.0, -2.8))):
    st.fire(f"GroundFire{i}", (x, y, z), (2.0, 2.0, 0.6), 2.0, 7.0)
st.scene_bg("FightA", (-15.5, 1.2, -5.2), 0)
st.scene_bg("FightB", (6.0, 0.0, -6.2), 0)
st.scene_bg("FightC", (17.5, 0.0, -6.5), 0)
st.scene_bg("Turning", (-2.5, 0.0, -3.0), 1, 11.0)
st.fire("TurningFire", (-2.5, 0.0, -4.4), (4.5, 4.0, 0.6), 1.2, 7.0)
st.scene_bg("Crawl", (13.5, 0.0, -3.0), 2, 11.0)
st.fire("CrawlFire", (15.0, 0.0, -4.4), (7.0, 3.5, 0.6), 1.2, 7.0)
st.ambience(("…помогите!..", "…кто-нибудь!..", "…сюда, в дом!.."), 11.0)
st.prop("AfterFire", "AshA", "woodpile", (-9.5, -0.12, -2.8), 0.62, depth=0.8)
st.prop("AfterFire", "AshB", "woodpile", (11.0, -0.12, -3.2), 0.62, depth=0.8)
# Земля за тропой, чтобы дома стояли на ней, а не висели в тумане
st.box(d, "FarGround", (0, -2, -20), (150, 4, 35.6), "mud")
st.box(d, "FarHill", (-24, -0.9, -8.1), (20, 4.2, 11.8), "mud")
# Второй план: жизнь деревни (по art/concepts/locations)
st.woodpile(d, "HutWood", -31.7, -0.6, 1.2)
st.prop(d, "HutBarrel", "barrel", (-25.2, 1.7 - 0.5, -0.6), 1.1)
st.garlic(d, "HutGarlic", -31.3, 4.1, -0.85)
st.lantern_post(d, "PathLamp", -22.5, -1.2, 1.2)
st.dead_tree(d, "TreeHill", -18.0, -3.6, 8.0, 1.2)
st.prop(d, "Hay", "haystack", (-12.0, 0.0, -3.2), 2.8)
st.wash_line(d, "Wash", -9.0, -2.5, -3.6)
st.dead_tree(d, "TreeWell", -0.5, -4.8, 9.0)
st.lantern_post(d, "SquareLamp", 15.3, -0.9, 0.0, -1)
st.dead_tree(d, "TreeFar", 20.8, -5.0, 8.0)
st.prop(d, "HouseBarrelA", "barrel", (22.7, 0.5 - 0.5, -0.6), 1.1)
st.prop(d, "HouseBarrelB", "barrel", (23.6, 0.5 - 0.5, -0.7), 1.1)
st.crow(d, "Crow", 22.7, 1.0, -0.6)
st.garlic(d, "HouseGarlic", 22.6, 4.3, -0.85)
# Передний план: низкие тёмные вещи и берег перед тропой (слои картинки, §2.2)
st.near_land(-63, -14, 0.95)
st.near_land(-14, 63, -0.25)
st.front(k, -38, 38, ground=lambda x: 1.2 if x < -14 else 0.0, skip=((-15.5, -10.0),), seed=11)
# Подсвеченный путь (§2.2): тропа светлее краёв — в пожаре от огня, после — от луны.
PATH_FIRE, PATH_NIGHT = (0.13, 0.065, 0.03), (0.06, 0.07, 0.1)
for parent, light in (("Burning", PATH_FIRE), ("AfterFire", PATH_NIGHT)):
    k.path_light(-33, -14, 1.2, light, parent=parent)
    k.path_light(-8, 33, 0.0, light, parent=parent)
st.wheel(d, "FrontWheelHill", -27.0, 1.55, 3.1, 0.8)
st.rocks(d, "FrontRocksHill", -31.0, 0.75, 3.4)
st.wheel(d, "FrontWheel", -6.5, 0.25, 3.6, 0.7)
st.prop(d, "FrontBarrel", "barrel", (3.5, 0.3 - 0.5, 3.1), 1.1)
st.rocks(d, "FrontRocks", 9.5, -0.2, 3.4)
st.rocks(d, "FrontRocks2", 24.0, -0.2, 3.4)

# ---------------------------------------------------------------- Дом с крысами: два этажа в разрезе
ho = Scene("VillageHouse", "village_house", 25.0, 0.0,
           {"bg": (0.0, 0.0, 0.0), "amb": (0.3, 0.3, 0.42), "amb_e": 0.3, "fog": (0.01, 0.01, 0.016), "fog_d": 0.006},
           (0.55, 0.65, 0.9), 0.0, BURN_IN)
ATTIC = 4.0
ho.box(g, "Floor", (0, -1, 0), (26, 2, 4), "flagstones", True)
ho.box(g, "WallLeft", (-12.5, 4.5, 0), (1, 11, 4), "stone", True)
ho.box(g, "WallRight", (12.5, 4.5, 0), (1, 11, 4), "stone", True)
ho.box(g, "Ceiling", (0, 9, 0), (26, 1, 4), "wood_dark", True)
# Чердачный пол с проёмом под лестницу
ho.box(g, "AtticFloor", (-2.7, ATTIC - 0.25, 0), (18.6, 0.5, 4), "planks", True)
ho.box(g, "AtticFloorRight", (10.2, ATTIC - 0.25, 0), (3.6, 0.5, 4), "planks", True)
ho.node("Ladder", 'type="Area3D"', "Objects", ladder_props(6.6, 0, ATTIC, -1.0))
# Низ: камень, арки, клетка, фонарь, бочки
ho.box(d, "BackLow", (0, 1.8, -2.2), (25, 3.6, 0.4), "stone")
ho.box(d, "BackHigh", (0, 6.4, -2.2), (25, 5.2, 0.4), "boards")
for i, x in enumerate((-8.0, -1.5, 5.0)):
    ho.box(d, f"Arch{i}", (x, 1.25, -1.96), (2.6, 2.5, 0.08), "stone_dark")
for i, x in enumerate((-4.75, 1.75)):
    ho.box(d, f"Pillar{i}", (x, 1.85, -1.8), (0.7, 3.7, 0.5), "stone")
ho.thing(d, "Cage", "cage", (-8.0, 0, -1.35))
ho.hung_lantern(d, "LanternLow", (-4.4, 3.0, -1.7))
ho.light(d, "LowLight", (-4.0, 2.8, 0.2), (1.0, 0.6, 0.28), 2.2, 10.0, True)
ho.hung_lantern(d, "LanternLow2", (2.1, 3.0, -1.7), kind=1)
ho.light(d, "LowLight2", (2.6, 2.8, 0.2), (1.0, 0.6, 0.28), 1.6, 8.0)
for i, x in enumerate((-10.6, 9.6, 10.6)):
    ho.prop(d, f"Barrel{i}", "barrel", (x, 0.5 - 0.5, -1.4), 1.1)
ho.box(d, "BeamBrace", (0, 3.45, -1.6), (24, 0.25, 0.3), "wood_dark")
# Чердак: кровать, ящики, окно, балка с летучей мышью
ho.thing(d, "AtticBed", "bed", (-4.5, ATTIC, -1.15), turn=180)
ho.thing(d, "CrateA", "crate", (-9.5, ATTIC, -1.25), turn=6)
ho.thing(d, "CrateB", "crate", (-8.35, ATTIC, -1.3), turn=-17, scale=0.72)
ho.prop(d, "AtticBarrel", "barrel", (0.6, ATTIC + 0.5 - 0.5, -1.3), 1.1)
ho.box(d, "AtticWindow", (3.6, ATTIC + 2.0, -1.96), (1.4, 1.8, 0.08), "window")
for i, (x, y, w, h) in enumerate(((0, 0, 0.09, 1.8), (0, 0.1, 1.4, 0.08), (-0.75, 0, 0.14, 2.0), (0.75, 0, 0.14, 2.0), (0, 0.97, 1.64, 0.14), (0, -0.97, 1.8, 0.16))):
    ho.box(d, f"AtticFrame{i}", (3.6 + x, ATTIC + 2.0 + y, -1.9), (w, h, 0.1), "wood_dark")
ho.light(d, "AtticLight", (3.6, ATTIC + 1.8, 0.0), (1.0, 0.6, 0.28), 1.6, 9.0, True)
ho.box(d, "RoofBeam", (0, ATTIC + 3.2, -0.6), (24, 0.35, 0.35), "wood")
for i, x in enumerate((-8, -2, 4, 10)):
    ho.box(d, f"Brace{i}", (x, ATTIC + 1.6, -1.8), (0.3, 3.2, 0.3), "wood_dark")
ho.marker("FromStreet", (-10.3, 0.1, 0))
ho.marker("FromExit", (11.0, 0.1, 0))
door(ho, "DoorToStreet", -11.0, 0, "village_street", "Spawns/FromHouse", "Выйти на улицу")
# Без оружия крыс не убить, а выход на площадь ждёт пустого дома: безоружному — подсказка, куда вернуться.
ho.node("NeedWeapon", 'type="Area3D"', "Objects", ["position = Vector3(-10.3, 0, 0)", 'script = ExtResource("sayline")',
                                                     'text = "«Без оружия тут не выстоять. У хижины была поленница…»"', "unarmed_only = true"])
ho.fire("AtticFire", (9.5, ATTIC, -1.6), (1.8, 1.8, 0.4), 2.0, 8.0)
ho.fire("LowFire", (-11.0, 0.0, -1.7), (1.4, 1.4, 0.4), 1.4, 6.0)
ho.ambience(("…помогите!..", "…там, на площади!.."), 10.0)
door(ho, "DoorOut", 11.4, 0, "village_square", "Spawns/FromHouse", "Выйти на площадь",
     ["needs_clear = true", 'clear_flag = &"village_house_clear"', 'locked_text = "В доме ещё кто-то возится. Дверь завалена изнутри."'])
for name, x, y in (("RatA", -2.5, 0.0), ("RatB", 3.8, 0.0)):
    ho.nodes.append(f'[node name="{name}" parent="Objects" instance=ExtResource("rat")]\nposition = Vector3({x}, {y}, 0)')
ho.nodes.append(f'[node name="Bat" parent="Objects" instance=ExtResource("bat")]\nposition = Vector3(-1.0, {ATTIC + 2.75}, 0)')

# ---------------------------------------------------------------- Площадь: конец первой сцены
sq = Scene("VillageSquare", "village_square", 38.0, 0.0,
           {"bg": (0.045, 0.055, 0.095), "amb": (0.36, 0.41, 0.56), "amb_e": 0.5, "fog": (0.12, 0.14, 0.215), "fog_d": 0.014},
           (0.6, 0.68, 0.9), 0.6, BURN)
sq.box(g, "Ground", (0, -2, 0), (100, 4, 4.4), "mud", True)
sq.wall("WallLeft", (-19.5, 6, 0), (1, 20, 4.4))
sq.wall("WallRight", (19.5, 6, 0), (1, 20, 4.4))
sq.box(d, "FarGround", (0, -2, -18), (130, 4, 31.6), "mud")
sq.house(d, "EdgeHouseL", -24.0, -2.0, 8, 4.6, 3.8, fire=(3.2, 12.0), model="house_hut")
sq.house(d, "EdgeHouseR", 24.5, -2.4, 8, 4.8, 4.0, fire=(3.2, 12.0), model="house_twostorey")
k = bd.Kit(sq)
bd.village(k, -19, 19, (0.16, 0.19, 0.3), burn=BURN["fog"], spire_x=40.0)
sq.near_land(-49, 49, -0.25)
for parent, light in (("Burning", PATH_FIRE), ("AfterFire", PATH_NIGHT)):
    k.path_light(-19, 19, 0.0, light, parent=parent)
sq.front(k, -24, 24, seed=12)
sq.house(d, "HouseA", -13.0, -7.0, 8, 4.8, 4.0, windows=((-2.0, 3.0), (2.0, 1.8)), fire=(3.2, 12.0), model="house_twostorey")
sq.house(d, "HouseB", 0.0, -11.0, 9, 5.0, 4.4, windows=((0, 3.0),), fire=(3.2, 12.0), model="house_narrow")
sq.house(d, "HouseC", 13.5, -7.5, 8, 4.6, 3.8, windows=((1.5, 2.8),), fire=(3.2, 12.0), model="house_hut")
# Колодец — первая настоящая модель (ComfyUI → TRELLIS.2, docs/ART_PIPELINE.md): ~1 м в файле, ×3.2 ≈ 3 м высотой
sq.ext["well"] = ("PackedScene", "res://assets/props/well/prop_well.glb")
WELL_S, WELL_Y0 = 3.2, -0.4806  # масштаб и низ модели (AABB.y) — ставим дном на землю
sq.nodes.append(f'[node name="Well" parent="{d}" instance=ExtResource("well")]\n'
                f'transform = Transform3D({WELL_S}, 0, 0, 0, {WELL_S}, 0, 0, 0, {WELL_S}, -8.5, {-WELL_Y0 * WELL_S:.3f}, -1.5)')
# Статуя на площади
# (автор, 2026-12-31: дева поднимает расколотое зеркало; картинка — art/concepts/props/village)
sq.thing(d, "Statue", "statue", (3.0, 0, -2.9))
sq.thing(d, "WellBuckets", "pumpjug", (-10.2, 0, -3.1), turn=20, scale=0.85)
sq.light("AfterFire", "StatueMoon", (4.6, 5.2, -0.6), (0.62, 0.74, 1.0), 2.6, 6.5)
# Навес и верёвка с тряпками
sq.thing(d, "StallTop", "awning", (12.0, 0, -2.0))
sq.wash_line(d, "Banners", -5.5, 1.0, -4.5)
sq.lantern_post(d, "Lamp", -14.5, -1.2)
sq.dead_tree(d, "Tree", 8.0, -5.5, 9.0)
sq.fence(d, "FenceBack", 15, 19, -1.8)
sq.fence(d, "FenceFront", -16, -11, 2.4, 0.0, 1.0)
sq.wheel(d, "FrontWheel", -6.0, 0.25, 3.6, 0.7)
sq.rocks(d, "FrontRocks", 6.0, -0.2, 3.5)
sq.prop(d, "FrontBarrel", "barrel", (16.0, 0.3 - 0.5, 3.1), 1.1)
# Огонь (крыши горят у домов выше)
for i, (x, y, z) in enumerate(((-3.5, 0.0, -2.8), (9.5, 0.0, -2.8))):
    sq.fire(f"GroundFire{i}", (x, y, z), (2.0, 2.0, 0.6), 2.4, 8.0)
sq.scene_bg("Turning", (-4.5, 0.0, -4.4), 1, 12.0)
sq.fire("TurningFire", (-4.5, 0.0, -5.8), (4.5, 4.0, 0.6), 1.2, 7.0)
sq.scene_bg("Fight", (9.0, 0.0, -5.5), 0)
sq.ambience()
sq.prop("AfterFire", "AshA", "woodpile", (-3.5, -0.12, -2.8), 0.62, depth=0.8)
sq.prop("AfterFire", "AshB", "woodpile", (9.5, -0.12, -2.8), 0.62, depth=0.8)
sq.nodes.append('[node name="MirrorShard" parent="AfterFire" instance=ExtResource("shard")]\nposition = Vector3(-4.0, 0, 0)')
sq.marker("FromHouse", (-16.0, 0.1, 0))
sq.marker("FromChapel", (16.0, 0.1, 0))
sq.marker("AfterWolf", (-1.0, 0.1, 0))
door(sq, "DoorToHouse", -17.5, 0, "village_house", "Spawns/FromExit", "Вернуться в дом")
door(sq, "DoorToChapel", 17.5, 0, "chapel_yard", "Spawns/FromSquare", "Идти к часовне",
     ['required_flag = &"fire_out"', 'locked_text = "Дорогу отрезал огонь."'])
sq.nodes.append('[node name="Werewolf" parent="Objects" instance=ExtResource("wolf")]\nposition = Vector3(5.0, 0, 0)')
sq.node("WolfEvent", 'type="Node"', "Objects", ['script = ExtResource("squareevent")'])


def spoken(lines):
    return ", ".join('"' + l.replace("\n", "\\n") + '"' for l in lines)


def chapters(*list_):
    """Главы жителя (Npc.chapters): (флаг, реплики или имя таймлайна); звучит последняя, чей флаг стоит."""
    made = [f'{{"flag": &"{flag}", "timeline": &"{what}"}}' if isinstance(what, str) else f'{{"flag": &"{flag}", "lines": PackedStringArray({spoken(what)})}}'
            for flag, what in list_]
    return f"chapters = Array[Dictionary]([{', '.join(made)}])"


def topics(*list_):
    """Темы жителя (Npc.topics): (что заметил герой, реплика, флаг, с которым уже поздно, или None)."""
    made = [f'{{"flag": &"{flag}", "text": {spoken([text])}' + (f', "unless": &"{late}"' if late else "") + "}" for flag, text, late in list_]
    return f"topics = Array[Dictionary]([{', '.join(made)}])"


def hut_view(s, name, x, prompt, master, width, gaze, start, height, things):
    """«Рассмотреть хижину» (HutView): things — (узел, как зовётся, место в комнате, что заметил герой или None, фразы);
    фраза — (кто: "master" / "hero", текст, флаг, с которого она звучит, или None); звучит последняя подходящая."""
    s.ext["hut_view"] = ("Script", "res://world/common/hut_view.gd")
    s.ext["hut_thing"] = ("Script", "res://world/common/hut_thing.gd")
    s.node(name, 'type="Area3D"', "Objects", [f"position = Vector3({x:.2f}, 0, 0)", 'script = ExtResource("hut_view")', f'prompt = "{prompt}"',
           f"zone_width = {width}", f"gaze = Vector2({gaze[0] - x:.2f}, {gaze[1] - x:.2f})", f"gaze_from = {start - x:.2f}", f"gaze_height = {height}",
           f'master = NodePath("../{master}")'])
    for node, title, at, noticed, lines in things:
        said = ", ".join(f'{{"by": "{by}", "text": {spoken([text])}' + (f', "flag": &"{flag}"' if flag else "") + "}" for by, text, flag in lines)
        s.node(node, 'type="Marker3D"', f"Objects/{name}", [f"position = Vector3({at[0] - x:.2f}, {at[1]:.2f}, {at[2]:.2f})", 'script = ExtResource("hut_thing")',
               f'title = "{title}"', f"lines = Array[Dictionary]([{said}])"] + ([f'noticed_flag = &"{noticed}"'] if noticed else []))


def npc(s, name, x, title, lines, color, extra=()):
    """Житель (Npc): реплики по порядку, последнюю он повторяет; перевод строки внутри — новая страница."""
    quoted = spoken(lines)
    s.node(name, 'type="Area3D"', "Objects", [f"position = Vector3({x}, 0, 0)", 'script = ExtResource("npc")', f'npc_name = "{title}"',
           f"lines = PackedStringArray({quoted})", f"look_color = Color({color[0]}, {color[1]}, {color[2]}, 1)"] + list(extra))


# ---------------------------------------------------------------- Двор часовни: слева направо как на арте
# Край двора слева: кузня с домом (13 м) стоит сразу у входа, перед фонарём травницы (автор, 2026-12-26).
LEFT = -32
ch = Scene("ChapelYard", "chapel_yard", 25.0 - LEFT, (25.0 + LEFT) / 2,
           {"bg": (0.03, 0.035, 0.07), "amb": (0.3, 0.34, 0.5), "amb_e": 0.36, "fog": (0.12, 0.14, 0.24), "fog_d": 0.02},
           (0.55, 0.65, 0.9), 0.25)
ch.box(g, "Ground", (0, -2, 0), (112, 4, 4.4), "mud", True)
ch.wall("WallLeft", (LEFT - 0.5, 6, 0), (1, 20, 4.4))
ch.wall("WallRight", (25.5, 6, 0), (1, 20, 4.4))
ch.box(d, "FarGround", (0, -2, -20), (150, 4, 35.6), "mud")
# Хаб между мирами: слева на горизонте деревня (откуда пришёл), справа лес и кладбищенский холм (куда идти).
k = bd.Kit(ch)
bd.hub(k, LEFT, 25, (0.12, 0.14, 0.24))
ch.near_land(LEFT - 30, 55, -0.25)
k.path_light(LEFT, 25, 0.0, (0.08, 0.075, 0.08))
ch.front(k, LEFT - 5, 30, seed=13)
ch.house(d, "EdgeHouseL", LEFT - 5.5, -2.2, 8, 4.4, 3.6, windows=((1.5, 2.6),))
ch.dead_tree(d, "EdgeTreeR", 30.0, -1.6, 9.0)
# Кузня (автор, 2026-12-26): свой дом, вправо от него открытый навес без задней стены — чтобы вытягивало жар. Дом — модель автора
# из Tripo (tools/props/smith/trim_house.py). Горн почти боком задвинут в стену: труба дома читается его продолжением.
SX, SFLOOR = -23.9, 0.12                    # середина дома с навесом, пол под навесом
# Места кузнеца (автор, 2026-12-27): слева у горна — чурбак со шлемом, у левого столба — наковальня, справа — точило
# вполоборота к герою; верстак в глубине. На обоих сидячих местах — свой табурет.
SMITH = (SX + 3.1, -4.43)                   # за наковальней, лицом к герою
STUMP = (SX + 1.35, -3.45)                  # чурбак, на нём шлем
BENCH = (SX + 4.2, -6.34)                   # кузнец за верстаком: шлем — слева от него, у заднего края стола
STONE, STONE_YAW = (SX + 4.95, -3.5), 55    # точило у правого столба, градусы от камеры
GRIND, GRIND_YAW = (SX + 3.1 + 1.333, -3.947), 55    # кузнец за точилом, ближе к середине навеса (автор): к камню — ровно как в съёмке (build_start.py)
SMITH_SEAT, SEAT_BACK = 0.49, 0.21          # высота табурета (выше — таз тонет в сиденье); насколько он позади точки кузнеца
ch.smithy(d, "SmithHouse", "house", (SX, -0.06, -5.7), 12.5)
ch.smithy(d, "SmithForge", "forge", (SX - 0.42, SFLOOR, -5.76), 3.5, (-20, 0, 0))
ch.smithy(d, "SmithTrough", "trough", (SX + 1.95, SFLOOR, -5.55), 1.0, (84, 0, 0))
ch.smithy(d, "AnvilBlock", "block", (SMITH[0], SFLOOR, -3.85), 0.783)
ch.smithy(d, "Anvil", "anvil", (SMITH[0], 0.632, -3.85), 1.0)
ch.smithy(d, "SmithTable", "table", (SX + 4.75, SFLOOR, -5.5), 1.58, (84, 0, 0))
ch.smithy(d, "HelmetBlock", "block", (STUMP[0], SFLOOR, STUMP[1]), 0.3, tall=2.54)
# Шлемы и молоты у чурбака и на верстаке ставит сам кузнец (NpcModel.LOOKS.tools): он их берёт
ch.prop(d, "StumpStool", "stool", (STUMP[0] - 0.06, SFLOOR, STUMP[1] - 0.5 - SEAT_BACK), SMITH_SEAT, rot=0.0)
ch.prop(d, "BenchStool", "stool", (BENCH[0], SFLOOR, BENCH[1] - SEAT_BACK), SMITH_SEAT, rot=0.0)
# Точило — модель автора из Tripo (tools/props/smith/build_grindstone.py); крутит Grindstone
ch.smithy(d, "Grindstone", "grindstone", (STONE[0], SFLOOR, STONE[1]), 1.0, (STONE_YAW - 90, 0, 0))
ch.ext["grindstone_turn"] = ("Script", "res://world/common/grindstone.gd")
ch.nodes[-1] += '\nscript = ExtResource("grindstone_turn")'
ch.prop(d, "StoneStool", "stool", (GRIND[0] - SEAT_BACK * math.sin(math.radians(GRIND_YAW)), SFLOOR, GRIND[1] - SEAT_BACK * math.cos(math.radians(GRIND_YAW))),
        SMITH_SEAT, rot=math.radians(GRIND_YAW))
# Фонарь на правом столбе навеса (автор, 2026-12-27; свечу на верстаке закрывал меч): светит на верстак и точило. Крюк — наружу: внутри лампа терялась на фоне инструментов
ch.node("SmithLantern", 'type="Node3D"', d, ['script = ExtResource("wall_lantern")', f"position = Vector3({SX + 5.9:.2f}, 2.3, -3.4)", "light_energy = 2.2", "light_range = 6.0"])
# Круглая — на среднем столбе, крюком к горну (rotation 180°): там светит и горн, поэтому слабее
ch.node("SmithLanternRound", 'type="Node3D"', d, ['script = ExtResource("wall_lantern")', f"position = Vector3({SX + 2.2:.2f}, 2.3, -3.4)", "rotation = Vector3(0, 3.14159, 0)", "kind = 1", "light_energy = 1.2", "light_range = 4.5"])
ch.ext["wall_lantern"] = ("Script", "res://world/common/wall_lantern.gd")
# Инструменты — на втором столбе за верстаком, повёрнуты к кузнецу
ch.smithy(d, "ToolBeam", "toolbeam", (SX + 5.25, 1.62, -6.0), 1.36, (-42, 0, 0), mid=True)
# Бочка с оружием — его товар, не ломается; у неё лавка (SmithCounter)
ch.smithy(d, "WeaponBarrel", "barrel", (SX + 6.65, 0, -2.3), 1.026)
for i, (key, x, y, z, k, turn) in enumerate((("short", 6.5, 0.78, -2.35, 1.0, (0, 0, -10)), ("long", 6.82, 0.86, -2.4, 1.25, (25, 5, 9)),
                                             ("spear", 6.65, 0.98, -2.5, 0.966, (0, 8, -4)), ("spear", 6.9, 0.9, -2.25, 0.883, (60, -3, 16)))):
    ch.smithy(d, f"BarrelWeapon{i}", key, (SX + x, y, z), k, turn, mid=True)
ch.smithy(d, "SmithShield", "shield", (SX + 6.35, 0.33, -1.82), 0.68, (-14, -17, 0), mid=True)
ch.light(d, "SmithyLight", (SX + 3.9, 2.45, -2.9), (1.0, 0.62, 0.34), 1.7, 5.0)
ch.light(d, "SmithWindow", (SX - 2.8, 4.5, -1.6), (1.0, 0.7, 0.4), 0.9, 4.0)
# Дом травницы (автор, 2026-12-31), у крыльца — стол с травами, он же прилавок
ch.thing(d, "HerbHouse", "herbhouse", (-13.4, 0, -6.2))
ch.hung_lantern(d, "HerbPorchLamp", (-11.75, 2.75, -2.35), kind=1)
ch.light(d, "HerbWindow", (-12.4, 2.3, -1.0), (1.0, 0.7, 0.42), 1.9, 5.5)
ch.thing(d, "HerbTable", "herbtable", (-10.4, 0, -1.6))
# Фонарь над её грядкой (сама грядка — у NpcModel: появляется с травницей)
ch.ext["flagshown"] = ("Script", "res://world/common/flag_shown.gd")
ch.node("HerbGarden", 'type="Node3D"', d, ['script = ExtResource("flagshown")', 'flag = &"herbalist_rescued"', "shown_when_set = true"])
ch.box(f"{d}/HerbGarden", "GardenPost", (-6.0, 0.85, -2.25), (0.09, 1.7, 0.09), "wood")
ch.hung_lantern(f"{d}/HerbGarden", "GardenLamp", (-6.05, 1.6, -2.25), turn=180, kind=1, energy=1.1, rng=4.0)
ch.thing(d, "HerbBuckets", "pumpjug", (-18.0, 0, -3.4), turn=-15, scale=0.85)
ch.lantern_post(d, "HerbLamp", -16.2, -1.5, 0.0, side=-1)
# Дерево с оберегами
ch.dead_tree(d, "CharmTree", -8.6, -7.5, 9.0)
# Часовня (модель автора из Tripo, 2026-12-27): дверь — напротив DoorToChapel, ступени не доходят до дорожки героя.
# Фонари у входа и витраж ниши — в самой модели, здесь только их свет: самым ярким во дворе остаётся осколок (§2.2).
CHAPEL, CHAPEL_TALL = (-2.4, -4.9), 14.0
ch.prop(d, "ChapelHouse", "chapel", (CHAPEL[0], -0.06, CHAPEL[1]), CHAPEL_TALL, rot=0.0)
for name, x, y, z, color, energy, reach in (("PorchLampL", -0.071, 0.16, 0.225, (1.0, 0.65, 0.35), 0.8, 3.5), ("PorchLampR", 0.0425, 0.16, 0.225, (1.0, 0.65, 0.35), 0.8, 3.5),
                                            ("NicheGlow", -0.1625, 0.25, 0.20, (1.0, 0.6, 0.28), 0.7, 3.0)):
    ch.light(d, name, (round(CHAPEL[0] + x * CHAPEL_TALL, 2), round(y * CHAPEL_TALL, 2), round(CHAPEL[1] + z * CHAPEL_TALL, 2)), color, energy, reach)
# Дом стекольщика (макет автора 2026-12-25, §8.3): слева жилая часть с фронтоном, справа мастерская — открытая комната
# глубиной около 4 м под скатом с козырьком. Модель — prop_glassworks_house (tools/props/clean_glassworks_house.py).
BACK, FRONT, FLOOR = -5.82, -1.9, 0.12      # задняя стена, передние столбы, пол мастерской
ch.prop(d, "ShopHouse", "glassworks_house", (7.12, -0.06, -3.81), 9.86, rot=0.0)
# Он иногда уходит к себе (NpcModel): открывается дверь в стене мастерской, в окне наверху загорается свет.
ch.box(d, "HomeDark", (4.5, 1.2, -3.0), (0.1, 2.4, 2.0), "char")
ch.node("HomeDoor", 'type="Node3D"', d, [f"position = Vector3(5.1, {FLOOR}, -2.85)"])
ch.node("Leaf", 'type="Node3D"', f"{d}/HomeDoor", ["position = Vector3(0.5, 0, -0.54)"])
ch.box(f"{d}/HomeDoor/Leaf", "Board", (0.0, 1.08, 0.54), (0.07, 2.16, 1.06), "wood")
ch.box(f"{d}/HomeDoor/Leaf", "Handle", (0.06, 1.05, 0.95), (0.05, 0.16, 0.05), "iron")
ch.node("HomeLight", 'type="Node3D"', d, [])
for i, (x, y) in enumerate(((3.78, 5.02), (4.18, 5.02), (3.78, 4.66), (4.18, 4.66))):
    ch.box(f"{d}/HomeLight", f"Glow{i}", (x, y, -1.8), (0.32, 0.29, 0.04), "window")
ch.light(f"{d}/HomeLight", "Light", (4.03, 4.7, -0.9), (1.0, 0.7, 0.4), 1.1, 4.5)
# В глубине — печь и полки со склянками, ближе к камере — стол, табурет и сам мастер
ch.prop(d, "Furnace", "glass_furnace", (8.75, FLOOR, -4.4), 2.6, rot=-1.35)
ch.ext["fire_spot"] = ("Script", "res://world/common/fire_spot.gd")
ch.node("FurnaceFire", 'type="Node3D"', d, [f"position = Vector3(8.87, {FLOOR + 0.65}, -3.8)", 'script = ExtResource("fire_spot")',
        "size = Vector3(0.64, 0.6, 0.3)", "light_energy = 3.4", "light_range = 9.0", "in_hearth = true"])
for side, sx in (("L", 6.75), ("R", 10.9)):
    for i, y in enumerate((1.15, 1.7, 2.25)):
        ch.box(d, f"Shelf{side}{i}", (sx, y, BACK + 0.25), (1.3, 0.05, 0.3), "wood")
        for n in range(2):
            ch.prop(d, f"Shelf{side}{i}Flasks{n}", "flasks", (round(sx + (n - 0.5) * 0.65, 3), y + 0.025, BACK + 0.25), (0.26, 0.3, 0.24)[i], rot=math.pi * ((n + i) % 2))
# Стекольщик сидит у торца стола: горелка (NpcModel, burner) — на ближнем к нему краю
ch.prop(d, "Table", "glass_table", (10.57, FLOOR, -2.32), 0.78, rot=-0.22)
ch.prop(d, "TableFlasks", "flasks", (10.85, FLOOR + 0.775, -2.16), 0.24, rot=-0.22)
ch.prop(d, "Stool", "stool", (9.55, FLOOR, -2.63), 0.46, rot=-1.4)
# Перегонный куб ордена на рабочем столе (prop_alembic: в файле ~1 м, ×0.75 ≈ 0.75 м, низ модели y = -0.488)
ch.ext["alembic"] = ("PackedScene", "res://assets/props/alembic/prop_alembic.glb")
ch.nodes.append(f'[node name="Alembic" parent="{d}" instance=ExtResource("alembic")]\n'
                f'transform = Transform3D(0.75, 0, 0, 0, 0.75, 0, 0, 0, 0.75, 10.95, {FLOOR + 0.78 + 0.488 * 0.75:.3f}, -2.44)')
# Прилавок — наполовину под козырьком, стойка со стёклами и бочка — снаружи
ch.prop(d, "Counter", "glass_counter", (6.75, 0, -1.15), 1.0, rot=0.16)
ch.prop(d, "CounterFlasks", "flasks", (6.6, 0.99, -1.1), 0.24, rot=3.3)
ch.prop(d, "GlassRack", "glass_rack", (12.65, 0, -1.55), 2.1, rot=-0.35)
ch.prop(d, "ShopBarrel", "barrel", (5.3, 0, -1.25), 0.95)
# Фонарь над прилавком и свет у стола: без них мастерская тонет в темноте
ch.hung_lantern(d, "WorkLamp", (6.75, 3.35, FRONT + 0.2))
ch.light(d, "WorkLampLight", (6.8, 2.6, -0.7), (1.0, 0.62, 0.32), 1.5, 4.5)
ch.light(d, "TableLight", (10.4, 2.7, -1.6), (1.0, 0.62, 0.32), 1.3, 4.5)
# Зеркало правды (§8.14): кованый складень в рост человека, в углу у жилой части. Стекольщик глядит в него боком к камере.
ch.ext["truth_mirror"] = ("Script", "res://world/common/truth_mirror.gd")
ch.node("TruthMirror", 'type="Node3D"', d, [f"position = Vector3(6.35, {FLOOR}, -4.75)", "rotation = Vector3(0, 0.7, 0)", 'script = ExtResource("truth_mirror")'])
# Выжившие у костра: часовня стала убежищем (сами люди — village_life.py)
ch.thing(d, "CampWood", "campfire", (18.5, 0, -1.7))
ch.small_fire(d, "CampFlame", (18.5, 0.14, -1.7), (0.75, 0.8, 0.35), 0.6, 4.0)
ch.light(d, "CampLight", (18.5, 1.2, -0.7), (1.0, 0.55, 0.25), 1.6, 6.0)
# Звук двора (docs/SOUND_PLAN.md «Звуковые сцены»): костёр слышен вблизи, молот — издалека и не при герое у прилавка.
ch.ext["room_sound"] = ("Script", "res://world/common/room_sound.gd")
ch.node("CampSound", 'type="Node3D"', d, ["position = Vector3(18.5, 0.6, 0)", 'script = ExtResource("room_sound")', 'sound = &"campfire"',
        "volume_db = -9.0"])
ch.fence(d, "FenceFront2", 15, 24, 2.4, 0.0, 1.0)
ch.wheel(d, "FrontWheel", LEFT + 1.0, 0.75, 3.3, 0.95)
ch.rocks(d, "FrontRocks", 6.5, -0.2, 3.5)
ch.nodes.append('[node name="MirrorShard" parent="Objects" instance=ExtResource("shard")]\nposition = Vector3(15.0, 0, 0)')
ch.marker("FromSquare", (LEFT + 2.0, 0.1, 0))
ch.marker("FromChapel", (-2.5, 0.1, 0))
ch.marker("FromForest", (22.5, 0.1, 0))
door(ch, "DoorToSquare", LEFT + 0.7, 0, "village_square", "Spawns/FromChapel", "Вернуться на площадь")
door(ch, "DoorToChapel", -2.5, 0, "chapel", "Spawns/FromYard", "Войти в часовню", ["slab = false"])
door(ch, "DoorToForest", 24.3, 0, "cemetery_gate", "Spawns/FromChapel", "К кладбищу и в лес")
npc(ch, "Smith", SMITH[0], "Кузнец",
    ["Многих нет. Кого не нашли среди живых, не нашли и среди мёртвых.\n"
     "Отстроимся. Сперва кровля, потом кузня. Железо огню не по зубам.",
     "За лесом, за болотом, была деревня моего приятеля. Мы вместе ковали.\n"
     "Несколько лет назад её вырезали. Говорят, он сам. Не верю. Не хочу верить.",
     "Травницу никто не видел с той ночи. Если она в лесу — найди её."],
    (0.3, 0.22, 0.18),
    ['look = &"chapel_smith"', f'look_depth = {-SMITH[1]}', f'look_floor = {SFLOOR}', 'gift_weapon = &"sword"', 'gift_flag = &"got_sword"', 'gift_line = "Живой… Палкой много не навоюешь. Держи, он старый, но честный."',
     # Чертёж с босса у героя — кузнец узнаёт руку друга: признаться или промолчать (таймлайн smith_friend, §6.3).
     chapters(("herbalist_rescued", ["Травница вернулась. Значит, не всех лес забрал. Спасибо тебе.",
                                     "Дойдёшь за болото — погляди на деревню моего приятеля. Я сам так и не решился."]),
              ("recipe_heavy_hammer", "smith_friend"),
              ("choice_smith_friend_told", ["Ступай, парень. Дай мне побыть одному."]),
              ("smith_left", ["Мы начинали у одного горна. Он бил сильнее, я — точнее. Всё спорили, чей клинок дольше проживёт.\n"
                                            "Теперь и спорить не с кем.",
                                            "Работы много. Оно и к лучшему: руки заняты — голова молчит."]),
              ("choice_smith_friend_hid", ["Всё думаю про тот чертёж. Не отдал бы он его. Никому.",
                                           "Услышишь о нём что — скажи. Я здесь, у горна."])),
     # ПОМЕНЯТЬ: слова темы — черновик (2026-12-31). Герой рассмотрел инструменты; про смерть друга ещё не знает никто.
     topics(("noticed_smith_tools", "На балку глядел? Половина там не моя. Приятель оставил, когда уходил за болото: вернусь, мол, докуём.\n"
             "Который год висит. Чищу от ржавчины вместе со своим.", "recipe_heavy_hammer")),
     # Признался — кузнец уходит в дом горевать; у чурбака оставляет дар (автор, 2026-12-27).
     'leave_flag = &"choice_smith_friend_told"', 'left_flag = &"smith_left"', 'silent_without = Array[NodePath]([NodePath("../../Decor/Scaffold/HammerSound")])'])
ch.node("SmithGift", 'type="Area3D"', "Objects", [f"position = Vector3({STUMP[0]:.2f}, 0, 0)", 'script = ExtResource("pickup")', 'item_id = &"tempered_glass"',
        'flag = &"smith_gift"', 'appear_flag = &"smith_left"', 'pickup_prompt = "Взять дар кузнеца"',
        "look_size = Vector3(0.16, 0.42, 0.08)", "look_color = Color(0.1, 0.26, 0.36, 1)", "look_rotation = Vector3(-0.22, 0.35, 0.12)", f"look_offset = Vector3(0.3, {SFLOOR}, {STUMP[1] + 0.42:.2f})"])
npc(ch, "Herbalist", -13.0, "Травница",
    # Весело привирает, а о той ночи — всерьёз (автор, 2027-01-02). Последнюю повторяет.
    ["Разбойников было сорок. Ну хорошо, семеро. Троих я уложила поварёшкой, остальные испугались и связали меня.",
     "А чародей в ту ночь и правда ходил по деревне. Тут я не шучу.\n"
     "Они были нашими соседями. А потом стали другими. На глазах.",
     "Многие пропали без вести. Лес забрал больше, чем огонь.",
     "Однажды на болоте меня проглотил сом, вместе с корзиной. Я заварила у него внутри полынь, так он меня выплюнул и ещё извинился."],
    (0.22, 0.26, 0.2),
    ['look = &"herbalist"', 'look_depth = 0.0', 'appear_flag = &"herbalist_rescued"', 'gift_item = &"flask_potency"', 'gift_flag = &"herbalist_potency"',
     'gift_line = "Ты меня вытащил, так что давай флягу. От моих трав и мёртвый чихнёт."',
     'line_acts = PackedStringArray("tale_rope", "", "", "tale_beast")'])
npc(ch, "Glassblower", 9.85, "Стекольщик",
    ["Стекло пережило огонь лучше, чем люди. Будем стеклить заново.\n"
     "Витраж-то цел. Замок на нём смотрит так, будто доволен.",
     "То зеркало в часовне старше всех нас. Молчит, пока не вернутся его осколки.",
     "Травница пропала в ту ночь. Её прилавок так и стоит пустой.",
     "Моё зеркальце нынче молчит. Сходи куда подальше — ему будет что показать."],
    (0.26, 0.24, 0.3),
    ['look = &"glassblower"', 'look_depth = 2.5', f'look_floor = {FLOOR}', f'home_door = NodePath("../../{d}/HomeDoor")', f'home_light = NodePath("../../{d}/HomeLight")',
     # ПОМЕНЯТЬ: слова темы — черновик (2026-12-31).
     topics(("noticed_glass_mirror", "Разглядел моё зеркальце? Все в него первым делом на себя смотрят.\n"
             "А ты гляди на то, что у тебя за спиной.", None)),
     'tells_rumors = true', 'after_flag = &"herbalist_rescued"',
     'lines_after = PackedStringArray("Травница вернулась! Говорит, её держали разбойники на поваленном дубе.", '
     '"Витраж-то цел. Замок на нём смотрит так, будто доволен.", "То зеркало в часовне старше всех нас. Молчит, пока не вернутся его осколки.", '
     '"Моё зеркальце нынче молчит. Сходи куда подальше — ему будет что показать.")'])
# Лавки хаба (§8.3): прилавки рядом с хозяевами — окно ShopData; сами жители говорят как раньше.
def counter(s, name, x, title, shop, size, color, extra=()):
    npc(s, name, x, title, [], color, [f'shop = &"{shop}"', f"look_box = Vector3({size[0]}, {size[1]}, {size[2]})",
                                         'prompt_verb = "Осмотреть"'] + list(extra))


counter(ch, "SmithCounter", SX + 6.65, "Оружие кузнеца", "smith", (0.9, 1.0, 0.6), (0.24, 0.17, 0.11),
        ["look_placed = true", 'closed_while = &"smith_left"', 'closed_text = "Кузнеца нет. Дверь его дома закрыта, а в окне наверху горит свет."'])
counter(ch, "HerbCounter", -10.4, "Короб травницы", "herbalist", (1.0, 0.7, 0.6), (0.2, 0.24, 0.16), ["look_placed = true", 'appear_flag = &"herbalist_rescued"'])
counter(ch, "GlassCounter", 6.1, "Лавка стекольщика", "glassblower", (1.4, 1.0, 0.6), (0.2, 0.22, 0.28), ["look_placed = true"])
# «Рассмотреть хижину» (автор, 2026-12-31, §8.3). Слова — автора и принятые им; хозяин говорит мимоходом, герой — про себя.
hut_view(ch, "SmithyView", SX + 2.6, "Рассмотреть кузню", "Smith", 8.0, (SX - 0.6, SX + 5.9), SMITH[0], 1.75, [
    ("Forge", "Горн", (SX - 0.1, 1.3, -5.6), None,
     [("hero", "Угли едва живые. Как и все мы здесь.", None),
      ("hero", "Разгорелся. Теперь его, наверное, и с площади видно.", "village_stage_3")]),
    ("Helmet", "Шлем", (STUMP[0], 0.95, STUMP[1]), None,
     [("master", "Хорошо он себя в бою показал. Ох и времена были… Никогда не забуду.", None)]),
    ("Tools", "Инструменты", (SX + 5.25, 1.75, -6.0), "noticed_smith_tools",
     [("hero", "Инструмента тут на двоих. А кузнец один. Взять бы крепкого мальчишку в подмастерье.", None)]),
])
hut_view(ch, "GlassworksView", 8.9, "Рассмотреть мастерскую", "Glassblower", 7.6, (5.9, 11.6), 8.75, 1.7, [
    # Пока стекольщик о зеркале не обмолвился (слух или последняя реплика), герой его ни с чем не связывает.
    ("Mirror", "Зеркало", (6.35, 1.3, -4.75), "noticed_glass_mirror",
     [("hero", "Зеркало как зеркало… почти.", None)]
     + [("hero", "Наверное, про него он и говорил. Зеркало как зеркало… почти.", flag)
        for flag in ("rumor_intro", "heard_ChapelYard_Glassblower__3", "heard_ChapelYard_Glassblower_herbalist_rescued_3")]),
    ("Furnace", "Печь", (8.75, 1.2, -4.2), None, [("hero", "Единственный огонь в деревне, от которого не хочется бежать.", None)]),
    ("Alembic", "Перегонный куб", (10.95, 1.25, -2.44), None,
     [("master", "Куб ещё орденский. Смотреть можно, трогать не надо.", None)]),
])
# Ящик пожертвований: отзвуки на восстановление деревни, выбор суммы — таймлайн donation_box.
npc(ch, "DonationBox", 1.6, "Ящик для пожертвований", [], (0.3, 0.24, 0.14),
    ['timeline = &"donation_box"', "look_placed = true", 'prompt_verb = "Осмотреть"'])
ch.thing(d, "DonationChest", "donation", (1.6, 0, -0.75))


# Восстановление деревни по стадиям (GameState.village_stage, флаги village_stage_N): куски двора под FlagShown.
def staged(s, name, parent, stage, when_set=True):
    s.ext["flagshown"] = ("Script", "res://world/common/flag_shown.gd")
    s.node(name, 'type="Node3D"', parent, ['script = ExtResource("flagshown")', f'flag = &"village_stage_{stage}"',
           f"shown_when_set = {'true' if when_set else 'false'}"])
    return f"{parent}/{name}"


# 0 → 1: груда обломков у правого крыла часовни сменяется лесами (крыло — до 4,5 м).
p = staged(ch, "Rubble", d, 1, False)
ch.rocks(p, "RubbleA", 0.9, -0.05, -1.9, scale=1.15)
ch.rocks(p, "RubbleB", 1.95, -0.1, -1.75, scale=0.7)
p = staged(ch, "Scaffold", d, 1)
for i, x in enumerate((-0.4, 1.6)):
    ch.box(p, f"ScaffoldPost{i}", (x, 2.25, -1.55), (0.16, 4.5, 0.16), "wood")
for i, y in enumerate((2.0, 3.9)):
    ch.box(p, f"ScaffoldDeck{i}", (0.6, y, -1.55), (2.4, 0.1, 0.8), "wood")
# Кузнец куёт по рецептам с первой стадии.
ch.node("HammerSound", 'type="Node3D"', p, [f"position = Vector3({SMITH[0]}, 1, 0)", 'script = ExtResource("room_sound")', 'sound = &"hammer"',
        "volume_db = -4.0", "reach = 45.0", "every = Vector2(25, 50)", "silent_within = 9.0"])
# 2: двор травницы обжит — сушилка и грядка вместо камней; навес над лесами.
p = staged(ch, "HerbWaste", d, 2, False)
ch.rocks(p, "HerbStones", -14.9, -0.05, -2.9, scale=1.1)
p = staged(ch, "NewRoof", d, 2)
ch.thing(p, "HerbRack", "herbrack", (-14.9, 0, -2.4))
ch.thing(p, "HerbBed", "herbbed", (-7.7, 0, -4.7), scale=0.8)
ch.box(p, "NaveAwning", (0.6, 4.6, -1.5), (2.7, 0.14, 1.3), "wood", rot=(0.2, 0, 0))
# 3: горн в полную силу; до этого в нём тлеют угли.
for name, when, size, energy, rng in (("ForgeEmbers", False, (0.55, 0.35, 0.3), 1.6, 5.0), ("Forge", True, (0.85, 0.8, 0.3), 4.2, 10.0)):
    p = staged(ch, name, d, 3, when)
    ch.node("Fire", 'type="Node3D"', p, [f"position = Vector3({SX + 0.0:.3f}, {SFLOOR + 1.02}, -5.6)", 'script = ExtResource("fire_spot")',
            f"size = Vector3({size[0]}, {size[1]}, {size[2]})", f"light_energy = {energy}", f"light_range = {rng}", "in_hearth = true"])
# 4: в деревню вернулись люди — флаг читают сами жители (data/villagers, appear_flag).

# Живая деревня: крестьяне ходят, работают и болтают на улице, площади и во дворе (§8.3).
village_life.street(st)
village_life.square(sq)
village_life.yard(ch)

# ---------------------------------------------------------------- Часовня внутри
# Темно и холодно; тёплые только свечи. Воздух с дымкой (volumetric_fog): видны лучи из витража и туман по полу.
ci = Scene("Chapel", "chapel", 28.0, 0.0,
           {"bg": (0.0, 0.0, 0.0), "amb": (0.32, 0.35, 0.45), "amb_e": 0.22, "fog": (0.012, 0.012, 0.02), "fog_d": 0.004,
            "more": "\nvolumetric_fog_enabled = true\nvolumetric_fog_density = 0.0045\nvolumetric_fog_albedo = Color(0.75, 0.82, 0.95, 1)\n"
                    "volumetric_fog_length = 40.0\nvolumetric_fog_detail_spread = 1.4\nvolumetric_fog_ambient_inject = 0.0"},
           (0.55, 0.65, 0.9), 0.0)
BAL = 4.4
NAVE = 16.5                     # высота потолка
ci.box(g, "Floor", (0, -1, 0), (30, 2, 4), "flagstones", True)
ci.box(g, "WallLeft", (-14.5, 7.75, 0), (1, 17.5, 4), "ashlar", True)
ci.box(g, "WallRight", (14.5, 7.75, 0), (1, 17.5, 4), "ashlar", True)
ci.box(g, "Ceiling", (0, NAVE + 0.5, 0), (30, 1, 4), "wood_dark", True)
# Середина стены — ниша за стрельчатой аркой, ступени и свечи: tools/props/chapel/build_altar.py.
for tag, x in (("Left", -9.75), ("Right", 9.75)):
    ci.box(d, f"BackWall{tag}", (x, NAVE / 2, -2.2), (9.5, NAVE, 0.4), "ashlar")
for i, x in enumerate((-10.0, -5.0, 5.0)):
    ci.box(d, f"Pillar{i}", (x, NAVE / 2, -1.9), (0.7, NAVE, 0.5), "stone_dark")
ci.ext["altar"] = ("PackedScene", "res://assets/props/chapel_altar/chapel_altar.glb")
ci.nodes.append('[node name="Altar" parent="Decor" instance=ExtResource("altar")]')
ci.nodes.append('[node name="chapel_altar" parent="Decor/Altar" index="0"]\n' + "\n".join(
    f"surface_material_override/{i} = {ci.mat(m)}" for i, m in enumerate(("ashlar", "stone_trim", "flagstones", "wax"))))
ci.editable.append("Decor/Altar")
with open("assets/props/chapel_altar/candles.json", encoding="utf-8") as f:
    wicks = json.load(f)
for tag in ("left", "right"):
    ci.flames(d, f"AltarFlames{tag.capitalize()}", (0, 0, 0), wicks[tag], 1.5, 5.0)
# Витраж с замком над Главным Зеркалом
# (картинка и свечение — tools/levels/build_surfaces.py window; пятно света на полу — cast)
for tag, ext in (("", "png"), ("_glow", "jpg"), ("_cast", "jpg")):
    ci.ext[f"tex_window{tag}"] = ("Texture2D", f"res://assets/surfaces/window_castle{tag}.{ext}")
ci.subs += ['[sub_resource type="StandardMaterial3D" id="Mat_window_castle"]\ntransparency = 2\nalpha_scissor_threshold = 0.5\nalbedo_color = Color(0.62, 0.62, 0.68, 1)\n'
            'albedo_texture = ExtResource("tex_window")\nroughness = 0.8\nemission_enabled = true\nemission = Color(0, 0, 0, 1)\nemission_energy_multiplier = 1.15\n'
            'emission_texture = ExtResource("tex_window_glow")',
            '[sub_resource type="QuadMesh" id="Mesh_window_castle"]\nmaterial = SubResource("Mat_window_castle")\nsize = Vector2(3.4, 6.53)']
ci.node("StainedGlass", 'type="MeshInstance3D"', d, ["position = Vector3(0, 11.0, -3.5)", 'mesh = SubResource("Mesh_window_castle")', "cast_shadow = 0"])
# Луна за витражом: луч падает через зеркало на пол перед ступенями, где стоит герой.
ci.spot(d, "MoonBeam", (0, 13.2, -3.3), (0, 0, 0.7), (0.78, 0.86, 1.0), 9.0, 18.0, 15.0, "tex_window_cast", 5.0)
ci.light(d, "GlassLight", (0, 11.0, -1.2), (0.5, 0.58, 0.95), 0.8, 7.0)
# Туман по полу
ci.ext["floormist"] = ("Shader", "res://effects/shaders/floor_mist.gdshader")
ci.subs.append('[sub_resource type="ShaderMaterial" id="Mat_mist"]\nshader = ExtResource("floormist")')
ci.node("FloorMist", 'type="FogVolume"', d, ["position = Vector3(0, 0.75, -0.6)", "size = Vector3(28, 1.5, 6)", "shape = 3", 'material = SubResource("Mat_mist")'])
# Скамьи, подсвечники и обломки
for i, x in enumerate((-9.5, -6.5, 4.75)):
    ci.thing(d, f"Pew{i}", "pew", (x, 0, -1.4))
for i, x in enumerate((-3.35, 3.35)):
    ci.candles(d, f"CandleStand{i}", "candlestand", (x, 0, -1.5), turn=i * 140, energy=1.6, rng=6.0)
# Балкон справа: лестница, стена тайника, гнилой пол над ним
ci.node("Ladder", 'type="Area3D"', "Objects", ladder_props(7.1, 0, BAL, 1.0))
ci.box(g, "BalconyA", (8.3, BAL - 0.25, 0), (2.4, 0.5, 4), "planks", True)
ci.box(g, "BalconyB", (12.75, BAL - 0.25, 0), (2.5, 0.5, 4), "planks", True)
ci.box(g, "StashWall", (8.4, (BAL - 0.5) / 2, 0), (0.4, BAL - 0.5, 4), "stone", True)
ci.box(d, "ChandelierChain", (10.5, (10.1 + NAVE) / 2, -0.8), (0.04, NAVE - 10.1, 0.04), "iron")
ci.candles(d, "Chandelier", "chandelier", (10.5, 8.5, -0.8), energy=1.3, rng=9.0)
ci.thing(d, "BalconyStatue", "statue2", (12.8, BAL, -1.5))
for i in range(8):
    ci.box(d, f"BalconyRail{i}", (7.4 + i * 0.9, BAL + 0.5, -1.5), (0.08, 1.0, 0.08), "wood_dark")
ci.box(d, "BalconyRailTop", (10.5, BAL + 1.0, -1.5), (6.8, 0.08, 0.08), "wood_dark")
ci.used.add("rotten")
ci.nodes.append(f'[node name="StashFloor" parent="Objects" instance=ExtResource("glass")]\nposition = Vector3(10.5, {BAL - 0.15}, 0)\nsize = Vector3(2, 0.3, 4)\nlook = SubResource("Mat_rotten")')
ci.node("StashLadder", 'type="Area3D"', "Objects", ladder_props(11.5, 0, BAL, 1.0))
ci.nodes.append('[node name="StashChest" parent="Objects" instance=ExtResource("chest")]\nposition = Vector3(12.6, 0, -1.2)\nreward = 150\nitems = Array[StringName]([&"tempered_glass", &"fire_flask", &"fire_flask", &"holy_flask", &"holy_flask"])\nflag_id = &"chapel_stash"')
ci.thing(d, "StashCrate", "crate", (9.4, 0, -1.4), turn=8, scale=0.85)
ci.light(d, "StashLight", (12.0, 2.4, -0.4), (1.0, 0.6, 0.3), 0.8, 5.0)
ci.marker("FromYard", (-11.5, 0.1, 0))
ci.marker("FromMirror", (2.6, 0.1, 0))
door(ci, "DoorToYard", -12.8, 0, "chapel_yard", "Spawns/FromChapel", "Выйти во двор")
ci.node("MainMirror", 'type="Area3D"', "Objects", ["position = Vector3(0, 0, 0)", 'script = ExtResource("mainmirror")', 'target_room = &"room_001"',
        'target_spawn = NodePath("Spawns/PlayerStart")', 'open_prompt = "Прикоснуться к Главному Зеркалу"',
        'shard_flags = Array[StringName]([&"shard_village_square", &"shard_chapel_yard", &"shard_cemetery", &"shard_fallen_giant", &"shard_cursed_village"])',
        'required_flags = Array[StringName]([&"boss_smith", &"shard_village_square", &"shard_chapel_yard", &"shard_cemetery", &"shard_fallen_giant", &"shard_cursed_village"])',
        'locked_text = "Зеркало молчит. В нём не хватает осколков, и что-то ещё держит его закрытым."',
        "door_size = Vector3(3.0, 3.3, 0.15)", "slab = false"])

# ---------------------------------------------------------------- Разрушаемые предметы (GAME_DESIGN §8.13)
# Лут не в каждом: примерно один из четырёх. Площадь — арена оборотня, там ничего не ставим.
BARREL = dict(key="barrel", height=1.05, size=(0.8, 1.05, 0.8), stuff=0, hits=2)
st.breakable("BarrelHill", pos=(-20.5, 1.2, 0), **BARREL)
st.breakable("BarrelRoad", pos=(5.2, 0.0, 0), **BARREL)
st.breakable("BarrelLoot", pos=(17.0, 0.0, 0), echoes=8, **BARREL)
ho.breakable("BarrelHall", pos=(-8.4, 0.0, 0), **BARREL)
ho.breakable("BarrelAttic", pos=(-9.6, ATTIC, 0), echoes=6, **BARREL)
ch.breakable("BarrelGate", pos=(-29.0, 0.0, 0), **BARREL)
ch.breakable("BarrelCamp", pos=(21.3, 0.0, 0), echoes=10, **BARREL)

for scene, file in ((hut, "village_hut"), (st, "village_street"), (ho, "village_house"), (sq, "village_square"),
                    (ch, "chapel_yard"), (ci, "chapel")):
    save_room(f"world/rooms/{file}.tscn", scene.text())


# ---------------------------------------------------------------- Враги
def enemy_scene(script_ext, root, shapes, health, props, extras):
    return f'''[gd_scene load_steps=12 format=3]

{script_ext}
[ext_resource type="Script" path="res://combat/hitboxes/hitbox.gd" id="2_hitbox"]
[ext_resource type="Script" path="res://combat/hitboxes/hurtbox.gd" id="3_hurtbox"]
[ext_resource type="Script" path="res://combat/damage/health.gd" id="4_health"]

{shapes}

{root}
{props}

{extras}

[node name="Health" type="Node" parent="."]
script = ExtResource("4_health")
max_health = {health}
'''


bat = enemy_scene('[ext_resource type="Script" path="res://actors/enemies/bat.gd" id="1_dummy"]\n[ext_resource type="Resource" path="res://data/enemies/bat.tres" id="9_data"]',
  '[node name="Bat" type="CharacterBody3D"]\ncollision_layer = 0\ncollision_mask = 1\nscript = ExtResource("1_dummy")\ndata = ExtResource("9_data")',
  '''[sub_resource type="BoxShape3D" id="Shape_body"]
size = Vector3(0.5, 0.4, 0.5)

[sub_resource type="BoxMesh" id="Mesh_body"]
size = Vector3(0.36, 0.5, 0.3)

[sub_resource type="BoxMesh" id="Mesh_wing"]
size = Vector3(0.6, 0.06, 0.32)

[sub_resource type="BoxShape3D" id="Shape_attack"]
size = Vector3(0.9, 0.9, 1.0)

[sub_resource type="BoxShape3D" id="Shape_hurt"]
size = Vector3(1.3, 1.1, 1.0)''',
  18.0,
  '''body_color = Color(0.13, 0.1, 0.13, 1)
windup_time = 0.45
attack_time = 0.5
recover_time = 0.5
hurt_voice = &""
death_voice = &""''',
  '''[node name="Collision" type="CollisionShape3D" parent="."]
shape = SubResource("Shape_body")

[node name="Visual" type="Node3D" parent="."]

[node name="Body" type="MeshInstance3D" parent="Visual"]
mesh = SubResource("Mesh_body")

[node name="WingLeft" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -0.4, 0.05, 0)
mesh = SubResource("Mesh_wing")

[node name="WingRight" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.4, 0.05, 0)
mesh = SubResource("Mesh_wing")

[node name="AttackHitbox" type="Area3D" parent="Visual"]
collision_layer = 0
collision_mask = 2
script = ExtResource("2_hitbox")
damage = 10.0
knockback = 4.0

[node name="Shape" type="CollisionShape3D" parent="Visual/AttackHitbox"]
shape = SubResource("Shape_attack")

[node name="Hurtbox" type="Area3D" parent="."]
collision_layer = 4
collision_mask = 0
script = ExtResource("3_hurtbox")

[node name="Shape" type="CollisionShape3D" parent="Hurtbox"]
shape = SubResource("Shape_hurt")''')
Path("actors/enemies/bat.tscn").write_text(bat, encoding="utf-8")


wolf = enemy_scene('[ext_resource type="Script" path="res://actors/enemies/werewolf.gd" id="1_dummy"]\n[ext_resource type="Resource" path="res://data/enemies/werewolf.tres" id="9_data"]',
  '[node name="Werewolf" type="CharacterBody3D"]\ncollision_layer = 4\ncollision_mask = 3\nscript = ExtResource("1_dummy")\ndata = ExtResource("9_data")',
  """[sub_resource type="StandardMaterial3D" id="Mat_fur"]
albedo_color = Color(0.09, 0.075, 0.07, 1)

[sub_resource type="StandardMaterial3D" id="Mat_claw"]
albedo_color = Color(0.72, 0.68, 0.58, 1)

[sub_resource type="StandardMaterial3D" id="Mat_eye"]
albedo_color = Color(1, 0.15, 0.05, 1)
emission_enabled = true
emission = Color(1, 0.15, 0.05, 1)
emission_energy_multiplier = 3.0

[sub_resource type="BoxShape3D" id="Shape_body"]
size = Vector3(1.0, 2.1, 1.0)

[sub_resource type="BoxMesh" id="Mesh_body"]
size = Vector3(1.1, 1.6, 0.8)

[sub_resource type="BoxMesh" id="Mesh_hump"]
material = SubResource("Mat_fur")
size = Vector3(1.0, 0.6, 0.75)

[sub_resource type="BoxMesh" id="Mesh_leg"]
material = SubResource("Mat_fur")
size = Vector3(0.36, 1.0, 0.36)

[sub_resource type="BoxMesh" id="Mesh_arm"]
material = SubResource("Mat_fur")
size = Vector3(0.26, 1.35, 0.26)

[sub_resource type="BoxMesh" id="Mesh_claw"]
material = SubResource("Mat_claw")
size = Vector3(0.36, 0.3, 0.1)

[sub_resource type="BoxMesh" id="Mesh_skull"]
material = SubResource("Mat_fur")
size = Vector3(0.62, 0.5, 0.5)

[sub_resource type="BoxMesh" id="Mesh_snout"]
material = SubResource("Mat_fur")
size = Vector3(0.5, 0.24, 0.3)

[sub_resource type="BoxMesh" id="Mesh_ear"]
material = SubResource("Mat_fur")
size = Vector3(0.12, 0.34, 0.12)

[sub_resource type="BoxMesh" id="Mesh_eye"]
material = SubResource("Mat_eye")
size = Vector3(0.1, 0.06, 0.52)

[sub_resource type="BoxMesh" id="Mesh_spike"]
material = SubResource("Mat_fur")
size = Vector3(0.12, 0.42, 0.3)

[sub_resource type="BoxShape3D" id="Shape_attack"]
size = Vector3(2.4, 2.2, 4.0)

[sub_resource type="BoxShape3D" id="Shape_hurt"]
size = Vector3(1.5, 2.5, 1.2)""",
  240.0,
  """facing = 1.0
dormant = true
non_lethal = true
body_color = Color(0.09, 0.075, 0.07, 1)
windup_tint = 0.25
hurt_voice = &""
death_voice = &""
detect_range = 26.0
back_sense_range = 26.0
chase_speed = 6.0
attack_range = 2.4
stagger_time = 0.2""",
  """[node name="Collision" type="CollisionShape3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.05, 0)
shape = SubResource("Shape_body")

[node name="Visual" type="Node3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, -0.95)

[node name="Body" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.35, 0)
mesh = SubResource("Mesh_body")

[node name="Hump" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -0.1, 2.25, 0)
mesh = SubResource("Mesh_hump")

[node name="SpikeA" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(0.92, 0.39, 0, -0.39, 0.92, 0, 0, 0, 1, -0.45, 2.6, 0)
mesh = SubResource("Mesh_spike")

[node name="SpikeB" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(0.92, 0.39, 0, -0.39, 0.92, 0, 0, 0, 1, -0.1, 2.68, 0)
mesh = SubResource("Mesh_spike")

[node name="SpikeC" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(0.92, 0.39, 0, -0.39, 0.92, 0, 0, 0, 1, -0.65, 2.3, 0)
mesh = SubResource("Mesh_spike")

[node name="LegA" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -0.28, 0.5, 0.2)
mesh = SubResource("Mesh_leg")

[node name="LegB" type="MeshInstance3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.28, 0.5, -0.2)
mesh = SubResource("Mesh_leg")

[node name="ArmFront" type="Node3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.55, 2.05, 0.5)

[node name="Arm" type="MeshInstance3D" parent="Visual/ArmFront"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.65, 0)
mesh = SubResource("Mesh_arm")

[node name="Claw" type="MeshInstance3D" parent="Visual/ArmFront"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -1.42, 0)
mesh = SubResource("Mesh_claw")

[node name="ArmBack" type="Node3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.45, 2.05, -0.5)

[node name="Arm" type="MeshInstance3D" parent="Visual/ArmBack"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.65, 0)
mesh = SubResource("Mesh_arm")

[node name="Claw" type="MeshInstance3D" parent="Visual/ArmBack"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -1.42, 0)
mesh = SubResource("Mesh_claw")

[node name="Head" type="Node3D" parent="Visual"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.55, 2.3, 0)

[node name="Skull" type="MeshInstance3D" parent="Visual/Head"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.2, 0, 0)
mesh = SubResource("Mesh_skull")

[node name="Snout" type="MeshInstance3D" parent="Visual/Head"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.65, -0.1, 0)
mesh = SubResource("Mesh_snout")

[node name="EarA" type="MeshInstance3D" parent="Visual/Head"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.05, 0.38, 0.14)
mesh = SubResource("Mesh_ear")

[node name="EarB" type="MeshInstance3D" parent="Visual/Head"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.05, 0.38, -0.14)
mesh = SubResource("Mesh_ear")

[node name="Eye" type="MeshInstance3D" parent="Visual/Head"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.38, 0.1, 0)
mesh = SubResource("Mesh_eye")

[node name="AttackHitbox" type="Area3D" parent="Visual"]
collision_layer = 0
collision_mask = 2
script = ExtResource("2_hitbox")
damage = 18.0
knockback = 7.0

[node name="Shape" type="CollisionShape3D" parent="Visual/AttackHitbox"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1.25, 1.1, 0)
shape = SubResource("Shape_attack")

[node name="Hurtbox" type="Area3D" parent="."]
collision_layer = 4
collision_mask = 0
script = ExtResource("3_hurtbox")

[node name="Shape" type="CollisionShape3D" parent="Hurtbox"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.25, 0)
shape = SubResource("Shape_hurt")""")
Path("actors/enemies/werewolf.tscn").write_text(wolf, encoding="utf-8")
print("ok")
