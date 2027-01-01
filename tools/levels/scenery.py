"""Graybox-сцены комнат: коробки, цилиндры, свет и объекты в текстовом .tscn.

Используется генераторами в tools/levels/. Сцены пишутся целиком; запускать из корня проекта.
"""
import math
import re
import zlib
from pathlib import Path

# Фактуры вместо плоской заливки (tools/levels/build_surfaces.py): картинка серая в среднем, цвет — из MATS комнаты. Ложатся по миру
# (трипланар), развёртка не нужна. Имя → рисунок, метров на повтор, глубина рельефа.
SURFACES = {
    "mud": ("tile_mud", 4.4, 1.0), "earth_dark": ("tile_earth", 4.0, 0.8), "plaster": ("tile_plaster", 4.5, 0.7), "planks": ("tile_planks", 3.0, 1.0),
    "boards": ("tile_boards", 2.6, 1.0), "wood": ("tile_beam", 2.0, 0.8), "wood_dark": ("tile_beam", 2.0, 0.8), "stone": ("tile_stonewall", 2.8, 1.0),
    "stone_dark": ("tile_stonewall", 2.8, 1.0), "ashlar": ("tile_ashlar", 4.0, 1.0), "flagstones": ("tile_flagstones", 3.4, 1.0), "thatch": ("tile_thatch", 3.0, 1.0),
    "bark": ("tile_bark", 3.0, 1.0), "root": ("tile_bark", 2.2, 1.0),
    "stone_trim": ("tile_plaster", 3.0, 0.8), "wood_v": ("tile_boards", 3.4, 0.7), "wood_dark_v": ("tile_boards", 3.4, 0.7),
}


def linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def surface_textures(used):
    """ext_resource фактур для занятых материалов."""
    return {f"tex_{SURFACES[name][0]}{tag}": ("Texture2D", f"res://assets/surfaces/{SURFACES[name][0]}{tag}.{kind}")
            for name in sorted(used & set(SURFACES)) for tag, kind in (("", "jpg"), ("_n", "png"))}


def surface_material(name, colour):
    picture, metres, depth = SURFACES[name]
    c = [min(1.0, round(srgb(linear(v) / linear(0.5)), 3)) for v in colour]
    k = round(1 / metres, 4)
    return (f'[sub_resource type="StandardMaterial3D" id="Mat_{name}"]\nalbedo_color = Color({c[0]}, {c[1]}, {c[2]}, 1)\nalbedo_texture = ExtResource("tex_{picture}")\n'
            f'roughness = 0.95\nnormal_enabled = true\nnormal_scale = {depth}\nnormal_texture = ExtResource("tex_{picture}_n")\n'
            f'uv1_scale = Vector3({k}, {k}, {k})\nuv1_triplanar = true\nuv1_world_triplanar = true')


# Модели деревни, годные везде: путь, низ и высота в файле, середина по z (числа — glb_bounds.py, те же, что PROPS в build_village.py).
MODELS = {
    "deadtree": ("res://assets/props/deadtree/prop_deadtree.glb", -0.496, 0.986, -0.01),
    "fence": ("res://assets/props/fence/prop_fence.glb", -0.458, 0.916, 0.01),
    "lanternpost": ("res://assets/props/lanternpost/prop_lanternpost.glb", -0.498, 1.0, -0.032),
    "house_hut": ("res://assets/props/house_hut/prop_house_hut.glb", -0.427, 0.856, 0.0),
    "house_twostorey": ("res://assets/props/house_twostorey/prop_house_twostorey.glb", -0.496, 0.994, 0.002),
    "house_narrow": ("res://assets/props/house_narrow/prop_house_narrow.glb", -0.492, 0.991, -0.003),
    "forge": ("res://assets/props/smith/prop_smith_forge.glb", -0.5, 1.001, 0.0),
    "block": ("res://assets/props/smith/prop_smith_block.glb", -0.329, 0.657, 0.002),
    "anvil": ("res://assets/props/smith/prop_smith_anvil.glb", -0.216, 0.435, 0.0),
}
MATS = {
    "mud": (0.2, 0.17, 0.15), "stone": (0.27, 0.27, 0.29), "stone_dark": (0.15, 0.15, 0.17),
    "wood": (0.25, 0.17, 0.11), "wood_dark": (0.12, 0.09, 0.07), "thatch": (0.2, 0.16, 0.13),
    "plaster": (0.3, 0.27, 0.23), "iron": (0.09, 0.09, 0.1), "cloth": (0.1, 0.09, 0.12),
    "statue": (0.3, 0.32, 0.36), "fir": (0.07, 0.09, 0.11), "earth_dark": (0.05, 0.045, 0.05),
    "char": (0.035, 0.03, 0.03), "rotten": (0.34, 0.27, 0.17), "bark": (0.1, 0.08, 0.07),
    "root": (0.14, 0.1, 0.08), "moss": (0.16, 0.2, 0.1), "bone": (0.62, 0.58, 0.5), "reed": (0.24, 0.24, 0.12),
    "water": (0.02, 0.025, 0.025), "rust": (0.3, 0.16, 0.08), "rope": (0.45, 0.36, 0.22), "silver": (0.6, 0.6, 0.64),
    "stubble": (0.19, 0.16, 0.1), "straw": (0.32, 0.26, 0.14), "pumpkin": (0.34, 0.15, 0.05), "turnip": (0.42, 0.37, 0.32),
    "leaf": (0.12, 0.15, 0.07), "clay": (0.24, 0.2, 0.15), "sack": (0.3, 0.26, 0.18), "shingle": (0.08, 0.075, 0.08),
    "hide": (0.24, 0.19, 0.15), "wool": (0.42, 0.4, 0.35), "obsidian": (0.035, 0.03, 0.04), "basalt": (0.09, 0.075, 0.07),
    "flesh_dark": (0.16, 0.06, 0.05), "wax": (0.5, 0.45, 0.36), "wood_v": (0.25, 0.17, 0.11), "wood_dark_v": (0.12, 0.09, 0.07),
}
## Светящиеся: цвет, сила свечения.
GLOW = {"window": ((1.0, 0.6, 0.25), 2.6), "fire": ((1.0, 0.45, 0.12), 4.0), "moonpane": ((0.45, 0.6, 0.85), 1.1),
        "candle": ((1.0, 0.7, 0.35), 3.0), "lantern": ((1.0, 0.68, 0.3), 5.0), "gas": ((0.45, 0.6, 0.25), 1.2),
        "ember": ((0.9, 0.35, 0.1), 1.6), "jack": ((1.0, 0.5, 0.12), 2.6),
        "hot_vein": ((0.55, 0.16, 0.05), 0.9), "lava_glow": ((1.0, 0.4, 0.1), 2.2)}
