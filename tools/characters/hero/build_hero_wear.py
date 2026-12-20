"""Одежда и броня героя из моделей Tripo, подогнанные к телу Tripo (этап D): тот же скелет UAL и те же ключи формы.

  "$MS_BLENDER" -b --python tools/characters/hero/build_hero_wear.py -- [<id> …]

Тело — art/blender/hero_tripo.blend (его пишет build_hero_tripo.py). Исходники вещей — <загрузки>/hero_wear/ (tools/paths.py DOWNLOADS)
(у Tripo каждая вещь нормализована к высоте 1, рига нет). Если автор поправил вещь руками, генератор берёт
art/blender/hero_wear_src/<id>.blend — все сетки из него, как есть (остатки тела там уже убраны).
Выход: assets/characters/hero/wear/<id>.glb (скелет UAL, сетки hero_wear_<часть>, ключи формы тела),
art/blender/hero_wear.blend (тело и все вещи), tools/characters/hero/wear_hides.json (что вещь прячет).

Для каждой вещи:
1. Остатки тела — вон (объекты по имени или детали за запястьем), вершины сварены.
2. Размер и место — по ориентирам тела (верх и низ вещи к суставам), затем подгонка по поверхности тела
   (подобие: масштаб и сдвиг, у наручей ещё и поворот) по самым близким к коже местам с зазором.
3. Стёганка с рукавами в A-позе надевается на тело с опущенными под её угол руками, веса переносятся
   в этой позе, потом вещь обратным скиннингом переводится в T-позу скелета.
4. Выталкивание наружу: из тела — на 6 мм, из вещей внутренних слоёв — на 4 мм (порядок слоёв: тело, ноги,
   броня тела, руки); то же для каждого ключа формы. Верх штанов выше бёдер (всегда под рубахой или
   стёганкой) отрезан; кожа стоп у штанов с обмотками — тоже.
5. Веса — с ближайшей кожи, сглажены. Подол рубахи и стёганки ведут бёдра: левая половина — левое,
   правая — правое, у пояса — таз, переход мягкий. Мелкие отдельные детали (пряжка), латы рыцаря
   и сапоги — на одну кость, без растяжения.
6. Ключи формы — смещение кожи в ближайшей точке, сглажено (у жёстких деталей — общий сдвиг детали).
7. Что прячет — поверхности кожи, закрытые вещью почти целиком (луч по нормали кожи упирается в вещь)."""
import bpy, bmesh, sys, os, math, json
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
import paths  # noqa: E402 — tools/paths.py

ROOT = paths.REPO.as_posix()
SRC = (paths.DOWNLOADS / "hero_wear").as_posix()
SRC_EDIT = f"{ROOT}/art/blender/hero_wear_src"
BODY_BLEND = f"{ROOT}/art/blender/hero_tripo.blend"
OUT_DIR = f"{ROOT}/assets/characters/hero/wear"
OUT_BLEND = f"{ROOT}/art/blender/hero_wear.blend"
OUT_HIDES = f"{ROOT}/tools/characters/hero/wear_hides.json"
MAX_TEXTURE = 2048
LEGS, BODY, HANDS = 1, 2, 3  # слои: снаружи — больший номер
CLEAR_BODY, CLEAR_ITEM = 0.006, 0.004
COVER_MIN = 0.95  # прятать поверхность кожи, только если вещь закрывает её почти целиком (луч по нормали):
                  # иначе в вырезе ворота или между наручем и локтем будет дыра

