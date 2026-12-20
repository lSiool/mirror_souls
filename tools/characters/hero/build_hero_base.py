"""Основа тела героя для игры (этап C): одна сетка MPFB2 на скелете манекена UAL (to_ual_skeleton), ключи формы, части тела, слои.

  "$MS_BLENDER" -b --python tools/characters/hero/build_hero_base.py -- <hero.glb> [<hero_base.blend>]

База — 22 года, средний уровень мышц (BASE_LEVEL), среднее телосложение. Ключи формы на теле и на каждом слое:
  build_thin, build_heavy             — телосложение от макроса weight (мышцы те же);
  age_14 … age_55                     — тело того возраста: лицо (FACE) + мышечность по кривой взросления;
  muscle_less, muscle_more            — лёгкий и сильный уровень мышц относительно среднего.
Значение 1 — тело варианта целиком. Рост в ключах не меняется: каждый вариант приведён к росту базы
масштабом от пола (в игре рост ведёт скелет, AgeLook.body_scale).
Части тела — материалы-поверхности одной сетки (skin_head … skin_feet), текстура кожи у всех общая;
граница — по главной кости вершин грани: шея, плечо, запястье, пах, щиколотка.
Слои — отдельные сетки на том же скелете с теми же ключами: hero_underwear, hero_eyes, hero_brows, hero_lashes,
hero_teeth, hero_tongue, hero_hair_short02. Ключи слоёв MakeHuman — штатной подгонкой MPFB под форму тела
(ClothesService.fit_clothes_to_human), белья — модификатором Surface Deform.
Общее с этапом B (возраст, лицо, мышцы, бельё) — из build_mpfb_hero.py. Ассеты — CC0 (см. COMPARE.md)."""
import bpy, bmesh, sys, os
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_mpfb_hero as H
from bl_ext.blender_org.mpfb.services import HumanService, ClothesService

BASE_YEARS = 22
THIN_WEIGHT, HEAVY_WEIGHT = 0.0, 0.8  # макрос weight для build_thin / build_heavy (у базы ≈0.42); 0.2 почти не читался
KEYS = [  # имя ключа: (лет, уровень мышц, вес или None — как у уровня)
    ("build_thin", BASE_YEARS, H.BASE_LEVEL, THIN_WEIGHT),
    ("build_heavy", BASE_YEARS, H.BASE_LEVEL, HEAVY_WEIGHT),
    *[(f"age_{y}", y, H.BASE_LEVEL, None) for y in (14, 16, 18, 26, 35, 55)],
    ("muscle_less", BASE_YEARS, "light", None),
    ("muscle_more", BASE_YEARS, "strong", None),
]
# Части тела: кость → поверхность. Шея с головой (ворот), ключица с торсом (шов — на плече).
REGIONS = ["skin_head", "skin_torso", "skin_arms", "skin_hands", "skin_legs", "skin_feet"]
REGION_OF = [("head", 0), ("neck", 0), ("spine", 1), ("pelvis", 1), ("clavicle", 1), ("Root", 1),
             ("upperarm", 2), ("lowerarm", 2), ("hand", 3), ("thumb", 3), ("index", 3), ("middle", 3),
             ("ring", 3), ("pinky", 3), ("thigh", 4), ("calf", 4), ("foot", 5), ("ball", 5)]
LAYERS = {"eyes": "hero_eyes", "eyebrows": "hero_brows", "eyelashes": "hero_lashes", "teeth": "hero_teeth",
          "tongue": "hero_tongue", "hair": "hero_hair_short02", "briefs": "hero_underwear"}
MAX_TEXTURE = 2048


def mix_coords(obj):
    """Форма сетки со всеми ключами по их текущим весам, (N, 3)."""
    me = obj.data
    if not me.shape_keys:
        a = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", a)
        return a.reshape(-1, 3)
    kb = obj.shape_key_add(name="__mix", from_mix=True)
    a = np.empty(len(me.vertices) * 3); kb.data.foreach_get("co", a)
    obj.shape_key_remove(kb)
    return a.reshape(-1, 3)


