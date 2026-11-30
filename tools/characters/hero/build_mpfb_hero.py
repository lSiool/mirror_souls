"""Герой на MPFB2 (этап B плана героя): мужчина в трусах на скелете «game engine» — 16 и 22 года для сравнения
и опоры старения лица (18, 26, 35, 55): одна база, возраст — макрос MakeHuman + цели лица (FACE).

  "D:\\Blender\\blender.exe" -b --python tools/characters/hero/build_mpfb_hero.py -- <out.blend> [glb_dir]
  "D:\\Blender\\blender.exe" -b --python tools/characters/hero/build_mpfb_hero.py -- <hero_muscle.blend> --muscle

Нужно расширение MPFB (extensions.blender.org) и набор makehuman_system_assets (CC0) в папке данных MPFB.
Все взятые ассеты — из набора system assets, CC0. Трусов-мужских в наборах CC0 нет, поэтому трусы
вырезаются из самой базовой сетки MakeHuman (CC0) и чуть отодвигаются от тела — свои, без чужой лицензии.
С glb_dir — ещё и .glb каждого возраста (модификаторы применены) для снимков сравнения.
С --muscle — уровни выразительности тела (MUSCLE_LEVELS) на 16 и 22 года в ряд: коллекции MUSCLE_<лет>_<уровень>."""
import bpy, sys, os
from mathutils import Vector

from bl_ext.blender_org.mpfb.services import HumanService, LocationService, TargetService
# Модуль общий: build_hero_base.py берёт отсюда возраст, лицо, мышцы и бельё (import build_mpfb_hero).

# Возраст в макросе MakeHuman: 0.1875 = 11 лет (цель «ребёнок»), 0.5 = 25 лет («юноша»), 1.0 = 90 лет.
# Между 11 и 25 MakeHuman смешивает линейно, и в 16 лет герой на две трети ребёнок — выглядит на 12–13.
# Взросление на деле идёт быстрее: доля «юноши» по годам — своя кривая, к 16 годам ~70 %.
MATURITY = [(11, 0.0), (14, 0.45), (16, 0.7), (18, 0.85), (22, 0.96), (25, 1.0)]


def maturity(years):
    """Доля взрослого «юноши» в облике, 0..1."""
    for (y0, f0), (y1, f1) in zip(MATURITY, MATURITY[1:]):
        if years <= y1:
            return f0 + (f1 - f0) * (max(years, y0) - y0) / (y1 - y0)
    return 1.0


def age_macro(years):
    if years >= 25:
        return 0.5 + (years - 25.0) / 65.0 * 0.5
    return 0.1875 + maturity(years) * 0.3125

AGES = [16, 18, 22, 26, 35, 55]  # 16 и 22 — сравнение; остальные — опоры старения лица (план героя)
SPACING = 1.2