# Вещи. anchor — как поставить до подгонки: "span" — концы рукавов к запястьям, верх к шее;
# "height" — верх и низ вещи к высотам суставов (top, bottom); "bracers" — две детали на предплечья.
ITEMS = {
    "armor_militia_boots": dict(hides=["skin_thighs", "skin_shins", "skin_feet"], src="village_trousers.glb", layer=LEGS, part="boots",
        anchor="height", top=("spine_01", -0.01), bottom=("floor", 0.0),
        fit=["skin_thighs", "skin_shins", "skin_feet"], cut_top=True, rigid_below=("calf_l", 0.02), legs=True,
        force_hide=True),  # штанина закрывает ногу целиком, верх уходит под боксеры; стопа Tripo длиннее сапога
    "armor_village_trousers": dict(hides=["skin_thighs", "skin_shins"], src="militia_trousers.glb", layer=LEGS, part="trousers",
        anchor="height", top=("spine_01", -0.01), bottom=("floor", 0.0),
        fit=["skin_thighs", "skin_shins"], cut_top=True, cut_feet=True, legs=True, force_hide=True),
    "armor_village_clothes": dict(hides=["skin_torso", "skin_upperarms", "skin_forearms"], src="village_shirt.blend", layer=BODY, part="shirt", drop=[".001", ".002"],
        anchor="span", collar=0.02, fit=["skin_torso", "skin_upperarms", "skin_forearms"], skirt=True),
    "armor_militia_leather": dict(hides=["skin_torso", "skin_upperarms"], src="quilted_tunic.glb", layer=BODY, part="coat",
        anchor="height", top=("neck_01", 0.07), bottom=("calf_l", -0.02),
        fit=["skin_torso", "skin_upperarms"], skirt=True, arms_down=True, widen=1.11, fill_holes=24, clear=0.012),  # треугольники крупные: бугор кожи лез между вершинами  # дельты Tripo шире её плеч
    "armor_knight_cuirass": dict(hides=["skin_torso", "skin_upperarms", "skin_forearms"], src="knight_armor.glb", layer=BODY, part="cuirass", drop_beyond=0.395,
        anchor="span", collar=0.03, fit=["skin_torso", "skin_upperarms", "skin_forearms"], skirt=True,
        rigid_objects=True, force_hide=True),  # латы: щели между пластинами покажут изнанку, а не тело
    "armor_militia_bracers": dict(hides=["skin_forearms"], src="militia_gloves.glb", layer=HANDS, part="bracers",
        anchor="bracers", fit=["skin_forearms", "skin_hands"]),
}
ORDER = sorted(ITEMS, key=lambda k: ITEMS[k]["layer"])


# ---------- тело ----------

class Body:
    def __init__(self):
        bpy.ops.wm.open_mainfile(filepath=BODY_BLEND)
        self.rig = bpy.data.objects["Armature"]
        self.obj = bpy.data.objects["hero_body"]
        me = self.obj.data
        self.co = self.coords(None)
        self.polys = [list(p.vertices) for p in me.polygons]
        self.poly_mat = np.array([p.material_index for p in me.polygons])
        self.mats = [m.name for m in me.materials]
        self.normals = np.array([v.normal[:] for v in me.vertices])
        self.keys = [kb.name for kb in me.shape_keys.key_blocks[1:]]
        self.key_co = {k: self.coords(k) for k in self.keys}
        self.bones = [b.name for b in self.rig.data.bones]
        col = {n: i for i, n in enumerate(self.bones)}
        gi = {g.index: g.name for g in self.obj.vertex_groups}
        self.W = np.zeros((len(me.vertices), len(self.bones)))
        for v in me.vertices:
            for e in v.groups:
                if gi[e.group] in col:
                    self.W[v.index, col[gi[e.group]]] = e.weight
        self.col = col
        self.tris = np.array([t.vertices[:] for t in (me.calc_loop_triangles() or me.loop_triangles)])
        self.tri_poly = np.array([t.polygon_index for t in me.loop_triangles])

    def coords(self, key):
        me = self.obj.data
        for kb in me.shape_keys.key_blocks[1:]:
            kb.value = 1.0 if kb.name == key else 0.0
        kb = self.obj.shape_key_add(name="__mix", from_mix=True)
        a = np.empty(len(me.vertices) * 3); kb.data.foreach_get("co", a)
        self.obj.shape_key_remove(kb)
        for kb in me.shape_keys.key_blocks[1:]:
            kb.value = 0.0
        return a.reshape(-1, 3)

    def head(self, bone):
        return Vector(self.rig.data.bones[bone].head_local)

    def tree(self, co, surfaces=None):
        """BVH по треугольникам тела (только нужных поверхностей) в координатах co."""
        if surfaces is None:
            idx = np.arange(len(self.tris))
        else:
            want = [self.mats.index(s) for s in surfaces]
            idx = np.where(np.isin(self.poly_mat[self.tri_poly], want))[0]
        return BVHTree.FromPolygons([Vector(v) for v in co], self.tris[idx].tolist()), idx


# ---------- вещь: загрузка и чистка ----------