def variant_coords(years, level, weight):
    """Отдельный MPFB-человек варианта → координаты его тела; сам человек удаляется."""
    macro = {"gender": 1.0, "age": H.age_macro(years), "muscle": 0.5, "weight": 0.5, "proportions": 0.5,
             "height": 0.5, "cupsize": 0.5, "firmness": 0.5, "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0}}
    macro.update(H.muscle_macro(level, years))
    if weight is not None:
        macro["weight"] = weight
    bm = HumanService.create_human(scale=0.1, macro_detail_dict=macro)
    H.apply_face_age(bm, years)
    H.apply_relief(bm, level, years)
    co = mix_coords(bm)
    me = bm.data
    bpy.data.objects.remove(bm)
    bpy.data.meshes.remove(me)
    return co


def normalize_height(co, body_idx, height, floor):
    """Тот же рост, что у базы: масштаб от пола под ногами."""
    z = co[body_idx, 2]
    s = height / (z.max() - z.min())
    out = co.copy()
    out[:, 2] -= z.min()
    out *= s
    out[:, 2] += floor
    return out


def add_keys(obj, base, keys):
    """Basis = base, ключи — абсолютные формы (N, 3)."""
    obj.shape_key_clear()
    obj.data.vertices.foreach_set("co", base.ravel())
    obj.shape_key_add(name="Basis", from_mix=False)
    for name, co in keys.items():
        kb = obj.shape_key_add(name=name, from_mix=False)
        kb.data.foreach_set("co", co.ravel())
        kb.value = 0.0
    obj.data.update()


def set_key(obj, name):
    for kb in obj.data.shape_keys.key_blocks[1:]:
        kb.value = 1.0 if kb.name == name else 0.0
    obj.data.update()
    bpy.context.view_layer.update()


def apply_modifier(obj, name):
    with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj]):
        bpy.ops.object.modifier_apply(modifier=name)


def assign_regions(body, skin_mat):
    """Поверхности по частям тела: у грани — часть с наибольшим суммарным весом её вершин."""
    mats = []
    for name in REGIONS:
        m = skin_mat.copy(); m.name = name; mats.append(m)
    body.data.materials.clear()
    for m in mats:
        body.data.materials.append(m)
    region_of_group = {}
    for g in body.vertex_groups:
        for prefix, r in REGION_OF:
            if g.name.startswith(prefix) and g.name in body.parent.data.bones:
                region_of_group[g.index] = r
                break
    vert_region = np.zeros((len(body.data.vertices), len(REGIONS)))
    for v in body.data.vertices:
        for g in v.groups:
            r = region_of_group.get(g.group)
            if r is not None:
                vert_region[v.index, r] += g.weight
    for p in body.data.polygons:
        p.material_index = int(vert_region[list(p.vertices)].sum(axis=0).argmax())


def delete_helpers(body):
    """Служебная геометрия MakeHuman (помощники одежды, зубов) — вон; ключи формы bmesh сохраняет."""
    g = body.vertex_groups["body"].index
    keep = np.zeros(len(body.data.vertices), bool)
    for v in body.data.vertices:
        keep[v.index] = any(e.group == g and e.weight > 0.5 for e in v.groups)
    bm = bmesh.new(); bm.from_mesh(body.data); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context="VERTS")
    bm.to_mesh(body.data); bm.free()
    for m in [m for m in body.modifiers if m.type == "MASK"]:
        body.modifiers.remove(m)