# Возраст лица. Макрос MakeHuman между 16 и 22 почти не меняет голову, поэтому возраст читается целями
# лица: подросток — круглее щёки, мельче нос и подбородок, тоньше шея, крупнее глаза; дальше скулы,
# челюсть и нос крепнут, щёки худеют, к 35 появляются мешки под глазами, к 55 — носогубные складки,
# опущенные уголки рта, брови ниже, уши крупнее. Опоры по годам, между ними линейно; число со знаком:
# «+» — вторая цель пары, «−» — первая. Пары: (цель при «−», цель при «+»).
FACE_ANCHORS = [14, 18, 26, 35, 55]
FACE = {
    ("head-age-decr", "head-age-incr"):                 [-0.5, -0.3, 0.1, 0.4, 0.8],
    ("l-cheek-volume-decr", "l-cheek-volume-incr"):     [0.3, 0.15, -0.1, -0.25, -0.35],
    ("r-cheek-volume-decr", "r-cheek-volume-incr"):     [0.3, 0.15, -0.1, -0.25, -0.35],
    ("l-cheek-bones-decr", "l-cheek-bones-incr"):       [-0.25, -0.1, 0.25, 0.35, 0.4],
    ("r-cheek-bones-decr", "r-cheek-bones-incr"):       [-0.25, -0.1, 0.25, 0.35, 0.4],
    ("chin-prominent-decr", "chin-prominent-incr"):     [-0.2, -0.1, 0.15, 0.2, 0.2],
    ("chin-width-decr", "chin-width-incr"):             [-0.25, -0.12, 0.2, 0.3, 0.3],
    ("chin-height-decr", "chin-height-incr"):           [-0.12, -0.06, 0.05, 0.1, 0.15],
    ("nose-scale-vert-decr", "nose-scale-vert-incr"):   [-0.18, -0.1, 0.05, 0.15, 0.3],
    ("nose-volume-decr", "nose-volume-incr"):           [-0.12, -0.06, 0.0, 0.1, 0.25],
    ("l-eye-scale-decr", "l-eye-scale-incr"):           [0.12, 0.06, 0.0, -0.05, -0.1],
    ("r-eye-scale-decr", "r-eye-scale-incr"):           [0.12, 0.06, 0.0, -0.05, -0.1],
    ("l-eye-bag-decr", "l-eye-bag-incr"):               [-0.2, -0.1, 0.05, 0.35, 0.7],
    ("r-eye-bag-decr", "r-eye-bag-incr"):               [-0.2, -0.1, 0.05, 0.35, 0.7],
    ("mouth-laugh-lines-in", "mouth-laugh-lines-out"):  [0.0, 0.0, 0.0, 0.3, 0.7],
    ("mouth-angles-up", "mouth-angles-down"):           [0.0, 0.0, 0.0, 0.1, 0.35],
    ("eyebrows-trans-down", "eyebrows-trans-up"):       [0.1, 0.05, 0.0, -0.1, -0.2],
    ("neck-scale-horiz-decr", "neck-scale-horiz-incr"): [-0.25, -0.12, 0.1, 0.2, 0.2],
    ("neck-double-decr", "neck-double-incr"):           [0.0, 0.0, 0.0, 0.0, 0.2],
    ("l-ear-scale-decr", "l-ear-scale-incr"):           [-0.05, 0.0, 0.0, 0.1, 0.25],
    ("r-ear-scale-decr", "r-ear-scale-incr"):           [-0.05, 0.0, 0.0, 0.1, 0.25],
}
SKINS = [(30, "young_caucasian_male"), (48, "middleage_caucasian_male"), (999, "old_caucasian_male")]  # до лет


def face_value(curve, years):
    a = FACE_ANCHORS
    if years <= a[0]:
        return curve[0]
    for i in range(len(a) - 1):
        if years <= a[i + 1]:
            t = (years - a[i]) / (a[i + 1] - a[i])
            return curve[i] + (curve[i + 1] - curve[i]) * t
    return curve[-1]


def apply_face_age(basemesh, years):
    for (neg, pos), curve in FACE.items():
        v = face_value(curve, years)
        if abs(v) < 0.005:
            continue
        name = pos if v > 0 else neg
        path = TargetService.target_full_path(name)
        if not path:
            raise IOError(f"нет цели {name}")
        TargetService.load_target(basemesh, path, weight=abs(v))
