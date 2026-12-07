"""Основа тела героя из модели Tripo AI (этап C′): та же точка выхода, что у build_hero_base.py — assets/characters/hero/hero.glb.

  "D:\\Blender\\blender.exe" -b --python tools/characters/hero/build_hero_tripo.py -- <tripo.fbx> <hero.glb> [<hero_tripo.blend>]
      [--target age_16=<модель.fbx|glb>] [--head-mix age_16=0.6] …

Модель Tripo — одна сетка (≈24,5 тыс. вершин, четырёхугольники, UV, одна текстура) на скелете Mixamo в почти T-позе.
1. Рост → 1,73 м (как у прежней базы; HeroModel.HERO_SCALE считает от него). Руки, пальцы и ноги доворачиваются
   своим ригом до направлений костей манекена UAL (T-поза, стопы вперёд) и запекаются — как to_ual_skeleton.
2. Тело MPFB (build_base: 22 года, средний уровень, ключи формы, веса на скелете UAL) ставится по суставам Tripo:
   каждая кость — в голову сустава Tripo и вытягивается по длине. Для каждой вершины Tripo ищется ближайшая точка
   этого тела в той же части (голова, торс, рука, кисть, нога, стопа; левая/правая) — по ней переносятся
   ключи формы (смещение MPFB в той же точке) и веса костей (до 4 на вершину).
3. Скелет — копия скелета UAL (65 костей, имена и оси манекена) с суставами Tripo; импорт в Godot с ue_bone_map.tres.
4. Поверхности skin_head … skin_feet по весам (боксеры — в skin_torso), текстура общая, не больше 2048.
Глаза и брови у Tripo нарисованы на текстуре — отдельных сеток нет. --target <ключ>=<модель>: ключ строится не
переносом с MPFB, а обёрткой базовой сетки на целевую модель (тот же парень в другом возрасте, та же поза)."""
import bpy, sys, os, math
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_hero_base as B

HEIGHT = 1.732  # рост базы, м (как у прежней hero.glb)
SIDE = {"Left": "_l", "Right": "_r"}
FINGERS = {"Thumb": "thumb", "Index": "index", "Middle": "middle", "Ring": "ring", "Pinky": "pinky"}
POSED = B.POSED  # руки, пальцы, ноги
# Части для поиска соответствия: префикс кости UAL → часть (с суффиксом стороны).
PART_OF = [("Head", "head"), ("neck", "head"), ("spine", "torso"), ("pelvis", "torso"), ("clavicle", "torso"),
           ("root", "torso"), ("upperarm", "arm"), ("lowerarm", "arm"), ("hand", "hand"), ("thumb", "hand"),
           ("index", "hand"), ("middle", "hand"), ("ring", "hand"), ("pinky", "hand"), ("thigh", "leg"),
           ("calf", "leg"), ("foot", "foot"), ("ball", "foot")]
# Поверхности тела — по слотам брони (шлем прячет слой волос, не кожу): тело — торс и плечи до локтя,
# наручи — предплечья и кисти, поножи — бёдра, голени, стопы. Шов — по главной кости вершин грани:
# основание шеи, плечо, локоть, запястье, пах, колено, щиколотка.
REGIONS = ["skin_head", "skin_torso", "skin_upperarms", "skin_forearms", "skin_hands", "skin_thighs", "skin_shins", "skin_feet"]
REGION_BONE = [("Head", 0), ("neck", 0), ("spine", 1), ("pelvis", 1), ("clavicle", 1), ("root", 1),
               ("upperarm", 2), ("lowerarm", 3), ("hand", 4), ("thumb", 4), ("index", 4), ("middle", 4),
               ("ring", 4), ("pinky", 4), ("thigh", 5), ("calf", 6), ("foot", 7), ("ball", 7)]