## Скелет манекена UAL: клипы UAL играются на герое как на манекене, без пересчёта поз в Godot.
## У MPFB поза покоя — A-поза (руки вниз, локти и стопы повёрнуты), у UAL — T-поза; Godot переносит повороты
## между разными позами покоя приближённо — ломались плечи, стопы, колени. Поэтому тело ставится в позу покоя
## манекена (кости рук и ног доворачиваются до направления костей UAL — без скрутки вдоль кости), форма с ключами
## запекается в этой позе, а скелет заменяется копией скелета UAL с суставами героя: оси костей те же, что у UAL.
UAL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "characters", "mannequin", "ual1.glb")
UAL_NAME = {"Root": "root", "head": "Head"}  # MPFB → UAL, остальные имена совпадают
# Доворачиваются только руки и ноги: от них клипы ждут T-позу. Таз, позвоночник, шея и ключицы остаются в позе MPFB:
# у манекена таз наклонён на ~15° и ключицы отведены назад — довернув их, тело прогибалось в пояснице и горбилось
# на плечах (замечание автора). Оси этих костей всё равно берутся у UAL, кожа просто следует за ними.
POSED = ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky", "thigh", "calf", "foot", "ball")


def ual_reference():
    """Кости манекена: имя → (родитель, поворот в мире 3×3, длина, голова в мире)."""
    before = set(bpy.data.objects)
    actions = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=UAL)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    ref = {}
    for b in arm.data.bones:
        m = arm.matrix_world @ b.matrix_local
        ref[b.name] = (b.parent.name if b.parent else None, m.to_3x3().normalized(), b.length * arm.matrix_world.to_scale().x,
                       m.translation.copy())
    for o in new:
        bpy.data.objects.remove(o)
    for a in [a for a in bpy.data.actions if a not in actions]:
        bpy.data.actions.remove(a)
    return ref