def load_item(item_id, spec):
    """Сетки вещи в сцене (одна сетка, вершины сварены, номер исходного объекта — атрибут part_id)."""
    before = set(bpy.data.objects)
    edited = f"{SRC_EDIT}/{item_id}.blend"
    path = edited if os.path.exists(edited) else f"{SRC}/{spec['src']}"
    if path.endswith(".blend"):
        with bpy.data.libraries.load(path) as (src, dst):
            dst.objects = list(src.objects)
        for o in dst.objects:
            if o is not None:
                bpy.context.scene.collection.objects.link(o)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    meshes = [o for o in meshes if "backup" not in o.name.lower()]  # запасные копии автора (_Apose_backup)
    # Правка автора поверх нашей сцены (hero_wear.blend / hero_tripo.blend с телом): вещь уже стоит на теле —
    # тело, скелет и прочие вещи из файла не берём, свою постановку не делаем.
    placed = path == edited and any(o.name.startswith("hero_body") for o in meshes)
    if placed:
        own = [o for o in meshes if not o.name.startswith(("hero_body", "hero_wear_"))]
        meshes = own or [o for o in meshes if o.name.split(".")[0] == f"hero_wear_{spec['part']}"]
    if path != edited:
        for o in list(meshes):  # остатки тела
            if any(o.name.endswith(s) for s in spec.get("drop", [])):
                meshes.remove(o)
        if "drop_beyond" in spec:  # детали за запястьем (кисти на концах рукавов)
            for o in list(meshes):
                c = np.array([o.matrix_world @ v.co for v in o.data.vertices]).mean(axis=0)
                if abs(c[0]) > spec["drop_beyond"]:
                    meshes.remove(o)
    for o in new:
        if o not in meshes:
            bpy.data.objects.remove(o)
    for i, o in enumerate(meshes):
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
        a = o.data.attributes.new("part_id", "INT", "POINT")
        a.data.foreach_set("value", [i] * len(o.data.vertices))
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.shape_key_clear()
    bm = bmesh.new(); bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    if spec.get("fill_holes"):  # мелкие дыры в сетке (на шве плеча просвечивала кожа); ворот, манжеты, подол — большие
        holes = bmesh.ops.holes_fill(bm, edges=bm.edges, sides=spec["fill_holes"])
        print(f"FILL залатано дыр: {len(holes['faces'])}")
    bm.to_mesh(obj.data); bm.free()
    obj.name = obj.data.name = f"hero_wear_{spec['part']}"
    print(f"LOAD {item_id}: {os.path.basename(path)}, {len(meshes)} объектов, {len(obj.data.vertices)} вершин"
          + (" — уже на теле (правка автора)" if placed else ""))
    return obj, placed


def mesh_co(obj):
    a = np.empty(len(obj.data.vertices) * 3); obj.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_co(obj, co):
    obj.data.vertices.foreach_set("co", co.ravel()); obj.data.update()


def edges_of(obj):
    return np.array([e.vertices[:] for e in obj.data.edges])


def smooth_field(values, edges, n, iters):
    deg = np.maximum(np.bincount(edges.ravel(), minlength=n).astype(float), 1)
    for _ in range(iters):
        acc = np.zeros_like(values)
        np.add.at(acc, edges[:, 0], values[edges[:, 1]])
        np.add.at(acc, edges[:, 1], values[edges[:, 0]])
        values = 0.5 * values + 0.5 * acc / deg.reshape((-1,) + (1,) * (values.ndim - 1))
    return values


def loose_parts(n, edges):
    parent = np.arange(n)

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]; a = parent[a]
        return a
    for a, b in edges:
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb
    return np.array([find(i) for i in range(n)])


# ---------- постановка и подгонка ----------

def landmark(body, ref):
    name, off = ref
    return off if name == "floor" else body.head(name).z + off


def similarity(P, Q, rotation, scale=True):
    """Подобие P → Q: s, R, t (Umeyama; без поворота — R = I; без масштаба — s = 1)."""
    mp, mq = P.mean(0), Q.mean(0)
    p, q = P - mp, Q - mq
    if rotation:
        U, S, Vt = np.linalg.svd(q.T @ p / len(P))
        D = np.eye(3); D[2, 2] = np.sign(np.linalg.det(U @ Vt))
        R = U @ D @ Vt
        s = np.trace(np.diag(S) @ D) / (p ** 2).sum(1).mean()
    else:
        R = np.eye(3)
        s = (p * q).sum() / (p ** 2).sum()
    if not scale:
        s = 1.0
    return s, R, mq - s * R @ mp


def icp(co, tree, rotation=False, iters=30, trim=0.4, clearance=0.008, sample=3000, scale=True):
    """Подгонка по поверхности тела: самые близкие к коже точки вещи тянутся на зазор clearance от неё."""
    rng = np.random.default_rng(0)
    pick = rng.choice(len(co), min(sample, len(co)), replace=False)
    cur = co.copy()
    for _ in range(iters):
        P = cur[pick]
        Q, res = [], []
        for p in P:
            loc, nrm, i, d = tree.find_nearest(Vector(p))
            n = np.array(nrm); l = np.array(loc)
            sd = np.dot(p - l, n)
            Q.append(l + n * clearance); res.append(abs(sd - clearance))
        Q, res = np.array(Q), np.array(res)
        keep = res <= np.quantile(res, trim)
        s, R, t = similarity(P[keep], Q[keep], rotation, scale)
        cur = (s * (R @ cur.T)).T + t
        if abs(s - 1) < 1e-4 and np.linalg.norm(t) < 1e-5:
            break
    return cur


