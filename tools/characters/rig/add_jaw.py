"""Кость челюсти mixamorig_Jaw (дочь Head) и её веса — как в игровых ригах «человеческий скелет + доп. кости».

  "/d/Blender/blender.exe" -b --python tools/characters/rig/add_jaw.py -- <rig.blend> <out.blend> \
      [ось_y ось_z перед_y перед_z [низ_z назад_y0 назад_y1]]

Числа — мировые координаты (м), снимаются со снимка головы сбоку с сеткой (см. README рига):
  ось (y, z)    — сустав челюсти за углом рта; голова кости;
  перед (y, z)  — середина щели между верхними и нижними зубами спереди; линия «ось → перед» делит пасть:
                  ниже — нижняя челюсть, выше — верхняя;
  низ_z         — ниже этой высоты не трогать (шея, грудь);
  назад_y0..y1  — к шее вес челюсти плавно гаснет: при y ≤ y0 полный, при y ≥ y1 ноль (у оси — переход).
По умолчанию — числа оборотня v2 (2026-11-28): ось −0.09 1.75, перед −0.25 1.74, низ 1.60, назад −0.12 −0.065.
Зубы (материал «Teeth») — целыми зубами: остров ниже линии — весь на челюсть, выше — весь на голову.
Вес челюсти забирается у Head и Neck; прочие кости вершины не трогаются. Исходный .blend не меняется.
Кость не входит в карту костей Godot (имя сохраняется) — клипы её не двигают; открывает/закрывает пасть код врага.
"""
import bpy, bmesh, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
nums = [float(x) for x in argv[2:]]
HY, HZ, FY, FZ = nums[0:4] if len(nums) >= 4 else (-0.09, 1.75, -0.25, 1.74)
ZMIN, BY0, BY1 = nums[4:7] if len(nums) >= 7 else (1.60, -0.12, -0.065)
BAND = 0.006   # полуширина перехода у линии пасти, м

bpy.ops.wm.open_mainfile(filepath=src)
ob = bpy.data.objects["Werewolf_Young"]; rig = bpy.data.objects["Werewolf_Rig"]
M = ob.matrix_world; Ri = rig.matrix_world.inverted()


def smooth(e0, e1, x):
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


# 1. Кость
bpy.context.view_layer.objects.active = rig
for o in bpy.context.selected_objects: o.select_set(False)
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones
if "mixamorig_Jaw" in eb:
    eb.remove(eb["mixamorig_Jaw"])
jaw = eb.new("mixamorig_Jaw")
jaw.head = Ri @ Vector((0.0, HY, HZ))
d = Vector((0.0, FY - HY, FZ - HZ)).normalized()
down = Vector((0.0, d.z, -d.y))                     # перпендикуляр вниз к линии пасти
jaw.tail = Ri @ (Vector((0.0, HY, HZ)) + Vector((0.0, FY - HY, FZ - HZ)) * 0.9 + down * 0.03)
jaw.parent = eb["mixamorig_Head"]; jaw.use_connect = False
jaw.align_roll(rig.matrix_world.inverted().to_3x3() @ Vector((0, 0, 1)))   # ось X кости — вбок: открытие = поворот по X
jaw.use_deform = True
bpy.ops.object.mode_set(mode="OBJECT")

# 2. Веса
line_n = Vector((0.0, -d.z, d.y))                   # нормаль линии пасти «вверх» (в плоскости YZ)
if line_n.z < 0: line_n = -line_n
H = Vector((0.0, HY, HZ))
def jaw_w(p):
    if p.z < ZMIN or p.y > BY1:
        return 0.0
    above = (Vector((0.0, p.y, p.z)) - H).dot(line_n)   # >0 — выше линии пасти
    return smooth(BAND, -BAND, above) * smooth(BY1, BY0, p.y)

gj = ob.vertex_groups.get("mixamorig_Jaw") or ob.vertex_groups.new(name="mixamorig_Jaw")
gh = ob.vertex_groups["mixamorig_Head"]; gn = ob.vertex_groups.get("mixamorig_Neck")
take = {gh.index} | ({gn.index} if gn else set())
me = ob.data
teeth = {i for i, m in enumerate(me.materials) if m and "Teeth" in m.name}
# острова зубов
bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
tooth_w = {}
seen = set()
for f in bm.faces:
    if f.material_index not in teeth or f.index in seen:
        continue
    stack, isl = [f], set()
    while stack:
        g = stack.pop()
        if g.index in seen: continue
        seen.add(g.index); isl.update(v.index for v in g.verts)
        for e in g.edges:
            for h in e.link_faces:
                if h.material_index in teeth and h.index not in seen: stack.append(h)
    c = sum(((M @ me.vertices[i].co) for i in isl), Vector()) / len(isl)
    w = 1.0 if (Vector((0.0, c.y, c.z)) - H).dot(line_n) < 0 and c.y < BY1 else 0.0
    for i in isl: tooth_w[i] = w
bm.free()
n_jaw = n_mix = 0
low_teeth = sum(1 for w in tooth_w.values() if w > 0)
for v in me.vertices:
    w = tooth_w[v.index] if v.index in tooth_w else jaw_w(M @ v.co)
    if w <= 1e-3:
        continue
    pool = sum(g.weight for g in v.groups if g.group in take)
    if pool <= 0:
        continue
    for g in v.groups:
        if g.group in take:
            ob.vertex_groups[g.group].add([v.index], g.weight * (1 - w), "REPLACE")
    gj.add([v.index], pool * w, "REPLACE")
    n_jaw += 1; n_mix += w < 0.99
print(f"JAW вершин {n_jaw} (в переходе {n_mix}), вершин нижних зубов {low_teeth}; ось y={HY} z={HZ}, перед y={FY} z={FZ}")
bpy.ops.wm.save_as_mainfile(filepath=out)
print("SAVED", out)