def clean_islands(mesh, min_faces=200):
    """Мелкие оторванные островки поверхности (кусок торса на подбородке и т.п.) — окружающей поверхности:
    иначе, спрятав торс под бронёй, игра проделает дыру в лице."""
    polys = mesh.data.polygons
    edge_faces = {}
    for p in polys:
        for ek in p.edge_keys:
            edge_faces.setdefault(ek, []).append(p.index)
    nbrs = [[] for _ in polys]
    for fs in edge_faces.values():
        for a in fs:
            nbrs[a].extend(f for f in fs if f != a)
    for _ in range(3):
        mat = np.array([p.material_index for p in polys])
        seen = np.zeros(len(polys), bool)
        changed = 0
        for start in range(len(polys)):
            if seen[start]:
                continue
            comp, stack = [], [start]
            seen[start] = True
            while stack:
                f = stack.pop(); comp.append(f)
                for g in nbrs[f]:
                    if not seen[g] and mat[g] == mat[start]:
                        seen[g] = True; stack.append(g)
            if len(comp) >= min_faces:
                continue
            around = [mat[g] for f in comp for g in nbrs[f] if mat[g] != mat[start]]
            if around:
                new = np.bincount(around).argmax()
                for f in comp:
                    polys[f].material_index = int(new)
                changed += len(comp)
        print("ISLANDS reassigned", changed)
        if not changed:
            break


def region_of(bone):
    return next(r for prefix, r in REGION_BONE if bone.startswith(prefix))
MAX_TEXTURE = 2048


def mixamo_to_ual(name):
    n = name.split(":")[-1]
    simple = {"Hips": "pelvis", "Spine": "spine_01", "Spine1": "spine_02", "Spine2": "spine_03", "Neck": "neck_01", "Head": "Head"}
    if n in simple:
        return simple[n]
    for side, suf in SIDE.items():
        if not n.startswith(side):
            continue
        rest = n[len(side):]
        limb = {"Shoulder": "clavicle", "Arm": "upperarm", "ForeArm": "lowerarm", "Hand": "hand",
                "UpLeg": "thigh", "Leg": "calf", "Foot": "foot", "ToeBase": "ball", "Toe_End": "ball_leaf"}
        if rest in limb:
            return limb[rest] + suf
        for f, u in FINGERS.items():
            if rest.startswith("Hand" + f):
                k = int(rest[-1])
                return f"{u}_0{k}{suf}" if k < 4 else f"{u}_04_leaf{suf}"
    return None  # HeadTop_End


COARSE = {"head": "core", "torso": "core", "arm": "arm", "hand": "arm", "leg": "leg", "foot": "leg"}


def coarse_part(bone):
    """Крупная часть для поиска соответствия: туловище с головой, рука с кистью, нога со стопой (по сторонам).
    Внутри конечности границы частей у Tripo и MPFB на разной высоте — поиск по ним давал скачок весов."""
    p = part_of(bone) if bone else None
    if not p:
        return None
    if bone == "Head":  # голова отдельно: иначе вершины рта находили шею MPFB, брали вес шеи — и на бегу рвало губу
        return "head"
    base, _, side = p.partition("_")
    return COARSE[base] + ("_" + side if side else "")


def part_of(bone):
    for prefix, part in PART_OF:
        if bone.startswith(prefix):
            side = "_l" if bone.endswith("_l") else "_r" if bone.endswith("_r") else ""
            return part + (side if part in ("arm", "hand", "leg", "foot") else "")
    return None


