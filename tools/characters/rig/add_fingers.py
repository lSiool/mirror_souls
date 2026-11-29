"""Пальцы по сетке (кости с именами Mixamo) — когда авториг Mixamo пальцев не нашёл.

  "/d/Blender/blender.exe" -b --python tools/characters/rig/add_fingers.py -- <rig.blend> <out.blend> [доля_среза=0.3 eps=0.014]

Mixamo на когтистой кисти даёт «указательный палец» из 4 костей по 5 мм у кончика когтя (оборотень v2, даже при
Standard Skeleton 65) — кисть фактически одна кость. Сетка грубая и местами разорвана, поэтому пальцы ищутся
не по рёбрам, а по пространству:
  1. точки кисти — где ведут Hand/HandIndex*; ось кисти — от запястья к самым дальним точкам; t — проекция на ось;
  2. точки дальше доля_среза·t_max группируются по близости (eps, м): каждая крупная группа — палец
     (у оборотня: большой + 3 пальца; 2026-11-28 проверено раскраской групп);
  3. средняя линия пальца — центры срезов группы вдоль её главного направления; к ладони линия продлевается до
     костяшки (длинные пальцы — до t_основания, большой — ближе к запястью);
  4. длинные пальцы — группы дальше 0.6·t_max; большой — из прочих тот, чей кончик дальше всех вбок от оси
     (прочие группы — бугры ладони); длинные по удалённости от большого:
     Index, Middle, Ring, Pinky (сколько найдено);
  5. 3 кости на палец по 0 / 0.42 / 0.72 / 1.0 длины + короткая 4-я; веса — плавное поле вдоль средних линий
     (сетка — сотни осколков: палец из нескольких кусков, жёсткие куски рвали коготь от основания):
     ладонь остаётся Hand, у костяшки переход, в суставах — узкий.
Прежние кости пальцев (Index Mixamo или прошлый прогон) удаляются, их веса отдаются Hand — можно перезапускать. Имена mixamorig_<Side>Hand<Палец><1..4>
уже есть в карте костей Godot (mixamo_bone_map.tres). Исходный .blend не меняется.
"""
import bpy, sys, collections
from mathutils import Vector, kdtree

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
CUT = float(argv[2]) if len(argv) > 2 else 0.3
EPS = float(argv[3]) if len(argv) > 3 else 0.014
MIN_PTS = 15
FRACS = (0.0, 0.42, 0.72, 1.0)
NAMES = ("Thumb", "Index", "Middle", "Ring", "Pinky")

bpy.ops.wm.open_mainfile(filepath=src)
ob = bpy.data.objects["Werewolf_Young"]; rig = bpy.data.objects["Werewolf_Rig"]
M, R = ob.matrix_world, rig.matrix_world
me = ob.data; vg = ob.vertex_groups
P = [M @ v.co for v in me.vertices]


def smooth(e0, e1, x):
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def clusters(ids, eps):
    kd = kdtree.KDTree(len(ids))
    for j, i in enumerate(ids): kd.insert(P[i], j)
    kd.balance(); left = set(range(len(ids))); res = []
    while left:
        s = left.pop(); st = [s]; c = [s]
        while st:
            a = st.pop()
            for _, j, _ in kd.find_range(P[ids[a]], eps):
                if j in left: left.discard(j); st.append(j); c.append(j)
        res.append([ids[j] for j in c])
    return res


def main_dir(pts):
    c = sum(pts, Vector()) / len(pts)
    # главное направление — степенной итерацией по ковариации
    d = (max(pts, key=lambda p: (p - c).length) - c).normalized()
    for _ in range(20):
        nd = Vector()
        for p in pts:
            q = p - c; nd += q * q.dot(d)
        if nd.length < 1e-9: break
        d = nd.normalized()
    return c, d


def seg_param(p, a, b):
    ab = b - a; L2 = ab.length_squared
    u = 0.0 if L2 < 1e-12 else max(0.0, min(1.0, (p - a).dot(ab) / L2))
    return u, (a + ab * u - p).length