DATA = LocationService.get_user_data()
ASSETS = [  # (тип MPFB, путь в папке данных) — всё CC0 из makehuman_system_assets
    ("Eyes", "eyes/high-poly/high-poly.mhclo"),
    ("Eyebrows", "eyebrows/eyebrow001/eyebrow001.mhclo"),
    ("Eyelashes", "eyelashes/eyelashes01/eyelashes01.mhclo"),
    ("Teeth", "teeth/teeth_base/teeth_base.mhclo"),
    ("Tongue", "tongue/tongue01/tongue01.mhclo"),
    ("Hair", "hair/short02/short02.mhclo"),
]
# Выразительность тела (после выбора MPFB2): «немного мышц, немного жизни». Не культурист: жир не растёт,
# вес даже чуть ниже — рельеф проступает. Макрос muscle/weight/proportions — для взрослого; relief —
# множитель локальных целей RELIEF. Мышечность растёт по кривой взросления: доля g = maturity²
# (16 лет ≈ 0.49 — жилистый худой подросток, мышцы намечены; 22 ≈ 0.92 — крепкий, тренированный).
BASE_LEVEL = "medium"  # опорный уровень героя (выбор автора 2026-11-30): по нему садится броня; диапазон — позже ключами формы
LOWERLEG_STRONG, DORSI_STRONG = 3.0, 3.3  # множители relief для икр и широчайших у сильного уровня
MUSCLE_LEVELS = {
    "light":  {"muscle": 0.70, "weight": 0.46, "proportions": 0.60, "relief": 1.5},
    "medium": {"muscle": 0.85, "weight": 0.43, "proportions": 0.70, "relief": 3.0},
    "strong": {"muscle": 1.00, "weight": 0.40, "proportions": 0.80, "relief": 4.5,
               # Автор: икры у сильного — перебор, как у среднего; широчайшие — едва больше среднего.
               # Икры — множитель как у среднего: по замеру measure_muscle.py обхват тот же (37,2 и 37,4 см у 22 лет),
               # макрос muscle икру почти не растит. Широчайшие — 3.3, чуть больше среднего (3.0).
               "override": {"*-lowerleg-muscle-incr": LOWERLEG_STRONG, "torso-muscle-dorsi-incr": DORSI_STRONG}},
}
RELIEF = {  # цель → вес на единицу relief у взрослого; «*-» — пара l-/r-
    "torso-muscle-pectoral-incr": 0.12,       # грудь
    "torso-muscle-dorsi-incr": 0.12,          # широчайшие — спина
    "torso-vshape-incr": 0.10,                # V-силуэт
    "measure-shoulder-dist-incr": 0.05,       # плечи шире
    "*-upperarm-shoulder-muscle-incr": 0.15,  # дельты
    "*-upperarm-muscle-incr": 0.16,           # бицепс, трицепс (было 0.10 — автор: «руки сильно худые»)
    "measure-upperarm-circ-incr": 0.08,       # обхват плеча
    "*-lowerarm-muscle-incr": 0.17,           # предплечья (было 0.12)
    "*-upperleg-muscle-incr": 0.08,           # бёдра
    "*-lowerleg-muscle-incr": 0.15,           # икры
    "stomach-tone-incr": 0.15,                # подтянутый живот
    "pelvis-tone-incr": 0.10,
    "buttocks-volume-incr": 0.05,
    "measure-neck-circ-incr": 0.08,           # шея крепче (ширину шеи по возрасту задаёт FACE)
}


def muscle_growth(years):
    return maturity(years) ** 2


def muscle_macro(level, years):
    lv, g = MUSCLE_LEVELS[level], muscle_growth(years)
    return {"muscle": 0.5 + (lv["muscle"] - 0.5) * g,
            "weight": lv["weight"] - (1.0 - g) * 0.12,  # подросток суше и тоньше
            "proportions": 0.5 + (lv["proportions"] - 0.5) * g}


def apply_relief(basemesh, level, years):
    lv, g = MUSCLE_LEVELS[level], muscle_growth(years)
    for name, w in RELIEF.items():
        k = lv.get("override", {}).get(name, lv["relief"]) * g
        for n in ([name.replace("*", s, 1) for s in ("l", "r")] if name.startswith("*") else [name]):
            path = TargetService.target_full_path(n)
            if not path:
                raise IOError(f"нет цели {n}")
            TargetService.load_target(basemesh, path, weight=w * k)


ARM_BONES = ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky", "clavicle")


def to_collection(objs, name):
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    for o in objs:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        col.objects.link(o)
    return col