def place(obj, body, spec, body_co):
    co = mesh_co(obj)
    lo, hi = co.min(0), co.max(0)
    if spec["anchor"] == "span":
        wrist = body.head("hand_l").x
        s = wrist / max(abs(lo[0]), abs(hi[0]))
        co = co * s
        neck = body.head("neck_01").z + spec.get("collar", 0.02)
        co += np.array([0, body.head("spine_03").y - (co[:, 1].max() + co[:, 1].min()) / 2, neck - co[:, 2].max()])
    elif spec["anchor"] == "height":
        top, bottom = landmark(body, spec["top"]), landmark(body, spec["bottom"])
        s = (top - bottom) / (hi[2] - lo[2])
        co = co * s
        low = co[co[:, 2] < co[:, 2].min() + 0.5 * (co[:, 2].max() - co[:, 2].min())]  # по низу: рукава бывают разной длины
        co += np.array([body.head("pelvis").x - (low[:, 0].max() + low[:, 0].min()) / 2,
                        body.head("pelvis").y - (co[:, 1].max() + co[:, 1].min()) / 2, bottom - co[:, 2].min()])
    if spec.get("widen"):  # шире и глубже вокруг оси тела, высота та же
        c = np.array([body.head("pelvis").x, body.head("spine_03").y])
        co[:, :2] = c + (co[:, :2] - c) * spec["widen"]
    if spec.get("legs"):  # каждая штанина — на свою ногу героя; к поясу сдвиг сходит на нет
        crotch = body.head("thigh_l").z - 0.08
        knee = body.head("calf_l").z
        band = (co[:, 2] > knee - 0.05) & (co[:, 2] < knee + 0.05)
        for sgn, suf in ((1, "_l"), (-1, "_r")):
            side = sgn * co[:, 0] > 0
            dx = body.head("calf" + suf).x - co[band & side, 0].mean()
            fade = np.clip((crotch + 0.1 - co[:, 2]) / 0.1, 0, 1)
            co[side, 0] += dx * fade[side]
    set_co(obj, co)
    # Подгонка по поверхности (подобие) здесь не нужна: она ужимала свободную одежду в тело.
    # Место и размер — по ориентирам; проваливание кожи снимает выталкивание и прятанье поверхностей.


def place_bracers(obj, body):
    """Две вертикальные детали (пальцы вниз) → на предплечья в T-позе; какая левая и как повёрнута —
    по наименьшей невязке подгонки из восьми вариантов."""
    co = mesh_co(obj)
    side = co[:, 0] > 0
    out = co.copy()
    for want_left in (True, False):
        best = None
        sgn = 1 if want_left else -1
        suf = "_l" if want_left else "_r"
        knuck = body.head("hand" + suf).x + sgn * 0.075
        elbow = body.head("lowerarm" + suf).x + sgn * 0.01
        arm_y, arm_z = body.head("hand" + suf).y, body.head("hand" + suf).z
        tree, _ = body.tree(body.co, ["skin_forearms", "skin_hands"])
        for piece in (side, ~side):
            P = co[piece]
            P = P - np.array([P[:, 0].mean(), P[:, 1].mean(), P[:, 2].min()])
            length = P[:, 2].max()
            for roll in range(4):
                Rr = Matrix.Rotation(roll * math.pi / 2, 3, "Z")
                Ry = Matrix.Rotation(sgn * -math.pi / 2, 3, "Y")  # -Z (пальцы) → вдоль руки наружу
                R = np.array(Ry @ Rr)
                Q = (R @ P.T).T * (abs(knuck - elbow) / length)
                Q[:, 0] += knuck - (Q[:, 0].max() if want_left else Q[:, 0].min())
                Q[:, 1] += arm_y - Q[:, 1].mean(); Q[:, 2] += arm_z - Q[:, 2].mean()
                err = np.mean([tree.find_nearest(Vector(p))[3] for p in Q[::7]])
                if best is None or err < best[0]:
                    best = (err, piece, Q)
        # в обхвате — под толщину предплечья с зазором (предплечье Tripo мускулистое, наруч уже)
        Q = best[2]
        a = np.array([elbow, arm_y, arm_z]); b = np.array([knuck, arm_y, arm_z]); ax = (b - a) / np.linalg.norm(b - a)
        fv = np.unique(np.concatenate([body.polys[i] for i in np.where(body.poly_mat == body.mats.index("skin_forearms"))[0]]))
        fco = body.co[fv]; fco = fco[sgn * fco[:, 0] > 0]
        radial = lambda X: np.linalg.norm((X - a) - np.outer((X - a) @ ax, ax), axis=1)
        mid = (sgn * Q[:, 0] > sgn * (elbow + 0.3 * (knuck - elbow))) & (sgn * Q[:, 0] < sgn * (elbow + 0.6 * (knuck - elbow)))
        # внешний радиус (у Tripo вещь — замкнутый объём: торцы-«крышки» дают вершины у оси)
        k = max(1.0, (np.quantile(radial(fco), 0.9) + 0.010) / np.quantile(radial(Q[mid]), 0.9))
        along = a + np.outer((Q - a) @ ax, ax)
        Q = along + (Q - along) * k
        out[best[1]] = Q
        print("BRACER radial scale %.2f" % k)
        print("BRACER", "left" if want_left else "right", "err %.4f" % best[0])
    set_co(obj, out)