plan = {}
for side in ("Left", "Right"):
    hand = vg[f"mixamorig_{side}Hand"]
    old = [g for g in vg if g.name.startswith(f"mixamorig_{side}Hand") and g.name != hand.name]   # Index Mixamo или прошлый прогон
    hand_ids = {hand.index} | {g.index for g in old if g}
    hv = []
    for v in me.vertices:
        if not v.groups: continue
        if max(v.groups, key=lambda g: g.weight).group in hand_ids: hv.append(v.index)
        extra = sum(g.weight for g in v.groups if g.group in hand_ids and g.group != hand.index)
        if extra > 0:
            base = next((g.weight for g in v.groups if g.group == hand.index), 0.0)
            hand.add([v.index], base + extra, "REPLACE")
    for g in old:
        if g: vg.remove(g)
    W = R @ rig.data.bones[f"mixamorig_{side}Hand"].head_local
    far = sorted(hv, key=lambda i: (P[i] - W).length)[-max(5, len(hv) // 10):]
    A = (sum((P[i] for i in far), Vector()) / len(far) - W).normalized()
    t = {i: (P[i] - W).dot(A) for i in hv}
    tmax = max(t.values())
    groups = [c for c in clusters([i for i in hv if t[i] > CUT * tmax], EPS) if len(c) >= MIN_PTS]
    if len(groups) < 2:
        print(f"FINGERS {side}: групп {len(groups)} — пальцы не строю"); continue
    fingers = []
    for c in groups:
        pts = [P[i] for i in c]
        cen, d = main_dir(pts)
        if (cen + d - W).dot(A) < (cen - W).dot(A): d = -d          # направление — к кончику
        s = [(p - cen).dot(d) for p in pts]
        s0, s1 = min(s), max(s)
        n = max(3, min(8, int((s1 - s0) / 0.012)))
        line = []
        for k in range(n + 1):
            a, b = s0 + (s1 - s0) * k / (n + 1), s0 + (s1 - s0) * (k + 1) / (n + 1)
            bin_ = [p for p, sv in zip(pts, s) if a <= sv <= b]
            if bin_: line.append(sum(bin_, Vector()) / len(bin_))
        tip = max(pts, key=lambda p: (p - cen).dot(d))
        line.append(tip)
        tb = min(t[i] for i in c)
        fingers.append({"ids": set(c), "line": line, "t_base": tb, "dir": d})
    # длинные пальцы доходят дальше 0.6·t_max; из прочих групп большой палец — чей кончик дальше всех вбок от оси
    # кисти; остальные группы — бугры ладони (у оборотня их 1–2), они остаются на Hand
    def side_off(f):
        q = f["line"][-1] - W
        return (q - A * q.dot(A)).length
    for f in fingers:
        f["t_tip"] = (f["line"][-1] - W).dot(A)
    rest = [f for f in fingers if f["t_tip"] >= 0.6 * tmax]
    others = [f for f in fingers if f["t_tip"] < 0.6 * tmax]
    if not rest or not others:
        print(f"FINGERS {side}: длинных {len(rest)}, прочих {len(others)} — пальцы не строю"); continue
    thumb = max(others, key=side_off)
    rest = sorted(rest, key=lambda f: (f["line"][-1] - thumb["line"][-1]).length)
    order = ([thumb] + rest)[:5]
    t_knuckle = min(f["t_base"] for f in rest) * 0.85 if rest else thumb["t_base"]
    for name, f in zip(NAMES, order):
        f["name"] = name
        # продлить линию к костяшке вдоль начального направления
        first = f["line"][0]; d0 = (f["line"][1] - first).normalized() if len(f["line"]) > 1 else f["dir"]
        goal_t = (thumb["t_base"] * 0.45) if name == "Thumb" else t_knuckle
        tf = (first - W).dot(A)
        denom = d0.dot(A)
        back = (tf - goal_t) / denom if denom > 0.2 else 0.0
        back = min(back, 0.05)                      # не дальше 5 см: при пологом направлении продление «улетает»
        if back > 0: f["line"].insert(0, first - d0 * back)
        segL = [(f["line"][k + 1] - f["line"][k]).length for k in range(len(f["line"]) - 1)]
        f["L"] = sum(segL); f["segL"] = segL
        # радиус пальца — 90-й перцентиль расстояния точек группы до линии
        rs = sorted(min(seg_param(P[i], f["line"][k], f["line"][k + 1])[1] for k in range(len(segL))) for i in f["ids"])
        f["r"] = max(0.008, rs[int(len(rs) * 0.9)] * 1.3)
    def at_frac(f, fr):
        goal = fr * f["L"]; acc = 0.0
        for k, L in enumerate(f["segL"]):
            if acc + L >= goal or k == len(f["segL"]) - 1:
                u = 0.0 if L < 1e-9 else min(1.0, (goal - acc) / L)
                return f["line"][k].lerp(f["line"][k + 1], u)
            acc += L
    for f in order:
        f["joints"] = [at_frac(f, fr) for fr in FRACS]
    plan[side] = {"fingers": order, "hand": hand.name, "hv": hv, "axis": A}
    print(f"FINGERS {side}: групп {len(groups)}; " + ", ".join(
        f"{f['name']} длина {f['L']:.3f} r {f['r']:.3f} точек {len(f['ids'])}" for f in order))

if not plan:
    sys.exit("пальцы не построены")

# кости
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones; Ri = R.inverted()
for side, pl in plan.items():
    for b in [b for b in eb if b.name.startswith(f"mixamorig_{side}Hand") and b.name != f"mixamorig_{side}Hand"]:
        eb.remove(b)
    handb = eb[f"mixamorig_{side}Hand"]
    fs = pl["fingers"]
    across = (fs[-1]["joints"][0] - fs[1]["joints"][0]) if len(fs) > 2 else Vector((0, 1, 0))
    palm_n = pl["axis"].cross(across).normalized()          # нормаль ладони: Z костей пальцев, сгиб — вокруг X
    for f in pl["fingers"]:
        js = f["joints"]; parent = handb
        for k in range(4):
            nm = f"mixamorig_{side}Hand{f['name']}{k + 1}"
            b = eb.get(nm) or eb.new(nm)
            if k < 3:
                b.head, b.tail = Ri @ js[k], Ri @ js[k + 1]
            else:
                d = (js[3] - js[2]).normalized() * max(0.008, f["L"] * 0.1)
                b.head, b.tail = Ri @ js[3], Ri @ (js[3] + d)
            if (b.tail - b.head).length < 1e-4:
                b.tail = b.head + Vector((0, 0, 0.005))
            b.parent = parent; b.use_connect = k > 0
            b.align_roll(Ri.to_3x3() @ palm_n)
            b.use_deform = k < 3
            parent = b
bpy.ops.object.mode_set(mode="OBJECT")

# веса — плавное поле вдоль средних линий. Сетка — ~1200 отдельных осколков (палец из 3–5 кусков: основание,
# середина, коготь), поэтому вес задаётся по положению в пространстве, а не по кускам: соседние куски получают почти
# одинаковые веса и не расходятся (2026-11-28: жёсткие куски рвали коготь от основания). Между пальцами — смесь.
def line_param(f, p):
    acc, bd, bs = 0.0, 1e9, 0.0
    last = len(f["segL"]) - 1
    for k, L in enumerate(f["segL"]):
        a, b = f["line"][k], f["line"][k + 1]
        if k == last:
            # последний отрезок — лучом за кончик: коготь длиннее найденного кончика идёт с последней костью целиком
            ab = b - a; u = max(0.0, (p - a).dot(ab) / max(ab.length_squared, 1e-12)); u = min(u, 1.0 + 0.06 / max(L, 1e-6))
            dd = (a + ab * u - p).length
        else:
            u, dd = seg_param(p, a, b)
        if dd < bd: bd, bs = dd, acc + u * L
        acc += L
    return bd, bs


for side, pl in plan.items():
    hand = vg[pl["hand"]]
    fl = pl["fingers"]
    for f in fl:
        f["groups"] = [vg.get(f"mixamorig_{side}Hand{f['name']}{k + 1}") or vg.new(name=f"mixamorig_{side}Hand{f['name']}{k + 1}") for k in range(3)]
    n_f = 0
    for i in pl["hv"]:
        v = me.vertices[i]
        hw = next((g.weight for g in v.groups if g.group == hand.index), 0.0)
        if hw <= 0: continue
        infl = []
        for f in fl:
            dd, sv = line_param(f, P[i]); L = f["L"]
            w = smooth(2.2 * f["r"], 1.1 * f["r"], dd) * smooth(0.0, 0.18 * L, sv)
            if w > 1e-3: infl.append((f, w, sv))
        if not infl: continue
        tot = sum(w for _, w, _ in infl)
        share = min(1.0, max(w for _, w, _ in infl))         # сколько веса уходит пальцам (ладонь — остаток)
        hand.add([i], hw * (1 - share), "REPLACE")
        for f, w, sv in infl:
            L = f["L"]
            a = smooth((FRACS[1] - 0.06) * L, (FRACS[1] + 0.06) * L, sv)
            c = smooth((FRACS[2] - 0.06) * L, (FRACS[2] + 0.06) * L, sv)
            for g, wb in zip(f["groups"], ((1 - a), a * (1 - c), a * c)):
                ww = hw * share * (w / tot) * wb
                if ww > 1e-3: g.add([i], ww, "REPLACE")
        n_f += 1
    print(f"WEIGHTS {side}: вершин на пальцах {n_f} из {len(pl['hv'])}")
bpy.ops.wm.save_as_mainfile(filepath=out)
print("SAVED", out, "костей", len(rig.data.bones))