def make_briefs(basemesh, rig, years):
    """Трусы из грани базовой сетки: таз и верх бёдер, без рук; отступ от кожи, своя ткань."""
    dg = bpy.context.evaluated_depsgraph_get()
    bpy.ops.object.select_all(action="DESELECT")
    src = basemesh.copy()
    src.data = basemesh.data.copy()
    bpy.context.scene.collection.objects.link(src)
    src.modifiers.clear()
    src.parent = None
    src.matrix_world = basemesh.matrix_world.copy()
    if src.data.shape_keys:  # форма тела по возрасту — смесь ключей, потом ключи убрать
        src.shape_key_add(name="mix", from_mix=True)
        mix = src.data.shape_keys.key_blocks["mix"].data
        co = [mix[i].co.copy() for i in range(len(mix))]
        src.shape_key_clear()
        for i, v in enumerate(src.data.vertices):
            v.co = co[i]
    me = src.data
    gi = {g.index: g.name for g in src.vertex_groups}
    body = src.vertex_groups.get("body")
    pb = rig.pose.bones
    mw = rig.matrix_world
    thigh = (mw @ pb["thigh_l"].head).z
    waist = (mw @ pb["spine_01"].head).z
    lo, hi = thigh - 0.09, waist + 0.015
    keep = []
    for v in me.vertices:
        w = {gi[g.group]: g.weight for g in v.groups}
        arm = any(w.get(n, 0) > 0.01 for n in w if n.startswith(ARM_BONES))
        in_body = body is not None and w.get("body", 0) > 0.5
        z = (src.matrix_world @ v.co).z
        keep.append(in_body and not arm and lo <= z <= hi)
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    dead = [f for f in bm.faces if not all(keep[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    mid = (lo + hi) / 2
    inv = src.matrix_world.inverted()
    for v in bm.verts:  # край по граням зубчатый — кромку на ровную высоту пояса и штанин
        if v.is_boundary:
            w = src.matrix_world @ v.co
            w.z = hi if w.z > mid else lo
            v.co = inv @ w
    bm.normal_update()
    for v in bm.verts:  # отступ от кожи: ткань сидит свободно, не впритык
        v.co += v.normal * 0.006
    bm.to_mesh(me); bm.free()
    for g in [g for g in src.vertex_groups if g.name not in pb]:
        src.vertex_groups.remove(g)
    src.name = me.name = f"hero_{years}_briefs"
    mat = bpy.data.materials.new(f"linen_{years}")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.62, 0.55, 0.42, 1)
    bsdf.inputs["Roughness"].default_value = 0.9
    me.materials.clear(); me.materials.append(mat)
    sol = src.modifiers.new("Solidify", "SOLIDIFY"); sol.thickness = 0.003; sol.offset = 1
    arm = src.modifiers.new("Armature", "ARMATURE"); arm.object = rig
    src.parent = rig
    src.matrix_parent_inverse = rig.matrix_world.inverted()
    return src


def build(years, x, level=None, compare=False):
    """compare=True — вариант для ряда уровней мышц: имя и коллекция с уровнем (MUSCLE_<лет>_<уровень>)."""
    tag = f"{years}_{level}" if compare else f"{years}"
    macro = {"gender": 1.0, "age": age_macro(years), "muscle": 0.5, "weight": 0.5, "proportions": 0.5,
             "height": 0.5, "cupsize": 0.5, "firmness": 0.5,
             "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0}}
    if level is not None:
        macro.update(muscle_macro(level, years))
    before = set(bpy.data.objects)
    basemesh = HumanService.create_human(scale=0.1, macro_detail_dict=macro)
    apply_face_age(basemesh, years)  # до скелета и ассетов: они подгоняются под готовую форму
    if level is not None:
        apply_relief(basemesh, level, years)
    basemesh.name = f"hero_{tag}_body"
    rig = HumanService.add_builtin_rig(basemesh, "game_engine")
    rig.name = rig.data.name = f"hero_{tag}_rig"
    skin = next(n for upto, n in SKINS if years < upto)
    HumanService.set_character_skin(os.path.join(DATA, "skins", skin, skin + ".mhmat"), basemesh, skin_type="GAMEENGINE")
    for kind, rel in ASSETS:
        path = os.path.join(DATA, rel)
        obj = HumanService.add_mhclo_asset(path, basemesh, asset_type=kind, subdiv_levels=0, material_type="MAKESKIN")
        obj.name = f"hero_{tag}_{kind.lower()}"
    make_briefs(basemesh, rig, tag)
    rig.location.x = x
    new = [o for o in bpy.data.objects if o not in before]
    to_collection(new, f"MUSCLE_{tag}" if compare else f"MPFB_{years}")
    return rig, new


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    muscle = "--muscle" in args
    args = [a for a in args if a != "--muscle"]
    out = args[0]
    glb_dir = args[1] if len(args) > 1 and not muscle else None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
    if muscle:
        order = [(y, lv) for y in (16, 22) for lv in MUSCLE_LEVELS]
        for i, (y, lv) in enumerate(order):
            build(y, (i - (len(order) - 1) / 2) * SPACING, lv, compare=True)
    else:
        X = {y: (i - (len(AGES) - 1) / 2) * SPACING for i, y in enumerate(AGES)}
        built = {y: build(y, X[y], BASE_LEVEL) for y in AGES}
    bpy.context.view_layer.update()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.file.pack_all()  # текстуры MPFB лежат в AppData — внутрь файла, чтобы .blend был самодостаточным
    bpy.ops.wm.save_as_mainfile(filepath=out)
    print("SAVED", out)

    if glb_dir:
        os.makedirs(glb_dir, exist_ok=True)
        for years, (rig, objs) in ((y, built[y]) for y in (16, 22)):
            bpy.ops.object.select_all(action="DESELECT")
            rig.location.x = 0
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = rig
            path = os.path.join(glb_dir, f"hero_mpfb_{years}.glb")
            bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True)
            rig.location.x = X[years]
            print("GLB", path)


if __name__ == "__main__":
    main()