# ---------- поза рук для стёганки ----------

def torso_halfwidth(body):
    """Полуширина торса героя по высоте (кожа торса, T-поза): функция z → |x|."""
    m = body.mats.index("skin_torso")
    vs = np.unique(np.concatenate([body.polys[i] for i in np.where(body.poly_mat == m)[0]]))
    co = body.co[vs]
    xc = body.head("pelvis").x
    zb = np.arange(co[:, 2].min(), co[:, 2].max() + 0.02, 0.02)
    hw = np.array([np.abs(co[(co[:, 2] >= z) & (co[:, 2] < z + 0.02), 0] - xc).max(initial=0.0) for z in zb])
    return lambda z: np.interp(z, zb + 0.01, hw)


def sleeve_region(co, body):
    """Рукава вещи: всё, что торчит за силуэт торса на своей высоте, в верхней половине вещи."""
    hw = torso_halfwidth(body)
    xc = body.head("pelvis").x
    mid = co[:, 2].min() + 0.45 * (co[:, 2].max() - co[:, 2].min())
    return (np.abs(co[:, 0] - xc) > hw(co[:, 2]) + 0.015) & (co[:, 2] > mid)


def sleeve_angle(co, body):
    """Угол рукава вниз от горизонтали: от плечевого сустава героя к центру манжеты левого рукава."""
    h = co[:, 2].min() + 0.5 * (co[:, 2].max() - co[:, 2].min())
    up = co[(co[:, 2] > h) & (co[:, 0] > body.head("pelvis").x)]
    tip = up[up[:, 0] > 0.9 * up[:, 0].max()].mean(axis=0)
    sh = body.head("upperarm_l")
    return math.atan2(sh.z - tip[2], tip[0] - sh.x)


def sleeve_mask(body, co, work_co):
    """Вершины рукавов в позе подгонки: за силуэтом торса и у позированной руки (до 13 см от оси)."""
    pb = body.rig.pose.bones
    near = np.zeros(len(co), bool)
    for suf in ("_l", "_r"):
        S = np.array(pb["upperarm" + suf].head); H = np.array(pb["hand" + suf].head)
        ax = H - S; L = np.linalg.norm(ax); ax /= L
        t = (co - S) @ ax
        d = np.linalg.norm((co - S) - np.outer(t, ax), axis=1)
        near |= (t > 0.08) & (t < L + 0.05) & (d < 0.13)  # над суставом ткань на торсе: иначе уходит в дельту
    hw = torso_halfwidth(body)
    out = np.abs(co[:, 0] - body.head("pelvis").x) > hw(co[:, 2]) + 0.005
    return near & out


def pose_arms(body, angle):
    rig = body.rig
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for suf, sgn in (("_l", 1), ("_r", -1)):
        pb = rig.pose.bones["upperarm" + suf]
        m = pb.bone.matrix_local
        pb.matrix = Matrix.Translation(m.translation) @ Matrix.Rotation(sgn * angle, 4, "Y") @ m.to_3x3().to_4x4()
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def reset_pose(body):
    for pb in body.rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


def deform_matrices(body):
    return np.array([np.array(pb.matrix @ pb.bone.matrix_local.inverted()) for pb in
                     (body.rig.pose.bones[b] for b in body.bones)])


def posed_body(body):
    dg = bpy.context.evaluated_depsgraph_get(); dg.update()
    ev = body.obj.evaluated_get(dg)
    me = ev.to_mesh(); a = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", a); ev.to_mesh_clear()
    return a.reshape(-1, 3)


# ---------- перенос с кожи ----------

def correspond(body, body_co, co, surfaces=None):
    tree, idx = body.tree(body_co, surfaces)
    tri = np.zeros(len(co), int); bary = np.zeros((len(co), 3)); dist = np.zeros(len(co))
    for i, p in enumerate(co):
        loc, nrm, k, d = tree.find_nearest(Vector(p))
        t = idx[k]; tri[i] = t; dist[i] = d
        bary[i] = poly_3d_calc([Vector(body_co[j]) for j in body.tris[t]], loc)
    return tri, bary, dist


def interp(values, tris, tri, bary):
    return np.einsum("ij,ij...->i...", bary, values[tris[tri]])