## Полупрозрачные слои тумана: цвет и непрозрачность. Рисуются шейдером дымки: мягкие края, медленный шум.
VEILS = {"fog_veil": ((0.42, 0.45, 0.5), 0.2), "fog_thick": ((0.4, 0.43, 0.48), 0.32), "fog_dense": ((0.44, 0.47, 0.52), 0.5),
         "dust_veil": ((0.55, 0.48, 0.36), 0.18), "spill": ((0.5, 0.56, 0.6), 0.5)}
MIST_SHADER = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.42, 0.45, 0.5, 0.2);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.1; a *= 0.5; }
	return v;
}
void fragment() {
	vec2 uv = UV;
	float drift = fbm(vec2(uv.x * 6.0 + TIME * 0.03, uv.y * 2.5 - TIME * 0.01));
	float edge = smoothstep(0.0, 0.12, uv.x) * smoothstep(1.0, 0.88, uv.x) * smoothstep(0.0, 0.45, uv.y) * smoothstep(1.0, 0.55, uv.y);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * edge * clamp(drift * 1.6 - 0.15, 0.0, 1.0);
}
"""

EXT = {
    "room": ("Script", "res://world/rooms/room.gd"), "door": ("Script", "res://world/common/room_door.gd"),
    "pickup": ("Script", "res://world/common/item_pickup.gd"), "ladder": ("Script", "res://world/common/ladder.gd"),
    "shard": ("PackedScene", "res://world/checkpoints/mirror_shard.tscn"), "chest": ("PackedScene", "res://world/chest/chest.tscn"),
    "glass": ("PackedScene", "res://world/glass/glass_surface.tscn"), "spikes": ("PackedScene", "res://world/hazards/spikes.tscn"),
    "note": ("Script", "res://world/common/note.gd"), "captive": ("Script", "res://world/common/bound_captive.gd"),
    "mud": ("Script", "res://world/common/mud_zone.gd"), "arena": ("Script", "res://world/common/boss_arena.gd"),
    "robbers": ("Script", "res://world/rooms/robber_event.gd"),
    "rat": ("PackedScene", "res://actors/enemies/rat.tscn"), "bat": ("PackedScene", "res://actors/enemies/bat.tscn"),
    "wraith": ("PackedScene", "res://actors/enemies/fog_wraith.tscn"), "knight": ("PackedScene", "res://actors/enemies/drowned_knight.tscn"),
    "bandit_heavy": ("PackedScene", "res://actors/enemies/bandit_heavy.tscn"), "bandit_knife": ("PackedScene", "res://actors/enemies/bandit_knife.tscn"),
    "smith": ("PackedScene", "res://actors/enemies/blacksmith.tscn"), "hookpoint": ("Script", "res://world/common/hook_point.gd"),
}


def v3(p):
    return f"Vector3({round(p[0], 4)}, {round(p[1], 4)}, {round(p[2], 4)})"


# Ladder.DEPTH (плоскость лестницы от её узла) и зазор до края этажа; насколько за дорожкой, если под этажом проход.
LADDER_DEPTH, LADDER_GAP, LADDER_BACK = 0.45, 0.06, -0.8


def save_room(path, text):
    """Записать комнату. Лестницу, которую повернули или сдвинули в Godot (он пишет transform, генератор — position),
    оставить как поставили."""
    path = Path(path)
    node = re.compile(r'\[node name="([^"]+)"[^\n]*\n(?:[^\[\n][^\n]*\n?)*')
    placed = {}
    for found in node.finditer(path.read_text(encoding="utf-8") if path.exists() else ""):
        moved = re.search(r"^transform = .*$", found[0], re.M)
        if moved and 'ExtResource("ladder")' in found[0]:
            placed[found[1]] = moved[0]

    def keep(found):
        if found[1] not in placed or 'ExtResource("ladder")' not in found[0]:
            return found[0]
        print(f"{path.stem}/{found[1]}: положение из редактора")
        bare = re.sub(r"^rotation = .*\n", "", found[0], flags=re.M)
        return re.sub(r"^position = .*$", lambda _: placed[found[1]], bare, flags=re.M)

    path.write_text(node.sub(keep, text), encoding="utf-8")


def ladder_props(edge, y, height, exit_dir, wall=False, hurry=1.0):
    return [f"position = Vector3({round(edge - exit_dir * (LADDER_DEPTH + LADDER_GAP), 3)}, {y}, {0 if wall else LADDER_BACK})",
            f"rotation = Vector3(0, {-1.5708 * exit_dir}, 0)", 'script = ExtResource("ladder")', f"height = {height}", f"exit_dir = {exit_dir}"] + ([f"hurry = {hurry}"] if hurry != 1.0 else [])


class Scene:
    def __init__(self, name, room_id, width, env, sun_color=(0.55, 0.62, 0.8), sun_energy=0.25):
        self.name, self.room_id, self.width, self.env = name, room_id, width, env
        self.textured = False       # фактуры вместо плоской заливки (SURFACES); включает комната
        self.sun_color, self.sun_energy = sun_color, sun_energy
        self.nodes, self.subs, self.used = [], [], set()
        self.meshes = 0
        self.ext = dict(EXT)
        # Ещё свойства корня комнаты (Room): климат, жетоны атаки… Пусто — корень как у всех.
        self.room_props = []

    def use(self, key, kind, path):
        """Ещё один ext_resource только для этой комнаты (общий словарь EXT не трогаем: иначе меняются все комнаты)."""
        self.ext[key] = (kind, path)

    # --- примитивы
    def mat(self, name):
        self.used.add(name)
        return f'SubResource("Mat_{name}")'

    def node(self, name, kind, parent, props, extra=""):
        self.nodes.append("\n".join([f'[node name="{name}" {kind} parent="{parent}"{extra}]'] + props))

    def instance(self, name, parent, scene, props):
        self.nodes.append("\n".join([f'[node name="{name}" parent="{parent}" instance=ExtResource("{scene}")]'] + props))

    def box(self, parent, name, pos, size, mat, collide=False, rot=None):
        if self.textured and mat in ("wood", "wood_dark") and size[1] > max(size[0], size[2]):
            mat += "_v"
        props = [f"position = {v3(pos)}"]
        if rot is not None:
            props.append(f"rotation = {v3(rot)}")
        if collide:
            props.append("use_collision = true")
        props += [f"size = {v3(size)}", f"material = {self.mat(mat)}"]
        self.node(name, 'type="CSGBox3D"', parent, props)

    def cyl(self, parent, name, pos, radius, height, mat, rot=None, sides=10, cone=False, collide=False):
        props = [f"position = {v3(pos)}"]
        if rot is not None:
            props.append(f"rotation = {v3(rot)}")
        if collide:
            props.append("use_collision = true")
        props += [f"radius = {radius}", f"height = {height}", f"sides = {sides}"]
        if cone:
            props.append("cone = true")
        props.append(f"material = {self.mat(mat)}")
        self.node(name, 'type="CSGCylinder3D"', parent, props)

    def sphere(self, parent, name, pos, radius, mat):
        self.node(name, 'type="CSGSphere3D"', parent, [f"position = {v3(pos)}", f"radius = {radius}", f"material = {self.mat(mat)}"])

    def roof(self, parent, name, pos, size, mat="thatch", rot=None):
        self.meshes += 1
        sid = f"Roof_{self.meshes}"
        self.subs.append(f'[sub_resource type="PrismMesh" id="{sid}"]\nmaterial = {self.mat(mat)}\nsize = {v3(size)}')
        props = [f"position = {v3(pos)}", f'mesh = SubResource("{sid}")']
        if rot is not None:
            props.insert(1, f"rotation = {v3(rot)}")
        self.node(name, 'type="MeshInstance3D"', parent, props)

    def veil(self, parent, name, pos, size, mat="fog_veil"):
        """Полупрозрачный слой тумана — плоскость лицом к камере."""
        self.meshes += 1
        sid = f"Veil_{self.meshes}"
        self.subs.append(f'[sub_resource type="QuadMesh" id="{sid}"]\nmaterial = {self.mat(mat)}\nsize = Vector2({size[0]}, {size[1]})')
        self.node(name, 'type="MeshInstance3D"', parent, [f"position = {v3(pos)}", f'mesh = SubResource("{sid}")'])

    def light(self, parent, name, pos, color, energy, rng, shadow=False):
        props = [f"position = {v3(pos)}", f"light_color = Color({color[0]}, {color[1]}, {color[2]}, 1)",
                 f"light_energy = {energy}", f"omni_range = {rng}"]
        if shadow:
            props.append("shadow_enabled = true")
        self.node(name, 'type="OmniLight3D"', parent, props)

    def marker(self, name, pos):
        self.node(name, 'type="Marker3D"', "Spawns", [f"position = {v3(pos)}"])

    # --- рамка комнаты
    def frame(self, left, right, ground=0.0, wall_h=20.0):
        """Пол, стены по краям, дальняя земля и тёмный берег спереди."""
        width = right - left
        self.box("Geometry", "Ground", ((left + right) / 2, ground - 2, 0), (width + 61, 4, 4.4), "mud", True)
        self.wall("WallLeft", (left - 0.5, ground + wall_h / 2 - 4, 0), (1, wall_h, 4.4))
        self.wall("WallRight", (right + 0.5, ground + wall_h / 2 - 4, 0), (1, wall_h, 4.4))
        self.box("Decor", "FarGround", ((left + right) / 2, ground - 2, -20), (width + 120, 4, 35.6), "mud")
        self.box("Decor", "Bank", ((left + right) / 2, ground - 2.2, 3.7), (width + 62, 4, 3.0), "earth_dark")

    def wall(self, name, pos, size, parent="Geometry"):
        """Невидимая стена края комнаты: только коллизия. Видимый край — земля и фон, которые идут дальше (§2.2)."""
        self.meshes += 1
        sid = f"Wall_{self.meshes}"
        self.subs.append(f'[sub_resource type="BoxShape3D" id="{sid}"]\nsize = {v3(size)}')
        self.node(name, 'type="StaticBody3D"', parent, [f"position = {v3(pos)}"])
        self.node("Shape", 'type="CollisionShape3D"', f"{parent}/{name}", [f'shape = SubResource("{sid}")'])

    # --- декор
    def model(self, parent, name, key, at, height, rot=0.0, depth=1.0):
        """Модель из MODELS дном в точку at, высотой height, м. depth — сплющить по глубине мира (как Scene.prop в build_village.py)."""
        path, y0, h0, cz = MODELS[key]
        self.use(f"m_{key}", "PackedScene", path)
        k, c, sn = height / h0, math.cos(rot), math.sin(rot)
        rows = ((c * k, 0.0, sn * k), (0.0, k, 0.0), (-sn * k * depth, 0.0, c * k * depth))
        origin = [at[i] - rows[i][1] * y0 - rows[i][2] * cz for i in range(3)]
        self.nodes.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("m_{key}")]\n'
                          f'transform = Transform3D({", ".join(f"{v + 0.0:.4f}" for row in rows for v in row)}, {", ".join(f"{v:.3f}" for v in origin)})')

    def dead_tree(self, parent, name, x, z, h, ground=0.0, r=0.3, mat="wood_dark"):
        """Мёртвое дерево (модель деревни); r и mat остались от примитива и не нужны."""
        self.model(parent, name, "deadtree", (x, ground - 0.1, z), h, rot=zlib.crc32(name.encode()) % 360 * math.pi / 180, depth=0.5)

    def giant_tree(self, parent, name, x, z, h, r=2.2, ground=0.0):
        """Ствол-исполин стены леса с корнями-контрфорсами."""
        self.cyl(parent, f"{name}Trunk", (x, ground + h / 2 - 1, z), r, h, "bark", sides=9)
        for i, side in enumerate((-1, 1)):
            self.box(parent, f"{name}Root{i}", (x + side * (r + 0.6), ground + 0.9, z + 0.4), (2.6, 0.9, 1.0), "root", rot=(0, 0, side * -0.55))

    def lantern_post(self, parent, name, x, z, ground=0.0, side=1, energy=1.3, rng=6.5):
        # столб в файле стоит на z = -0,032, перекладина — вдоль +Z: четверть оборота кладёт её вдоль ±X
        self.model(parent, name, "lanternpost", (x, ground, z), 4.0, rot=side * math.pi / 2)
        self.light(parent, f"{name}Light", (round(x + side * 1.0, 3), ground + 1.8, z + 0.8), (1.0, 0.6, 0.28), energy, rng)

    def hanging_cage(self, parent, name, x, y, z):
        for i in range(5):
            a = i * math.tau / 5
            self.box(parent, f"{name}Bar{i}", (x + 0.3 * math.cos(a), y, z + 0.3 * math.sin(a)), (0.04, 1.0, 0.04), "iron")
        self.box(parent, f"{name}Top", (x, y + 0.5, z), (0.7, 0.06, 0.7), "iron")
        self.box(parent, f"{name}Chain", (x, y + 1.6, z), (0.04, 2.2, 0.04), "iron")

    def thing(self, parent, name, key, at, turn=0.0, scale=1.0, tilt=0.0):
        """Вещь из assets/props/village (tools/props/village): модель в метрах, середина низа — в точку at.
        turn — поворот по Y, tilt — крен, в градусах. То же, что Scene.thing в build_village.py."""
        self.use(f"v_{key}", "PackedScene", f"res://assets/props/village/prop_{key}.glb")
        a, b = math.radians(turn), math.radians(tilt)
        ca, sa, cb, sb = math.cos(a) * scale, math.sin(a) * scale, math.cos(b), math.sin(b)
        rows = (ca * cb, -ca * sb, sa, scale * sb, scale * cb, 0.0, -sa * cb, sa * sb, ca)
        self.nodes.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("v_{key}")]\n'
                          f'transform = Transform3D({", ".join(f"{v + 0.0:.4f}" for v in rows)}, {", ".join(f"{v:.3f}" for v in at)})')

    def grave(self, parent, name, x, z, ground=0.0, tilt=0.0, cross=False):
        """Надгробие: крест или плита, у каждой третьей плиты в камне зеркальце. Поворот и рост — от имени и места."""
        seed = zlib.crc32(f"{self.room_id}{name}{x}".encode())
        key = "gravecross" if cross else "gravemirror" if seed % 3 == 0 else "graveslab"
        self.thing(parent, name, key, (x, ground - 0.05, z), turn=seed // 7 % 50 - 25, scale=0.85 + seed // 400 % 30 / 100, tilt=math.degrees(tilt) * 0.6)

    def statue(self, parent, name, x, z, ground=0.0, scale=1.0, broken=False):
        """Каменная святая на низком основании; scale 1 — около 4,2 м. broken — покосилась."""
        self.thing(parent, name, "statue2", (x, ground - 0.05, z), turn=zlib.crc32(name.encode()) % 40 - 20, scale=round(scale * 4.2 / 2.3, 3), tilt=6.0 if broken else 0.0)

    def rocks(self, parent, name, x, y, z):
        self.thing(parent, name, "rocks", (x, y, z), turn=zlib.crc32(name.encode()) % 360, scale=1.1)

    def tuft(self, parent, name, x, y, z, mat="wood_dark", h=0.7):
        if self.textured:                            # рисованный пучок: кусок полосы травы
            c = MATS["reed" if mat == "wood_dark" else mat]
            self.use("tex_sil_grass", "Texture2D", "res://assets/surfaces/sil_grass.png")
            sid = f"Tuft_{name}"
            self.subs.append(f'[sub_resource type="StandardMaterial3D" id="{sid}"]\ntransparency = 4\ncull_mode = 2\nalbedo_color = Color({c[0]}, {c[1]}, {c[2]}, 1)\n'
                             f'albedo_texture = ExtResource("tex_sil_grass")\nroughness = 1.0\nuv1_scale = Vector3(0.6, 1, 1)\nuv1_offset = Vector3({zlib.crc32(name.encode()) % 100 / 100}, 0, 0)')
            self.subs.append(f'[sub_resource type="QuadMesh" id="{sid}_mesh"]\nmaterial = SubResource("{sid}")\nsize = Vector2({round(h * 2.0, 2)}, {round(h * 1.1, 2)})')
            self.node(name, 'type="MeshInstance3D"', parent, [f"position = {v3((x, round(y + h * 0.5, 3), z))}", f'mesh = SubResource("{sid}_mesh")'])
            return
        for i in range(5):
            self.box(parent, f"{name}{i}", (x + (i - 2) * 0.12, y + h / 2, z), (0.04, h, 0.04), mat, rot=(0, 0, round(-(i - 2) * 0.28, 2)))

    def fence(self, parent, name, x0, x1, z, y=0.0, step=0.7, mat="iron"):
        if mat == "wood_dark":                       # деревянный забор — модель деревни, секциями
            w = 1.45 * 0.999 / 0.916
            count = max(1, round((x1 - x0) / w))
            for i in range(count):
                self.model(parent, f"{name}{i}", "fence", (round(x0 + (x1 - x0) * (i + 0.5) / count, 3), y, z), 1.45, rot=math.pi * (i % 2))
            return
        n = int((x1 - x0) / step) + 1
        self.box(parent, f"{name}Rail", ((x0 + x1) / 2, y + 0.9, z), (x1 - x0, 0.08, 0.06), mat)
        for i in range(n):
            self.box(parent, f"{name}{i}", (round(x0 + i * step, 2), y + 0.75, z), (0.08, 1.5 + (i % 2) * 0.2, 0.08), mat,
                     rot=(0, 0, round((i * 7 % 5 - 2) * 0.03, 3)))

    def crow(self, parent, name, x, y, z):
        self.thing(parent, name, "crow", (x, y, z), turn=zlib.crc32(name.encode()) % 2 * 180 + zlib.crc32(name.encode()) % 50 - 25)

    def candles(self, parent, name, x, y, z, count=3, light=True):
        """Огарки на полу с живыми огоньками (CandleFlames); light — светят ли вокруг."""
        wicks = []
        for i in range(count):
            h, dx, dz = 0.2 + (i * 5 % 3) * 0.05, i * 0.16, (i * 7 % 3 - 1) * 0.07
            self.cyl(parent, f"{name}{i}", (round(x + dx, 3), round(y + h / 2, 3), round(z + dz, 3)), 0.035, round(h, 3), "wax", sides=8)
            wicks += [round(dx, 3), round(h, 3), round(dz, 3)]
        self.use("candle_flames", "Script", "res://world/common/candle_flames.gd")
        self.node(f"{name}Flames", 'type="Node3D"', parent, [f"position = {v3((x, y, z))}", 'script = ExtResource("candle_flames")',
                  f"wicks = PackedVector3Array({', '.join(str(v) for v in wicks)})", "flame_height = 0.11", f"light_energy = {0.9 if light else 0.0}", "light_range = 4.0"])

    def ruined_house(self, parent, name, x, z, w, h, roof_h, ground=0.0, windows=()):
        """Брошенный дом — модель деревни, просевшая набок; w и windows остались от примитива. Глубина — 3,6 м, как у домов деревни."""
        key, turn, deep = (("house_hut", math.pi, 0.996), ("house_twostorey", math.pi / 2, 0.934), ("house_narrow", math.pi, 0.589))[zlib.crc32(name.encode()) % 3]
        height = h + roof_h
        self.node(name, 'type="Node3D"', parent, [f"position = {v3((x, ground - 0.25, z))}", f"rotation = Vector3(0, 0, {0.05 if x < 0 else -0.045})"])
        self.model(f"{parent}/{name}", "Look", key, (0, 0, 0), height, rot=turn, depth=3.6 / (deep * height / MODELS[key][2]))

    # --- объекты
    def door(self, name, x, y, target, spawn, prompt, extra=()):
        self.node(name, 'type="Area3D"', "Objects", [f"position = Vector3({x}, {y}, 0)", 'script = ExtResource("door")', f'target_room = &"{target}"',
                  f'target_spawn = NodePath("{spawn}")', f'open_prompt = "{prompt}"'] + list(extra))

    def npc(self, name, x, y, title, lines, color, extra=()):
        """Житель (Npc): реплики по порядку, последнюю он повторяет; перевод строки внутри — новая страница. extra — свойства узла
        (after_flag, lines_after, told_flag…). Нужен ext «npc» (Scene.use)."""
        quoted = ", ".join('"' + line.replace("\n", "\\n") + '"' for line in lines)
        self.node(name, 'type="Area3D"', "Objects", [f"position = {v3((x, y, 0))}", 'script = ExtResource("npc")', f'npc_name = "{title}"',
                  f"lines = PackedStringArray({quoted})", f"look_color = Color({color[0]}, {color[1]}, {color[2]}, 1)"] + list(extra))

    def flag_shown(self, name, parent, flag, when_set=True):
        """Узел-обёртка FlagShown: его дети есть в комнате только при флаге мира (или только без него). Дети — parent=f"{parent}/{name}"."""
        self.use("flagshown", "Script", "res://world/common/flag_shown.gd")
        self.node(name, 'type="Node3D"', parent, ['script = ExtResource("flagshown")', f'flag = &"{flag}"',
                  f"shown_when_set = {'true' if when_set else 'false'}"])

    def story_scene(self, name, pos, scene_id, lines, played="", look_at="", zoom=1.15, timeline="", reach=1.5, need="", skippable=True):
        """Катсцена-триггер StoryScene (§9): герой дошёл — полосы, камера на look_at (путь от узла), строки, диалог timeline."""
        self.use("storyscene", "Script", "res://world/common/story_scene.gd")
        quoted = ", ".join('"' + line + '"' for line in lines)
        props = [f"position = {v3(pos)}", 'script = ExtResource("storyscene")', f'scene_id = &"{scene_id}"']
        if played:
            props.append(f'played_flag = &"{played}"')
        if need:
            props.append(f'need_flag = &"{need}"')
        if reach != 1.5:
            props.append(f"reach = {reach}")
        if not skippable:
            props.append("skippable = false")
        if look_at:
            props.append(f'look_at_path = NodePath("{look_at}")')
        if zoom != 1.15:
            props.append(f"zoom = {zoom}")
        props.append(f"lines = PackedStringArray({quoted})")
        if timeline:
            props.append(f'timeline = &"{timeline}"')
        self.node(name, 'type="Node3D"', "Objects", props)

    def ladder(self, name, edge, y, height, exit_dir, wall=False, hurry=1.0):
        """Лестница боком к зрителю, прислонена к краю этажа (edge — x края, exit_dir — в какую сторону этаж).
        Под этажом можно пройти — она стоит за дорожкой; wall — под краем сплошная стена, тогда посередине. hurry — во сколько раз быстрее лезет."""
        self.node(name, 'type="Area3D"', "Objects", ladder_props(edge, y, height, exit_dir, wall, hurry))

    def hook_point(self, name, pos, kind=0):
        """Кольцо для крюка на цепи (HookPoint): 0 — притянуть, 1 — раскачать, 2 — на кромке стены."""
        self.node(name, 'type="Node3D"', "Objects", [f"position = {v3(pos)}", 'script = ExtResource("hookpoint")', f"kind = {kind}"])

    # --- ловушки (§8.14): спуск (TrapTrigger) + действия; ext_resource — только у комнат с ловушками
    def _traps(self):
        self.use("trap", "Script", "res://world/traps/trap_trigger.gd")
        self.use("launcher", "Script", "res://world/traps/arrow_launcher.gd")
        self.use("blade", "Script", "res://world/traps/swing_blade.gd")

    def trap_plate(self, name, pos, effects, width=1.2, depth=2.0, color=None, rearm=3.0):
        """Нажимная плита: наступил (или попал в неё ударом, стрелой, броском) — сработали effects (имена узлов в Objects)."""
        self._traps()
        props = [f"position = {v3(pos)}", 'script = ExtResource("trap")', "kind = 0", f"width = {width}", f"depth = {depth}",
                 f"rearm_time = {rearm}", "effects = Array[NodePath]([" + ", ".join(f'NodePath("../{e}")' for e in effects) + "])"]
        if color:
            props.append(f"plate_color = Color({color[0]}, {color[1]}, {color[2]}, 1)")
        self.node(name, 'type="Area3D"', "Objects", props)

    def tripwire(self, name, pos, effects, depth=2.6, height=0.32):
        """Растяжка поперёк хода: нить чуть блестит по углу камеры; задел — сработали effects, нить порвана до отдыха."""
        self._traps()
        self.node(name, 'type="Area3D"', "Objects", [f"position = {v3(pos)}", 'script = ExtResource("trap")', "kind = 1",
                  f"depth = {depth}", f"wire_height = {height}",
                  "effects = Array[NodePath]([" + ", ".join(f'NodePath("../{e}")' for e in effects) + "])"])

    def arrow_launcher(self, name, pos, direction, kind="", heights=(0.5, 1.1, 1.65), volleys=1, damage=16.0, face=True,
                       face_color=None):
        """Стреломёт: щели у грани стены, стрелы летят по x в сторону direction (±1); kind — id ArrowData."""
        self._traps()
        props = [f"position = {v3(pos)}", 'script = ExtResource("launcher")', f'arrow_kind = &"{kind}"', f"direction = {float(direction)}",
                 "heights = PackedFloat32Array(" + ", ".join(str(h) for h in heights) + ")", f"volleys = {volleys}",
                 f"damage = {damage}", f"with_face = {'true' if face else 'false'}"]
        if face_color:
            props.append(f"face_color = Color({face_color[0]}, {face_color[1]}, {face_color[2]}, 1)")
        self.node(name, 'type="Node3D"', "Objects", props)

    def swing_blade(self, name, pivot, length, rest_angle=1.47, tempo=2.6, damping=0.8, damage=45.0):
        """Маятник с лезвием топора: узел — подвес (обычно в толще потолка), лезвие ждёт задранным, край торчит."""
        self._traps()
        self.node(name, 'type="Node3D"', "Objects", [f"position = {v3(pivot)}", 'script = ExtResource("blade")', f"length = {length}",
                  f"rest_angle = {rest_angle}", f"tempo = {tempo}", f"damping = {damping}", f"damage = {damage}"])

    def boulder(self, name, pos, direction=1, look=0, radius=1.1, max_speed=9.0, damage=60.0, delay=1.2):
        """Катящийся валун (0) или сорвавшаяся вагонетка (1): спуск — гул и пыль, через delay катится в сторону direction."""
        self._traps()
        self.use("boulder", "Script", "res://world/traps/rolling_boulder.gd")
        self.node(name, 'type="Node3D"', "Objects", [f"position = {v3(pos)}", 'script = ExtResource("boulder")', f"look = {look}",
                  f"direction = {float(direction)}", f"radius = {radius}", f"max_speed = {max_speed}", f"damage = {damage}",
                  f"start_delay = {delay}"])

    def weak_wall(self, name, pos, size=(1.2, 3.0, 4.4), flag="", color=None):
        """Слабая стена: валун проламывает её и открывает ход (флаг — навсегда)."""
        self.use("weakwall", "Script", "res://world/traps/weak_wall.gd")
        props = [f"position = {v3(pos)}", 'script = ExtResource("weakwall")', f"size = {v3(size)}"]
        if flag:
            props.append(f'flag = &"{flag}"')
        if color:
            props.append(f"look_color = Color({color[0]}, {color[1]}, {color[2]}, 1)")
        self.node(name, 'type="StaticBody3D"', "Geometry", props)

    def firedamp(self, name, pos, size=(8.0, 4.0, 4.4), canary=(-4.6, 2.2, -0.9)):
        """Рудничный газ: невидимый карман; открытый огонь внутри (фонарь, огненная стрела) — взрыв."""
        self.use("firedamp", "Script", "res://world/traps/firedamp.gd")
        self.node(name, 'type="Node3D"', "Objects", [f"position = {v3(pos)}", 'script = ExtResource("firedamp")', f"size = {v3(size)}",
                  f"canary_at = {v3(canary)}"])

    def ambush(self, name, pos, enemy, scene, cover=0, enemy_props=(), held=False):
        """Засада со спины (§8.14): враг scene ждёт в укрытии (0 — стоячий гроб, 1 — вагонетка, 2 — груда костей)
        и выходит, когда герой прошёл мимо; перед этим укрытие вздрагивает. held — сама не срабатывает:
        врага выпускает комната-западня (trap_room)."""
        self.use("ambush", "Script", "res://world/traps/ambush.gd")
        self.enemy(enemy, scene, pos, ["dormant = true"] + list(enemy_props))
        self.node(name, 'type="Node3D"', "Objects", [f"position = {v3(pos)}", 'script = ExtResource("ambush")',
                  f'enemy = NodePath("../{enemy}")', f"cover = {cover}"] + (["held = true"] if held else []))

    def trap_room(self, name, pos, left, right, waves, bait="", reward="", flag="", height=8.0):
        """Комната-западня (§8.14): взял приманку bait (или вошёл, если её нет) — на left и right встают туманные
        стены, враги выходят волнами. waves — до трёх списков имён узлов в Objects: засады (ambush(..., held=True))
        или сами враги (западня спрячет их до своей волны). reward — узел, скрытый до победы; flag — «пройдена навсегда»."""
        self.use("trap_room", "Script", "res://world/traps/trap_room.gd")
        props = [f"position = {v3(pos)}", 'script = ExtResource("trap_room")', f"left_x = {left}", f"right_x = {right}", f"height = {height}"]
        if bait:
            props.append(f'bait = NodePath("../{bait}")')
        for i, wave in enumerate(waves[:3]):
            props.append(f"wave_{i + 1} = Array[NodePath]([" + ", ".join(f'NodePath("../{n}")' for n in wave) + "])")
        if reward:
            props.append(f'reward = NodePath("../{reward}")')
        if flag:
            props.append(f'clear_flag = &"{flag}"')
        self.node(name, 'type="Node3D"', "Objects", props)

    def crow_flock(self, name, pos, count=8, width=6.0, sentry=(1.5, 1.4, -1.5), z_near=-1.8, z_far=-3.6):
        """Вороны-сторожа (§8.14): стая клюёт в глубине кадра, сторож на столбе; громкое рядом — взлёт и шум для врагов."""
        self.use("crows", "Script", "res://world/traps/crow_flock.gd")
        self.node(name, 'type="Node3D"', "Objects", [f"position = {v3(pos)}", 'script = ExtResource("crows")', f"count = {count}",
                  f"width = {width}", f"sentry_at = {v3(sentry)}", f"z_near = {z_near}", f"z_far = {z_far}"])

    def shard(self, name, x, y, parent="Objects"):
        self.instance(name, parent, "shard", [f"position = Vector3({x}, {y}, 0)"])

    def chest(self, name, pos, reward, flag, items=(), poisoned=False):
        props = [f"position = {v3(pos)}", f"reward = {reward}", f'flag_id = &"{flag}"']
        if items:
            props.append("items = Array[StringName]([" + ", ".join(f'&"{i}"' for i in items) + "])")
        if poisoned:
            props.append("poisoned = true")
        self.instance(name, "Objects", "chest", props)

    def climate(self, kind):
        """Климат комнаты (§8.2): "cold" — холод (выносливость восстанавливается медленнее, пока герой не согрелся),
        "heat" — жара (зелье лечит слабее)."""
        self.room_props.append(f'climate = &"{kind}"')

    def warm_zone(self, name, pos, size=(5.0, 3.0, 4.4), campfire=True):
        """Тепло у огня (§8.2): в холодной комнате герой здесь согревается, тепло держится и после. Костёр зона
        складывает сама; campfire=False — если огонь рядом уже стоит."""
        self.use("warm_zone", "Script", "res://world/common/warm_zone.gd")
        self.node(name, 'type="Area3D"', "Objects", [f"position = {v3(pos)}", 'script = ExtResource("warm_zone")',
                  f"size = {v3(size)}"] + ([] if campfire else ["campfire = false"]))

    def mimic(self, name, pos, reward, flag="", items=(), first=False):
        """Мимик (§8.14): выглядит как сундук, кусает того, кто открыл; ударить заранее — проснётся оглушённым.
        reward — отзвуки, items — предметы внутри, flag — убит навсегда; first — первый в игре: не добивает (§5.3)."""
        self.use("mimic", "PackedScene", "res://actors/enemies/mimic.tscn")
        props = [f"position = {v3(pos)}", f"echoes = {reward}"]
        if items:
            props.append("items = Array[StringName]([" + ", ".join(f'&"{i}"' for i in items) + "])")
        if flag:
            props.append(f'flag_id = &"{flag}"')
        if first:
            props.append("non_lethal = true")
        self.instance(name, "Objects", "mimic", props)

    def note(self, name, x, y, title, lines):
        quoted = ", ".join('"' + line + '"' for line in lines)
        self.node(name, 'type="Area3D"', "Objects", [f"position = Vector3({x}, {y}, 0)", 'script = ExtResource("note")',
                  f'title = "{title}"', f"lines = PackedStringArray({quoted})"])

    def enemy(self, name, scene, pos, props=()):
        self.instance(name, "Objects", scene, [f"position = {v3(pos)}"] + list(props))

    # --- текст сцены
    def env_text(self, sid, e):
        return (f'[sub_resource type="Environment" id="{sid}"]\nbackground_mode = 1\nbackground_color = Color({e["bg"][0]}, {e["bg"][1]}, {e["bg"][2]}, 1)\n'
                f'ambient_light_source = 2\nambient_light_color = Color({e["amb"][0]}, {e["amb"][1]}, {e["amb"][2]}, 1)\nambient_light_energy = {e["amb_e"]}\n'
                f'tonemap_mode = 2\nglow_enabled = true\nglow_intensity = 0.7\nglow_bloom = 0.06\nfog_enabled = true\n'
                f'fog_light_color = Color({e["fog"][0]}, {e["fog"][1]}, {e["fog"][2]}, 1)\nfog_density = {e["fog_d"]}'
                + (f'\nfog_height = {e["fog_h"]}\nfog_height_density = {e["fog_hd"]}' if "fog_h" in e else ""))

    def text(self):
        if self.textured:
            self.ext.update(surface_textures(self.used))
        ext = [f'[ext_resource type="{kind}" path="{path}" id="{key}"]' for key, (kind, path) in self.ext.items()]
        subs = []
        for name in sorted(self.used):
            if self.textured and name in SURFACES:
                subs.append(surface_material(name, MATS[name]))
            elif name in MATS:
                c = MATS[name]
                extra = {"water": "\nroughness = 0.15\nmetallic = 0.2", "obsidian": "\nroughness = 0.08\nmetallic = 0.5"}.get(name, "\nroughness = 0.95")
                subs.append(f'[sub_resource type="StandardMaterial3D" id="Mat_{name}"]\nalbedo_color = Color({c[0]}, {c[1]}, {c[2]}, 1){extra}')
            elif name in GLOW:
                c, e = GLOW[name]
                subs.append(f'[sub_resource type="StandardMaterial3D" id="Mat_{name}"]\nalbedo_color = Color({c[0]}, {c[1]}, {c[2]}, 1)\nemission_enabled = true\n'
                            f'emission = Color({c[0]}, {c[1]}, {c[2]}, 1)\nemission_energy_multiplier = {e}')
            else:
                c, a = VEILS[name]
                if "Shader_mist" not in "".join(subs):
                    code = MIST_SHADER.replace("\\", "\\\\").replace('"', '\\"')
                    subs.insert(0, f'[sub_resource type="Shader" id="Shader_mist"]\ncode = "{code}"')
                subs.append(f'[sub_resource type="ShaderMaterial" id="Mat_{name}"]\nrender_priority = 0\nshader = SubResource("Shader_mist")\n'
                            f'shader_parameter/tint = Color({c[0]}, {c[1]}, {c[2]}, {a})')
        subs.append(self.env_text("Env_room", self.env))
        subs += self.subs
        head = [f"[gd_scene load_steps={len(ext) + len(subs) + 1} format=3]"] + ext + subs
        root = (f'[node name="{self.name}" type="Node3D"]\nscript = ExtResource("room")\nroom_id = &"{self.room_id}"\ncenter_x = 0.0\nwidth = {self.width}\n'
                f'mood = SubResource("Env_room")\nsun_color = Color({self.sun_color[0]}, {self.sun_color[1]}, {self.sun_color[2]}, 1)\nsun_energy = {self.sun_energy}'
                + "".join("\n" + prop for prop in self.room_props))
        containers = [f'[node name="{c}" type="Node3D" parent="."]' for c in ("Geometry", "Decor", "Spawns", "Objects")]
        return "\n\n".join(head + [root] + containers + self.nodes) + "\n"


def enemy_scene(script, root, subs, health, props, nodes, data=""):
    """Сцена врага: CharacterBody3D, Health и узлы модели. Hitbox/Hurtbox — ext 2_hitbox/3_hurtbox.
    data — имя ресурса EnemyData (data/enemies/<имя>.tres): свойства типа врага (стойкость, разворот,
    спина, парирование, отзвуки…) живут там, а не в props; props после data остаются поверх."""
    data_ext = f'\n[ext_resource type="Resource" path="res://data/enemies/{data}.tres" id="9_data"]' if data else ""
    data_prop = '\ndata = ExtResource("9_data")' if data else ""
    return f'''[gd_scene format=3]

[ext_resource type="Script" path="{script}" id="1_script"]
[ext_resource type="Script" path="res://combat/hitboxes/hitbox.gd" id="2_hitbox"]
[ext_resource type="Script" path="res://combat/hitboxes/hurtbox.gd" id="3_hurtbox"]
[ext_resource type="Script" path="res://combat/damage/health.gd" id="4_health"]{data_ext}

{subs}

{root}
script = ExtResource("1_script"){data_prop}
{props}

{nodes}

[node name="Health" type="Node" parent="."]
script = ExtResource("4_health")
max_health = {health}
'''


def mesh_node(name, parent, mesh, pos, rot_z=0.0):
    c, s = math.cos(rot_z), math.sin(rot_z)
    basis = f"{round(c, 4)}, {round(s, 4)}, 0, {round(-s, 4)}, {round(c, 4)}, 0, 0, 0, 1" if rot_z else "1, 0, 0, 0, 1, 0, 0, 0, 1"
    return f'[node name="{name}" type="MeshInstance3D" parent="{parent}"]\ntransform = Transform3D({basis}, {pos[0]}, {pos[1]}, {pos[2]})\nmesh = SubResource("{mesh}")'


def node3d(name, parent, pos):
    return f'[node name="{name}" type="Node3D" parent="{parent}"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {pos[0]}, {pos[1]}, {pos[2]})'


def box_mesh(sid, size, mat=None):
    line = f'\nmaterial = SubResource("{mat}")' if mat else ""
    return f'[sub_resource type="BoxMesh" id="{sid}"]{line}\nsize = Vector3({size[0]}, {size[1]}, {size[2]})'


def box_shape(sid, size):
    return f'[sub_resource type="BoxShape3D" id="{sid}"]\nsize = Vector3({size[0]}, {size[1]}, {size[2]})'


def material(sid, color, emission=0.0, alpha=1.0):
    text = f'[sub_resource type="StandardMaterial3D" id="{sid}"]\nalbedo_color = Color({color[0]}, {color[1]}, {color[2]}, {alpha})'
    if alpha < 1.0:
        text += "\ntransparency = 1"
    if emission:
        text += f"\nemission_enabled = true\nemission = Color({color[0]}, {color[1]}, {color[2]}, 1)\nemission_energy_multiplier = {emission}"
    return text


def hitbox_nodes(parent, shape, pos, damage, knockback, name="AttackHitbox"):
    return (f'[node name="{name}" type="Area3D" parent="{parent}"]\ncollision_layer = 0\ncollision_mask = 2\nscript = ExtResource("2_hitbox")\n'
            f'damage = {damage}\nknockback = {knockback}\n\n'
            f'[node name="Shape" type="CollisionShape3D" parent="{parent}/{name}"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {pos[0]}, {pos[1]}, {pos[2]})\n'
            f'shape = SubResource("{shape}")')


def hurtbox_nodes(shape, y):
    return (f'[node name="Hurtbox" type="Area3D" parent="."]\ncollision_layer = 4\ncollision_mask = 0\nscript = ExtResource("3_hurtbox")\n\n'
            f'[node name="Shape" type="CollisionShape3D" parent="Hurtbox"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, {y}, 0)\n'
            f'shape = SubResource("{shape}")')


def collision_node(shape, y):
    return (f'[node name="Collision" type="CollisionShape3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, {y}, 0)\n'
            f'shape = SubResource("{shape}")')