def import_tripo(path):
    """Модель Tripo → (скелет, сетка), рост HEIGHT, ступни на полу, по центру."""
    before = set(bpy.data.objects)
    if path.lower().endswith(".fbx"):
        bpy.ops.import_scene.fbx(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    rig = next((o for o in new if o.type == "ARMATURE"), None)
    meshes = [o for o in new if o.type == "MESH" and len(o.data.vertices) > 1000]
    for o in new:
        if o.type == "MESH" and o not in meshes:
            bpy.data.objects.remove(o)  # лишние (Icosphere в glb)
    mesh = meshes[0]
    co = np.array([mesh.matrix_world @ v.co for v in mesh.data.vertices])
    s = HEIGHT / (co[:, 2].max() - co[:, 2].min())
    shift = Vector((-(co[:, 0].max() + co[:, 0].min()) / 2, -(co[:, 1].max() + co[:, 1].min()) / 2, -co[:, 2].min()))
    m = Matrix.Scale(s, 4) @ Matrix.Translation(shift)
    for o in [rig, mesh] if rig else [mesh]:  # в glb скелет и сетка вложены в пустышки с поворотом — мир сохранить
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in [rig, mesh] if rig else [mesh]:
        o.matrix_world = m @ o.matrix_world
        with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o], selected_editable_objects=[o]):
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return rig, mesh


def pose_to_ual(rig, ref, name_map):
    """Кости рук, пальцев и ног — по направлениям костей UAL (кратчайший поворот, без скрутки)."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for pb in sorted(rig.pose.bones, key=lambda pb: len(pb.parent_recursive)):
        name = name_map(pb.name)
        if not name or name not in ref or not name.startswith(POSED):
            continue
        m = rig.matrix_world @ pb.matrix
        rot = m.to_3x3().normalized()
        q = rot.col[1].normalized().rotation_difference(ref[name][1].col[1].normalized())
        pb.matrix = rig.matrix_world.inverted() @ Matrix.LocRotScale(m.translation, q.to_matrix() @ rot, Vector((1, 1, 1)))
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def evaluated(obj, key=None):
    """Мировые координаты сетки с модификаторами (скелет в текущей позе), с ключом формы key = 1."""
    if obj.data.shape_keys:
        B.set_key(obj, key)
    dg = bpy.context.evaluated_depsgraph_get(); dg.update()
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh(); a = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", a); ev.to_mesh_clear()
    a = a.reshape(-1, 3)
    mw = np.array(obj.matrix_world)
    return a @ mw[:3, :3].T + mw[:3, 3]


def fit_rig(rig, heads, lengths_target):
    """Скелет MPFB/UAL: каждая кость в голову сустава Tripo, вытянута по длине до сустава-ребёнка Tripo."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for pb in sorted(rig.pose.bones, key=lambda pb: len(pb.parent_recursive)):
        if pb.name not in heads:
            continue
        rest = rig.matrix_world @ pb.bone.matrix_local
        k = lengths_target.get(pb.name, pb.bone.length) / pb.bone.length
        pb.matrix = rig.matrix_world.inverted() @ Matrix.LocRotScale(heads[pb.name], rest.to_3x3().normalized(), Vector((1, k, 1)))
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def triangles(obj):
    obj.data.calc_loop_triangles()
    return np.array([t.vertices[:] for t in obj.data.loop_triangles])


def correspond(src_co, src_part, dst_co, dst_tris, dst_tri_part):
    """Для каждой вершины src — треугольник dst и барицентрические веса; поиск в своей части тела."""
    trees = {}
    for part in set(dst_tri_part):
        idx = np.where(dst_tri_part == part)[0]
        trees[part] = (BVHTree.FromPolygons([Vector(v) for v in dst_co], [dst_tris[i].tolist() for i in idx]), idx)
    allt = (BVHTree.FromPolygons([Vector(v) for v in dst_co], dst_tris.tolist()), np.arange(len(dst_tris)))
    tri = np.zeros(len(src_co), int); bary = np.zeros((len(src_co), 3))
    for i, p in enumerate(src_co):
        tree, idx = trees.get(src_part[i], allt)
        loc, nrm, k, dist = tree.find_nearest(Vector(p))
        if loc is None:
            tree, idx = allt
            loc, nrm, k, dist = tree.find_nearest(Vector(p))
        t = idx[k]
        tri[i] = t
        bary[i] = poly_3d_calc([Vector(dst_co[j]) for j in dst_tris[t]], loc)
    return tri, bary