def skirt_weights(body, co, W):
    """Подол ведут бёдра: левая половина — левое, правая — правое, у пояса — таз; переход мягкий."""
    hip = body.head("thigh_l").z
    xc = body.head("pelvis").x
    below = co[:, 2] < hip
    width = abs(body.head("thigh_l").x - xc) + 0.12
    skirt = below & (np.abs(co[:, 0] - xc) < width)
    side = np.clip((co[:, 0] - xc) / 0.08 + 0.5, 0, 1)  # 1 — левая
    p = np.clip((co[:, 2] - (hip - 0.18)) / 0.18, 0, 1)
    new = np.zeros_like(W)
    c = body.col
    new[:, c["pelvis"]] = p
    new[:, c["thigh_l"]] = (1 - p) * side
    new[:, c["thigh_r"]] = (1 - p) * (1 - side)
    blend = np.clip((hip - co[:, 2]) / 0.06, 0, 1)[:, None] * skirt[:, None]
    return W * (1 - blend) + new * blend


def rigidify(W, groups, mask=None, share=0.0):
    """Каждая группа вершин (деталь) — на одну кость: ту, что весит в ней больше всего. Деталь, у которой
    главная кость держит меньше share веса (рукав через локоть), остаётся мягкой."""
    out = W.copy()
    for g in np.unique(groups):
        sel = groups == g
        if mask is not None:
            sel = sel & mask
        if not sel.any():
            continue
        tot = W[sel].sum(axis=0)
        b = tot.argmax()
        if tot[b] < share * tot.sum():
            continue
        out[sel] = 0; out[sel, b] = 1
    return out


def vertex_normals(co, tris):
    F = np.asarray(tris)
    fn = np.cross(co[F[:, 1]] - co[F[:, 0]], co[F[:, 2]] - co[F[:, 0]])
    nrm = np.zeros_like(co)
    for k in range(3):
        np.add.at(nrm, F[:, k], fn)
    return nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-12)


def push_out(co, tree, clearance, edges, faces, iters=3, reach=0.03):
    """Как Shrinkwrap «снаружи поверхности»: вершины ближе clearance к коже (или чуть за ней, до reach) —
    наружу по нормали кожи. Только те, чья нормаль смотрит туда же, куда нормаль кожи под ними:
    подкладка (нормаль внутрь) и вершины у чужого места (между ногами, у бока) не трогаются — иначе иглы.
    Сдвиг сглажен и ограничен."""
    for _ in range(iters):
        push = np.zeros_like(co)
        vn = vertex_normals(co, faces)
        for i, p in enumerate(co):
            loc, nrm, k, d = tree.find_nearest(Vector(p), reach)
            if loc is None:
                continue
            n = np.array(nrm)
            if np.dot(n, vn[i]) < 0.3:
                # нормаль ткани смотрит иначе — проверить лучом, не внутри ли тела: луч наружу по нормали кожи
                # упирается в кожу изнутри (с изнанки грани) — значит внутри; на поверхность с зазором
                hit = tree.ray_cast(Vector(p), Vector(n), reach + 0.03)
                if hit[0] is not None and np.dot(np.array(hit[1]), n) > 0:
                    push[i] = np.array(hit[0]) - p + n * clearance
                continue
            sd = np.dot(p - np.array(loc), n)
            if sd < clearance:
                push[i] = n * min(clearance - sd, reach)
        if not push.any():
            break
        ln = np.linalg.norm(push, axis=1)
        sm = smooth_field(push, edges, len(co), 2)
        sl = np.linalg.norm(sm, axis=1)
        co = co + np.where((sl < ln)[:, None] & (ln > 0)[:, None], push, sm)
    return co


def coverage(body, body_co, item_tree, surface):
    """Доля вершин поверхности кожи, у которых луч по нормали упирается в вещь (до 12 см)."""
    m = body.mats.index(surface)
    vs = np.unique(np.concatenate([body.polys[i] for i in np.where(body.poly_mat == m)[0]]))
    hit = 0
    for v in vs:
        n = Vector(body.normals[v]); p = Vector(body_co[v]) + n * 0.001
        if item_tree.ray_cast(p, n, 0.12)[0] is not None:
            hit += 1
    return hit / max(len(vs), 1)


# ---------- сборка ----------