def bake_pose(objs):
    """Форма сеток в текущей позе скелета — в новую позу покоя, каждый ключ формы отдельно."""
    dg = bpy.context.evaluated_depsgraph_get()
    for obj in objs:
        names = [kb.name for kb in obj.data.shape_keys.key_blocks[1:]] if obj.data.shape_keys else []
        shapes = {}
        for name in [None] + names:
            if names:
                set_key(obj, name)
            dg.update()
            ev = obj.evaluated_get(dg)
            me = ev.to_mesh(); a = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", a); ev.to_mesh_clear()
            shapes[name] = (np.linalg.inv(np.array(obj.matrix_world)) @ np.c_[a.reshape(-1, 3), np.ones(len(a) // 3)].T).T[:, :3]
        base = shapes.pop(None)
        if names:
            set_key(obj, None)
            add_keys(obj, base, shapes)
        else:
            obj.data.vertices.foreach_set("co", base.ravel()); obj.data.update()


def to_ual_skeleton(rig, objs):
    from mathutils import Matrix, Vector
    ref = ual_reference()
    # 1. Поза: каждая кость MPFB — по направлению кости UAL (кратчайший поворот, без скрутки).
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    order = sorted(rig.pose.bones, key=lambda pb: len(pb.parent_recursive))
    for pb in order:
        name = UAL_NAME.get(pb.name, pb.name)
        if name not in ref or not name.startswith(POSED):
            continue
        m = rig.matrix_world @ pb.matrix
        rot = m.to_3x3().normalized()
        q = rot.col[1].normalized().rotation_difference(ref[name][1].col[1].normalized())
        pb.matrix = rig.matrix_world.inverted() @ Matrix.LocRotScale(m.translation, q.to_matrix() @ rot, Vector((1, 1, 1)))
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    bake_pose(objs)
    heads = {UAL_NAME.get(pb.name, pb.name): (rig.matrix_world @ pb.matrix).translation.copy() for pb in rig.pose.bones}
    lengths = {UAL_NAME.get(b.name, b.name): b.length for b in rig.data.bones}
    # 2. Скелет UAL с суставами героя: оси как у UAL, головы и длины — из позы MPFB, концевые кости — от родителя.
    scale = lengths["thigh_l"] / ref["thigh_l"][2]
    data = bpy.data.armatures.new("Armature")
    new = bpy.data.objects.new("Armature", data)
    bpy.context.scene.collection.objects.link(new)
    bpy.context.view_layer.objects.active = new
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (parent, rot, length, head) in ref.items():  # glTF кладёт родителей раньше детей
        eb = data.edit_bones.new(name)
        if name in heads:
            pos, ln = heads[name], lengths[name]
        else:  # концевые: index_04_leaf_l, ball_leaf_l …
            pos, ln = data.edit_bones[parent].tail.copy(), length * scale
        eb.matrix = Matrix.LocRotScale(pos, rot, Vector((1, 1, 1)))
        eb.length = ln
        if parent:
            eb.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    # 3. Сетки — на новый скелет; группы весов по именам UAL.
    for obj in objs:
        for old, name in UAL_NAME.items():
            g = obj.vertex_groups.get(old)
            if g:
                g.name = name
        obj.parent = new
        obj.matrix_parent_inverse.identity()
        for mod in obj.modifiers:
            if mod.type == "ARMATURE":
                mod.object = new
    old_data = rig.data
    bpy.data.objects.remove(rig)
    bpy.data.armatures.remove(old_data)
    print("UAL skeleton:", len(data.bones), "bones, scale to mannequin", round(scale, 3))
    return new


## Прозрачность «отрезом», а не смешиванием: у смешивания в Godot карточки волос сортируются как попало
## и сквозь причёску просвечивает кожа. Экспорт glTF узнаёт отрез по узлу Math «Round» перед Alpha (MASK, 0.5).
ALPHA_CLIP = ("hero_hair_short02", "hero_eyes")


def alpha_clip(mat):
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    link = next((l for l in nt.links if l.to_socket == bsdf.inputs["Alpha"]), None)
    if link is None:
        return
    rnd = nt.nodes.new("ShaderNodeMath"); rnd.operation = "ROUND"
    nt.links.new(link.from_socket, rnd.inputs[0])
    nt.links.new(rnd.outputs[0], bsdf.inputs["Alpha"])


def build_base(extra=None):
    """Тело, слои и ключи формы на скелете манекена. extra(body, rig) → [сетки] — вещи из тела (build_hero_wear.py):
    вызывается, пока у тела есть ключи, поверхности и помощники MakeHuman, до пересадки на скелет UAL;
    их сетки проходят ту же чистку и ту же пересадку. Возвращает (rig, body, layers, extra_objs)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")

    variants = {name: variant_coords(y, lv, w) for name, y, lv, w in KEYS}
    rig, objs = H.build(BASE_YEARS, 0.0, H.BASE_LEVEL)
    body = next(o for o in objs if o.name.endswith("_body"))
    layers = {kind: next(o for o in objs if o.name == f"hero_{BASE_YEARS}_{kind}") for kind in LAYERS}

    # Тело: формы MPFB — в Basis, свои ключи поверх, все одного роста с базой.
    base = mix_coords(body)
    gi = body.vertex_groups["body"].index
    body_idx = np.array([v.index for v in body.data.vertices if any(e.group == gi and e.weight > 0.5 for e in v.groups)])
    z = base[body_idx, 2]
    height, floor = z.max() - z.min(), z.min()
    keys = {name: normalize_height(co, body_idx, height, floor) for name, co in variants.items()}
    add_keys(body, base, keys)
    for name, co in keys.items():
        dz = co[body_idx, 2]
        print(f"KEY {name:12s} рост {dz.max() - dz.min():.4f} (база {height:.4f}), сдвиг max {np.abs(co - base).max():.4f} м")

    # Слои MakeHuman: форма под каждый ключ — подгонкой MPFB.
    layer_keys = {kind: {} for kind in LAYERS}
    for name in [k[0] for k in KEYS] + [None]:
        set_key(body, name)
        for kind, obj in layers.items():
            if kind == "briefs":
                continue
            ClothesService.fit_clothes_to_human(obj, body, set_parent=False)
            co = mix_coords(obj)
            if name is None:
                layer_keys[kind]["__base"] = co
            else:
                layer_keys[kind][name] = co
    for kind, obj in layers.items():
        if kind != "briefs":
            base_co = layer_keys[kind].pop("__base")
            add_keys(obj, base_co, layer_keys[kind])

    # Бельё: толщину применить, потом Surface Deform по телу под каждый ключ.
    briefs = layers["briefs"]
    apply_modifier(briefs, "Solidify")
    sd = briefs.modifiers.new("SurfaceDeform", "SURFACE_DEFORM"); sd.target = body
    with bpy.context.temp_override(object=briefs, active_object=briefs, selected_objects=[briefs]):
        bpy.ops.object.modifier_move_to_index(modifier=sd.name, index=0)
        bpy.ops.object.surfacedeform_bind(modifier=sd.name)
    dg = bpy.context.evaluated_depsgraph_get()
    bkeys = {}
    for name in [k[0] for k in KEYS]:
        set_key(body, name)
        dg.update()
        ev = briefs.evaluated_get(dg)
        me = ev.to_mesh(); a = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", a); ev.to_mesh_clear()
        bkeys[name] = a.reshape(-1, 3)  # Armature в позе покоя ничего не двигает
    set_key(body, None)
    briefs.modifiers.remove(sd)
    add_keys(briefs, mix_coords(briefs), bkeys)

    # Части тела и чистка: поверхности, без помощников MakeHuman, группы — только кости.
    assign_regions(body, body.data.materials[0])
    extra_objs = extra(body, rig) if extra else []
    delete_helpers(body)
    for obj in [body] + list(layers.values()) + extra_objs:
        for g in [g for g in obj.vertex_groups if g.name not in rig.data.bones]:
            obj.vertex_groups.remove(g)
        obj.modifiers.clear()
        arm = obj.modifiers.new("Armature", "ARMATURE"); arm.object = rig
    rig = to_ual_skeleton(rig, [body] + list(layers.values()) + extra_objs)

    body.name = body.data.name = "hero_body"
    for kind, name in LAYERS.items():
        layers[kind].name = layers[kind].data.name = name
        for i, m in enumerate(layers[kind].data.materials):  # «hero_22_body.short02» → «hero_hair_short02»
            m.name = name if i == 0 else f"{name}_{i}"
    rig.name = rig.data.name = "Armature"
    for name in ALPHA_CLIP:
        alpha_clip(bpy.data.materials[name])
    for img in bpy.data.images:
        if img.size[0] > MAX_TEXTURE or img.size[1] > MAX_TEXTURE:
            k = MAX_TEXTURE / max(img.size)
            img.scale(int(img.size[0] * k), int(img.size[1] * k))
            img.pack()  # экспорт берёт уменьшенные пиксели, а не файл из папки MPFB
            print("TEX", img.name, tuple(img.size))
    return rig, body, layers, extra_objs


def export_glb(path, rig, meshes):
    """Скелет и данные сетки в .glb: glTF, Y вверх, ключи формы, без анимаций."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in [rig] + meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_yup=True, export_apply=False,
                              export_morph=True, export_morph_normal=True, export_skins=True,
                              export_animations=False, export_format="GLB")
    print("GLB", path)
    for o in meshes:
        print("MESH", o.name, len(o.data.vertices), "keys", len(o.data.shape_keys.key_blocks) - 1,
              "materials", [m.name for m in o.data.materials])


def save_blend(path):
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=path)
    print("SAVED", path)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out_glb = args[0]
    out_blend = args[1] if len(args) > 1 else None
    rig, body, layers, _ = build_base()
    if out_blend:
        save_blend(out_blend)
    export_glb(out_glb, rig, [body] + list(layers.values()))
    print("BONES", len(rig.data.bones), [b.name for b in rig.data.bones])


if __name__ == "__main__":
    main()