def interp(values, tris, tri, bary):
    """values (N_dst, …) → в точках соответствия."""
    v = values[tris[tri]]  # (N_src, 3, …)
    return np.einsum("ij,ij...->i...", bary, v)


def smooth_field(values, edges, n, iters):
    """Сглаживание поля на вершинах по рёбрам сетки (среднее соседей пополам со своим)."""
    deg = np.bincount(edges.ravel(), minlength=n).astype(float)
    deg = np.maximum(deg, 1)
    for _ in range(iters):
        acc = np.zeros_like(values)
        np.add.at(acc, edges[:, 0], values[edges[:, 1]])
        np.add.at(acc, edges[:, 1], values[edges[:, 0]])
        shape = (-1,) + (1,) * (values.ndim - 1)
        values = 0.5 * values + 0.5 * acc / deg.reshape(shape)
    return values


def fit_target_joints(rig, heads, lengths):
    """Скелет цели — по суставам базы: голова каждой кости в сустав базы, кость-звено вытянута до длины базы.
    Тогда цель отличается от базы только формой, и ближайшая точка находит своё место (нос — нос, а не щёку)."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for pb in sorted(rig.pose.bones, key=lambda pb: len(pb.parent_recursive)):
        name = mixamo_to_ual(pb.name)
        if not name or name not in heads:
            continue
        m = rig.matrix_world @ pb.matrix
        k = 1.0
        kids = [c for c in pb.children if mixamo_to_ual(c.name) in heads]
        if len(kids) == 1 and name in lengths:
            cur = ((rig.matrix_world @ kids[0].matrix).translation - m.translation).length
            k = lengths[name] / max(cur, 1e-4)
        pb.matrix = rig.matrix_world.inverted() @ Matrix.LocRotScale(heads[name], m.to_3x3().normalized(), Vector((1, k, 1)))
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


MAX_TARGET_SHIFT = 0.04  # м: дальше — промах ближайшей точки, а не возраст


def key_from_target(base_co, faces, path, body_idx, ref, heads, lengths):
    """Ключ — базовая сетка, обёрнутая на целевую модель (тот же человек в другом возрасте, та же поза):
    цель доворачивается своим ригом в T-позу манекена и ставится по суставам базы; ближайшая точка цели для
    каждой вершины, поле смещений сглажено по сетке и ограничено, рост — как у базы."""
    rig, mesh = import_tripo(path)
    if rig:
        pose_to_ual(rig, ref, mixamo_to_ual)
        fit_target_joints(rig, heads, lengths)
        B.bake_pose([mesh])
        mesh.modifiers.clear()
        d = rig.data
        bpy.data.objects.remove(rig); bpy.data.armatures.remove(d)
    tco = np.array([mesh.matrix_world @ v.co for v in mesh.data.vertices])
    tris = triangles(mesh)
    tree = BVHTree.FromPolygons([Vector(v) for v in tco], tris.tolist())
    disp = np.array([np.array(tree.find_nearest(Vector(p))[0]) - p for p in base_co])
    nb = [[] for _ in range(len(base_co))]
    for f in faces:
        for k in range(len(f)):
            a, b = f[k], f[(k + 1) % len(f)]
            nb[a].append(b); nb[b].append(a)
    idx = [np.array(n) if n else np.array([i]) for i, n in enumerate(nb)]
    for _ in range(10):
        disp = 0.5 * disp + 0.5 * np.array([disp[i].mean(axis=0) for i in idx])
    ln = np.linalg.norm(disp, axis=1, keepdims=True)
    disp *= np.minimum(1.0, MAX_TARGET_SHIFT / np.maximum(ln, 1e-9))
    print("TARGET shift: median %.4f, 99%% %.4f м" % (np.median(ln), np.percentile(ln, 99)))
    me = mesh.data
    bpy.data.objects.remove(mesh); bpy.data.meshes.remove(me)
    return B.normalize_height(base_co + disp, body_idx, HEIGHT, 0.0)


def rebake_texture(mesh, size=MAX_TEXTURE):
    """Текстура Tripo — мозаика из сотен островков; на мелких mip-уровнях соседи смешиваются, и по швам
    идут тёмные линии. Новая развёртка (крупные острова с запасом) и цвет, запечённый на неё (Cycles, EMIT)."""
    me = mesh.data
    old_uv = me.uv_layers.active.name
    new_uv = me.uv_layers.new(name="UVMap_baked")
    me.uv_layers.active = new_uv
    with bpy.context.temp_override(object=mesh, active_object=mesh, selected_objects=[mesh]):
        bpy.context.view_layer.objects.active = mesh
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.006)
        bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new("hero_skin", size, size, alpha=False)
    mat = me.materials[0]
    nt = mat.node_tree
    old_tex = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
    uvn = nt.nodes.new("ShaderNodeUVMap"); uvn.uv_map = old_uv
    nt.links.new(uvn.outputs[0], old_tex.inputs["Vector"])
    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(old_tex.outputs["Color"], emit.inputs["Color"])
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    old_surface = out.inputs["Surface"].links[0].from_socket
    nt.links.new(emit.outputs[0], out.inputs["Surface"])
    target = nt.nodes.new("ShaderNodeTexImage"); target.image = img
    nt.nodes.active = target
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.samples = 1; sc.cycles.device = "CPU"
    sc.render.bake.margin = 24
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True); bpy.context.view_layer.objects.active = mesh
    bpy.ops.object.bake(type="EMIT", margin=24, use_clear=True)
    img.pack()
    # материал: новая текстура по новой развёртке, старая развёртка — вон
    nt.links.new(old_surface, out.inputs["Surface"])
    for n in (emit, uvn, target):
        nt.nodes.remove(n)
    old_tex.image = img
    me.uv_layers.remove(me.uv_layers[old_uv])
    me.uv_layers["UVMap_baked"].name = "UVMap"
    print("REBAKE", img.name, tuple(img.size))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    targets, head_mix = {}, {}
    for flag, store, conv in (("--target", targets, str), ("--head-mix", head_mix, float)):
        while flag in args:
            i = args.index(flag)
            k, v = args[i + 1].split("=", 1)
            store[k] = conv(v)
            del args[i:i + 2]
    tripo_path, out_glb = args[0], args[1]
    out_blend = args[2] if len(args) > 2 else None

    # MPFB-база с ключами и весами на скелете UAL (без вещей), от неё — ключи и веса.
    mrig, mbody, mlayers, _ = B.build_base()
    for o in list(mlayers.values()):
        bpy.data.objects.remove(o)
    mbody.name = mbody.data.name = "mpfb_body"  # имена hero_body и Armature — за сеткой и скелетом Tripo
    mrig.name = mrig.data.name = "mpfb_rig"
    ref = B.ual_reference()

    # Tripo: рост, T-поза манекена, суставы.
    trig, tmesh = import_tripo(tripo_path)
    pose_to_ual(trig, ref, mixamo_to_ual)
    B.bake_pose([tmesh])
    # Нормали Tripo сохранены в сетке (custom split normals) и после поворота рук и стоп остались старыми:
    # на суставах свет ломался полосой (щиколотки, плечи). Сбросить — Blender посчитает их по новой форме.
    if tmesh.data.has_custom_normals:
        with bpy.context.temp_override(object=tmesh, active_object=tmesh, selected_objects=[tmesh]):
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
    heads = {}
    for pb in trig.pose.bones:
        u = mixamo_to_ual(pb.name)
        if u:
            heads[u] = (trig.matrix_world @ pb.matrix).translation.copy()
    tw = {}  # части по весам Tripo — только для поиска соответствия
    gi = {g.index: g.name for g in tmesh.vertex_groups}
    tpart = []
    for v in tmesh.data.vertices:
        best, bw = None, 0.0
        for e in v.groups:
            u = mixamo_to_ual(gi[e.group])
            if u and e.weight > bw:
                best, bw = u, e.weight
        tpart.append(coarse_part(best))
    tpart = np.array(tpart, dtype=object)
    tbase = np.array([tmesh.matrix_world @ v.co for v in tmesh.data.vertices])  # запечённая T-поза

    # MPFB по суставам Tripo: формы базы и ключей в этой позе.
    lengths = {}
    for b in mrig.data.bones:
        kids = [c.name for c in b.children if c.name in heads]
        if b.name in heads and kids:
            lengths[b.name] = (heads[kids[0]] - heads[b.name]).length
    fit_rig(mrig, heads, lengths)
    key_names = [k[0] for k in B.KEYS]
    m0 = evaluated(mbody, None)
    mk = {k: evaluated(mbody, k) for k in key_names}
    mtris = triangles(mbody)
    gi = {g.index: g.name for g in mbody.vertex_groups}
    bones = [b.name for b in mrig.data.bones]
    W = np.zeros((len(mbody.data.vertices), len(bones)))
    col = {n: i for i, n in enumerate(bones)}
    for v in mbody.data.vertices:
        for e in v.groups:
            if gi[e.group] in col:
                W[v.index, col[gi[e.group]]] = e.weight
    vpart = np.array([coarse_part(bones[i]) for i in W.argmax(axis=1)], dtype=object)
    tri_part = np.array([vpart[t[0]] for t in mtris], dtype=object)
    tri, bary = correspond(tbase, tpart, m0, mtris, tri_part)
    print("CORRESPOND", len(tbase), "вершин Tripo → треугольники MPFB")

    # Ключи: смещение MPFB в той же точке; рост — как у базы.
    all_idx = np.arange(len(tbase))
    edges = np.array([e.vertices[:] for e in tmesh.data.edges])
    keys = {}
    for k in key_names:  # смещения сглажены: на границах частей соответствие прыгает с треугольника на треугольник
        d = smooth_field(interp(mk[k] - m0, mtris, tri, bary), edges, len(tbase), 4)
        keys[k] = B.normalize_height(tbase + d, all_idx, HEIGHT, 0.0)
    faces = [list(p.vertices) for p in tmesh.data.polygons]
    # голова и шея по весам MPFB (для --head-mix: лицо ключа ближе к базе 22 лет)
    head_w = smooth_field(interp(W[:, [col["Head"], col["neck_01"]]].sum(axis=1), mtris, tri, bary), edges, len(tbase), 6)
    for k, path in targets.items():
        print("TARGET", k, path)
        keys[k] = key_from_target(tbase, faces, path, all_idx, ref, heads, lengths)
        if k in head_mix:  # доля смещения головы от цели: 1 — как у цели, 0 — лицо базы
            f = 1.0 - (1.0 - head_mix[k]) * np.clip(head_w, 0, 1)
            keys[k] = B.normalize_height(tbase + (keys[k] - tbase) * f[:, None], all_idx, HEIGHT, 0.0)
            print("HEAD-MIX", k, head_mix[k])
    for k, co in keys.items():
        print(f"KEY {k:12s} сдвиг max {np.abs(co - tbase).max():.4f} м")

    # Веса: из MPFB, не больше 4 на вершину.
    # Веса сглажены по сетке: иначе на границах частей (щиколотка, плечо) соседние вершины весят по-разному,
    # и на сгибе полоса граней растягивается тёмной линией.
    raw_w = interp(W, mtris, tri, bary)
    tw = smooth_field(raw_w, edges, len(tbase), 25)
    seam_w = smooth_field(raw_w, edges, len(tbase), 3)  # для швов поверхностей: сильное сглаживание тянуло бедро ниже колена
    top = np.argsort(-tw, axis=1)[:, :4]
    for g in list(tmesh.vertex_groups):
        tmesh.vertex_groups.remove(g)
    groups = {n: tmesh.vertex_groups.new(name=n) for n in bones}
    for v in range(len(tbase)):
        w = tw[v, top[v]]
        w = w / max(w.sum(), 1e-6)
        for j, b in enumerate(top[v]):
            if w[j] > 0.002:
                groups[bones[b]].add([v], float(w[j]), "REPLACE")

    # Скелет UAL с суставами Tripo (оси манекена).
    data = bpy.data.armatures.new("Armature_hero")
    new = bpy.data.objects.new("Armature_hero", data)
    bpy.context.scene.collection.objects.link(new)
    bpy.context.view_layer.objects.active = new
    bpy.ops.object.mode_set(mode="EDIT")
    scale = lengths.get("thigh_l", ref["thigh_l"][2]) / ref["thigh_l"][2]
    for name, (parent, rot, length, head) in ref.items():
        eb = data.edit_bones.new(name)
        if name in heads:
            pos = heads[name]
            ln = lengths.get(name, length * scale)
        elif name == "root":
            pos, ln = Vector((0, 0, 0)), length * scale
        else:
            pos, ln = data.edit_bones[parent].tail.copy(), length * scale
        eb.matrix = Matrix.LocRotScale(pos, rot, Vector((1, 1, 1)))
        eb.length = max(ln, 0.005)
        if parent:
            eb.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    # Сетка героя: ключи, поверхности по весам, скелет.
    tmesh.modifiers.clear()
    B.add_keys(tmesh, tbase, keys)
    rebake_texture(tmesh)
    skin = tmesh.data.materials[0]
    for img in bpy.data.images:
        if img.size[0] > MAX_TEXTURE:
            img.scale(MAX_TEXTURE, MAX_TEXTURE * img.size[1] // img.size[0]); img.pack()
            print("TEX", img.name, tuple(img.size))
    for m in bpy.data.materials:  # поверхности MPFB-базы с теми же именами — в сторону
        if m.name in B.REGIONS or m.name in REGIONS:
            m.name = "mpfb_" + m.name
    mats = []
    for name in REGIONS:
        m = skin.copy(); m.name = name; mats.append(m)
    tmesh.data.materials.clear()
    for m in mats:
        tmesh.data.materials.append(m)
    # у грани — часть с наибольшим суммарным весом её вершин (веса почти без сглаживания: шов по суставу)
    to_region = np.zeros((len(bones), len(REGIONS)))
    for i, b in enumerate(bones):
        to_region[i, region_of(b)] = 1.0
    vreg = seam_w @ to_region
    for p in tmesh.data.polygons:
        p.material_index = int(vreg[list(p.vertices)].sum(axis=0).argmax())
    clean_islands(tmesh)
    tmesh.parent = new
    tmesh.matrix_parent_inverse.identity()
    arm = tmesh.modifiers.new("Armature", "ARMATURE"); arm.object = new
    tmesh.name = tmesh.data.name = "hero_body"

    # Лишнее — вон: MPFB и риг Tripo.
    for o in [mbody, mrig, trig]:
        d = o.data
        bpy.data.objects.remove(o)
        if isinstance(d, bpy.types.Armature):
            bpy.data.armatures.remove(d)
        else:
            bpy.data.meshes.remove(d)
    new.name = data.name = "Armature"
    if out_blend:
        B.save_blend(out_blend)
    B.export_glb(out_glb, new, [tmesh])
    counts = np.bincount(np.array([p.material_index for p in tmesh.data.polygons]), minlength=len(REGIONS))
    print("SURFACES", dict(zip(REGIONS, counts.tolist())))
    print("BONES", len(data.bones))


if __name__ == "__main__":
    main()