def build_item(item_id, spec, body, inner):
    obj, placed_by_author = load_item(item_id, spec)
    rest_co = body.co
    if placed_by_author:
        pass
    elif spec["anchor"] == "bracers":
        place_bracers(obj, body)
    else:
        place(obj, body, spec, rest_co)
    posed = False
    if spec.get("arms_down") and not placed_by_author:
        angle = sleeve_angle(mesh_co(obj), body)
        if angle > math.radians(5):  # рукава опущены; в настоящей T-позе позировать не нужно
            pose_arms(body, angle)
            posed = True
        print(f"POSE рукава вниз на {math.degrees(angle):.1f}°", "— позирую руки" if posed else "— T-поза")
    work_co = posed_body(body) if posed else rest_co
    co = mesh_co(obj)
    edges = edges_of(obj)
    # веса — с ближайшей кожи (в позе подгонки)
    if posed:
        # рукав (вдоль руки, за плечом) — с кожи рук, остальное — только с торса и бёдер: иначе бока под
        # мышками получают веса руки и при подъёме рук в T-позу их тянет вверх крыльями
        sleeve = sleeve_mask(body, co, work_co)
        tri = np.zeros(len(co), int); bary = np.zeros((len(co), 3))
        for mask, surf in ((sleeve, ["skin_upperarms", "skin_forearms", "skin_hands"]),
                           (~sleeve, ["skin_torso", "skin_thighs", "skin_head"])):
            if mask.any():
                t_, b_, _ = correspond(body, work_co, co[mask], surf)
                tri[mask], bary[mask] = t_, b_
    else:
        tri, bary, dist = correspond(body, work_co, co)
    W = smooth_field(interp(body.W, body.tris, tri, bary), edges, len(co), 3 if posed else 6)
    if spec.get("skirt"):
        W = skirt_weights(body, co, W)
    groups = loose_parts(len(co), edges)
    sizes = np.bincount(groups, minlength=len(co))
    small = sizes[groups] < 0.02 * len(co)
    if spec.get("skirt"):  # мелкие детали на подоле тоже мягкие — подол ведут бёдра
        small &= co[:, 2] > body.head("thigh_l").z
    if small.any():
        W = rigidify(W, np.where(small, groups, -1), small)
    if spec.get("rigid_objects"):
        pid = np.empty(len(co), int); obj.data.attributes["part_id"].data.foreach_get("value", pid)
        # пластины ниже бедра (набедренники, полы) — мягкие, их ведут бёдра; иначе в кувырке нога их прошивает
        hip = body.head("thigh_l").z
        cz = {g: co[pid == g, 2].mean() for g in np.unique(pid)}
        W = rigidify(W, np.where([cz[g] > hip for g in pid], pid, -1), np.array([cz[g] > hip for g in pid]), share=0.7)
    if "rigid_below" in spec:
        knee = landmark(body, spec["rigid_below"])
        low = co[:, 2] < knee
        top = W.argmax(axis=1)
        hard = np.zeros_like(W); hard[np.arange(len(co)), top] = 1
        W = np.where(low[:, None], smooth_field(hard, edges, len(co), 2), W)
    # стёганка: в T-позу обратным скиннингом
    if posed:
        # из позы подгонки в T-позу — смешением обратных поворотов костей (как обычный скиннинг):
        # обращать смешанную матрицу нельзя — обратная к смеси поворотов раздувает объём пузырями
        Minv = np.linalg.inv(deform_matrices(body))
        Wn = W / np.maximum(W.sum(1, keepdims=True), 1e-9)
        S = np.einsum("vb,bij->vij", Wn, Minv)
        h = np.c_[co, np.ones(len(co))]
        co = np.einsum("vij,vj->vi", S, h)[:, :3]
        reset_pose(body)
        tri, bary, dist = correspond(body, rest_co, co)
    # срезы
    keep = np.ones(len(co), bool)
    if spec.get("cut_top"):
        keep &= co[:, 2] < body.head("thigh_l").z + 0.05
    if spec.get("cut_feet"):
        keep &= co[:, 2] > body.head("foot_l").z + 0.005
    # ключи формы — смещение кожи в ближайшей точке
    keys = {}
    for k in body.keys:
        d = smooth_field(interp(body.key_co[k] - rest_co, body.tris, tri, bary), edges, len(co), 4)
        if spec.get("rigid_objects"):
            pid = np.empty(len(co), int); obj.data.attributes["part_id"].data.foreach_get("value", pid)
            for g in np.unique(pid):
                d[pid == g] = d[pid == g].mean(axis=0)
        keys[k] = co + d
    # выталкивание: из тела и из внутренних слоёв, для базы и каждого ключа
    obj.data.calc_loop_triangles()
    tris_ = [t.vertices[:] for t in obj.data.loop_triangles]

    def outward(shape_co, key):
        bco = rest_co if key is None else body.key_co[key]
        shape_co = push_out(shape_co, body.tree(bco)[0], spec.get("clear", CLEAR_BODY), edges, tris_, reach=0.06)  # мышцы Tripo глубоко в ткани
        for o in inner:
            ico = o["co"] if key is None else o["keys"][key]
            t = BVHTree.FromPolygons([Vector(v) for v in ico], o["faces"])
            shape_co = push_out(shape_co, t, CLEAR_ITEM, edges, tris_)
        return shape_co
    co = outward(co, None)
    for k in keys:
        keys[k] = outward(keys[k], k)
    set_co(obj, co)
    # срез — по граням, все вершины которых уходят
    if not keep.all():
        bm = bmesh.new(); bm.from_mesh(obj.data); bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
        orig = bm.verts.layers.int.new("orig")
        for v in bm.verts:
            v[orig] = v.index
        dead = [f for f in bm.faces if not all(keep[v.index] for v in f.verts)]
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        idx = np.array([v[orig] for v in bm.verts])
        bm.to_mesh(obj.data); bm.free()
        co, W = co[idx], W[idx]
        keys = {k: v[idx] for k, v in keys.items()}
        print(f"CUT осталось {len(idx)} из {len(keep)} вершин")
    # веса и ключи в объект
    Wn = W / np.maximum(W.sum(1, keepdims=True), 1e-9)
    top = np.argsort(-Wn, axis=1)[:, :4]
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    groups_ = {n: obj.vertex_groups.new(name=n) for n in body.bones}
    for v in range(len(co)):
        w = Wn[v, top[v]]; w = w / max(w.sum(), 1e-9)
        for j, b in enumerate(top[v]):
            if w[j] > 0.002:
                groups_[body.bones[b]].add([v], float(w[j]), "REPLACE")
    obj.shape_key_clear()
    obj.shape_key_add(name="Basis", from_mix=False)
    for k, kc in keys.items():
        kb = obj.shape_key_add(name=k, from_mix=False); kb.data.foreach_set("co", kc.ravel())
        kb.value = 0.0  # новый ключ Blender ставит на 1
    obj.parent = body.rig
    obj.matrix_parent_inverse.identity()  # у объектов из glb осталась матрица от бывшей пустышки-родителя
    obj.matrix_world = Matrix.Identity(4)
    obj.modifiers.clear()
    obj.modifiers.new("Armature", "ARMATURE").object = body.rig
    if "part_id" in obj.data.attributes:
        obj.data.attributes.remove(obj.data.attributes["part_id"])
    # что прячет
    faces = [list(p.vertices) for p in obj.data.polygons]
    itree = BVHTree.FromPolygons([Vector(v) for v in co], faces)
    hides = []
    for s in body.mats:  # что прятать — по замыслу вещи (hides), с проверкой: луч по нормали кожи в вещь
        if s == "skin_head":
            continue
        f = coverage(body, rest_co, itree, s)
        mark = ""
        if s in spec["hides"]:
            if f >= COVER_MIN or spec.get("force_hide"):
                hides.append(s)
            else:
                mark = "  ← мало, не прячу"
        print(f"  {s:15s} закрыто {f * 100:5.1f}%{mark}")
    print("HIDES", item_id, hides)
    return obj, dict(co=co, keys=keys, faces=faces, layer=spec["layer"], hides=hides)


def shrink_textures(objs):
    for o in objs:
        for m in o.data.materials:
            if not m or not m.node_tree:
                continue
            for n in m.node_tree.nodes:  # ткань и кожа — матовые: без блеска «лака»
                if n.type == "BSDF_PRINCIPLED":
                    n.inputs["Roughness"].default_value = 1.0
                    n.inputs["Metallic"].default_value = 0.0
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and max(n.image.size) > MAX_TEXTURE:
                    k = MAX_TEXTURE / max(n.image.size)
                    n.image.scale(int(n.image.size[0] * k), int(n.image.size[1] * k)); n.image.pack()


def export(rig, obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True); obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_yup=True, export_apply=False,
                              export_morph=True, export_morph_normal=True, export_skins=True,
                              export_animations=False, export_format="GLB")
    print("GLB", path)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    body = Body()
    done, made = {}, {}
    hides = json.load(open(OUT_HIDES)) if os.path.exists(OUT_HIDES) else {}
    for item_id in ORDER:
        spec = ITEMS[item_id]
        inner = [d for k, d in done.items() if d["layer"] < spec["layer"]]
        obj, data = build_item(item_id, spec, body, inner)
        done[item_id], made[item_id] = data, obj
        hides[item_id] = {"meshes": [obj.name], "hides": data["hides"]}
    shrink_textures(made.values())
    os.makedirs(OUT_DIR, exist_ok=True)
    for item_id, obj in made.items():
        if args and item_id not in args:
            continue
        for other in made.values():  # одноимённые части (сейчас нет) — по очереди
            other.hide_set(other is not obj)
        export(body.rig, obj, f"{OUT_DIR}/{item_id}.glb")
    for o in made.values():
        o.hide_set(False)
    json.dump(hides, open(OUT_HIDES, "w"), ensure_ascii=False, indent=1)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print("SAVED", OUT_BLEND)


if __name__ == "__main__":
    main()
