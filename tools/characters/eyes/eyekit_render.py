"""Текстуры глаз из бесплатного Eye Kit (CG Boost, шейдеры «Jim's Eyeball/Iris Shader») для набора kit_eyes.blend.

  "/d/Blender/blender.exe" -b --factory-startup --disable-autoexec art/blender/eyekit/Eye_Kit_Demo_Models.blend \
      --python tools/characters/eyes/eyekit_render.py -- [вариант ...] [--size 1024] [--out art/eyes]

Без вариантов — все из VARIANTS. Результат: art/eyes/eye_<вариант>.png — вид спереди, глаз во весь кадр
(та же раскладка, что ждёт build_eye_kit.py: центр = зрачок, край кадра = контур яблока), потом build_eye_kit.py.

Как устроено: в Eye Kit форма радужки/зрачка — ключи формы (drivers от пустышек DRV_*), цвет — процедурный шейдер.
glTF шейдер не переносит, поэтому глаз «фотографируется» спереди: копия сетки пресета с нужными ключами формы,
Principled внутри шейдеров заменён на Emission того же цвета (снимается чистый цвет без света и бликов,
прозрачная линза остаётся прозрачной), ортокамера, Standard. Блик и свечение — уже в игре.
--disable-autoexec обязателен: скриптов в файле нет (проверено 2026-11-28), но так ничего из файла не исполнится.

Вариант = пресет Eye Kit + правки:
  iris/pupil  −1..1 — размер радужки/зрачка (ключи Iris/Pupil - Small/Large), None = как в пресете;
  vslit/hslit/star 0..1 — форма зрачка (вертикальная щель, горизонтальная, звезда);
  lens 0..1 — выпуклость линзы; I = входы шейдера радужки, E = входы шейдера яблока (имена как в Eye Kit).
"""
import bpy, os, sys
from math import radians

# «Тень от века» на яблоке в игре лишняя (веко своё или его нет) — выключена у всех.
EYEBALL_DEFAULTS = {"Fake Shadow Strength": 0.0}
VARIANTS = {
    "human_blue":  dict(preset="HumanBlue2"),
    "human_brown": dict(preset="HumanBlue2", I={"Primary Color": (0.22, 0.10, 0.03, 1), "Secondary Color": (0.08, 0.035, 0.01, 1),
                                                 "Density": 1.5, "Streaks Intensity": 0.3}),
    "human_green": dict(preset="HumanBlue2", I={"Primary Color": (0.35, 0.45, 0.12, 1), "Secondary Color": (0.25, 0.15, 0.04, 1),
                                                 "Density": 1.2, "Streaks Intensity": 0.25}),
    "wolf":   dict(preset="Reptile", iris=0.7, pupil=-0.1, vslit=0.0, hslit=0.0, star=0.0,
                   I={"Primary Color": (1.0, 0.55, 0.06, 1), "Secondary Color": (0.55, 0.18, 0.01, 1)},
                   E={"Base Color": (0.22, 0.13, 0.07, 1), "Redness Intensity": 0.15}),
    "cat":    dict(preset="Reptile", iris=0.8, vslit=1.0, hslit=0.0, star=0.0,
                   I={"Primary Color": (0.75, 0.8, 0.1, 1), "Secondary Color": (0.3, 0.45, 0.02, 1)},
                   E={"Base Color": (0.3, 0.28, 0.1, 1)}),
    "reptile": dict(preset="Reptile"),
    "dragon": dict(preset="Reptile", iris=0.9, vslit=1.0, hslit=0.0, star=0.0,
                   I={"Primary Color": (1.0, 0.25, 0.02, 1), "Secondary Color": (0.35, 0.01, 0.0, 1)},
                   E={"Base Color": (0.35, 0.08, 0.02, 1)}),
    "goat":   dict(preset="Reptile", iris=0.8, vslit=0.0, hslit=1.0, star=0.0,
                   I={"Primary Color": (0.85, 0.65, 0.2, 1), "Secondary Color": (0.4, 0.25, 0.05, 1)},
                   E={"Base Color": (0.25, 0.2, 0.12, 1)}),
    "evil":   dict(preset="Evil"),
    "demon":  dict(preset="Evil", star=0.5, vslit=0.0, hslit=0.0, pupil=0.2,
                   I={"Primary Color": (1.0, 0.3, 0.05, 1), "Secondary Color": (1.0, 0.02, 0.0, 1)}),
    "undead": dict(preset="HumanBlue2", pupil=-0.5,
                   I={"Primary Color": (0.75, 0.8, 0.85, 1), "Secondary Color": (0.45, 0.5, 0.55, 1)},
                   E={"Base Color": (0.55, 0.55, 0.5, 1), "Redness Intensity": 0.0}),
    "mystic": dict(preset="Mat"),
}

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
size, out_dir, names = 1024, None, []
i = 0
while i < len(argv):
    if argv[i] == "--size": size = int(argv[i + 1]); i += 2
    elif argv[i] == "--out": out_dir = argv[i + 1]; i += 2
    else: names.append(argv[i]); i += 1
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
out_dir = os.path.abspath(out_dir or os.path.join(ROOT, "art", "eyes"))
names = names or list(VARIANTS)

# 1. Principled → Emission того же цвета во всех шейдерах Eye Kit (только в памяти, файл не сохраняется).
for g in bpy.data.node_groups:
    if g.bl_idname != "ShaderNodeTree":
        continue
    for p in [n for n in g.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled"]:
        em = g.nodes.new("ShaderNodeEmission"); em.location = p.location
        bc = p.inputs["Base Color"]
        if bc.is_linked:
            g.links.new(bc.links[0].from_socket, em.inputs["Color"])
        else:
            em.inputs["Color"].default_value = bc.default_value
        out_sock = em.outputs["Emission"]
        ec, es = p.inputs["Emission Color"], p.inputs["Emission Strength"]
        if es.is_linked or es.default_value > 0.0:     # свечение радужки (пресет Evil) — прибавить к цвету
            em2 = g.nodes.new("ShaderNodeEmission")
            if ec.is_linked: g.links.new(ec.links[0].from_socket, em2.inputs["Color"])
            else: em2.inputs["Color"].default_value = ec.default_value
            if es.is_linked: g.links.new(es.links[0].from_socket, em2.inputs["Strength"])
            else: em2.inputs["Strength"].default_value = es.default_value
            add = g.nodes.new("ShaderNodeAddShader")
            g.links.new(out_sock, add.inputs[0]); g.links.new(em2.outputs[0], add.inputs[1])
            out_sock = add.outputs[0]
        al = p.inputs["Alpha"]
        if al.is_linked or al.default_value < 1.0:     # линза: прозрачность через Alpha — сохранить
            tr = g.nodes.new("ShaderNodeBsdfTransparent")
            mx = g.nodes.new("ShaderNodeMixShader")
            if al.is_linked:
                g.links.new(al.links[0].from_socket, mx.inputs["Fac"])
            else:
                mx.inputs["Fac"].default_value = al.default_value
            g.links.new(tr.outputs[0], mx.inputs[1]); g.links.new(em.outputs[0], mx.inputs[2])
            out_sock = mx.outputs[0]
        tw = p.inputs["Transmission Weight"]
        if tw.is_linked or tw.default_value > 0.0:     # линза яблока — стекло: снимать как прозрачное
            tr = g.nodes.new("ShaderNodeBsdfTransparent")
            mx = g.nodes.new("ShaderNodeMixShader")
            if tw.is_linked:
                g.links.new(tw.links[0].from_socket, mx.inputs["Fac"])
            else:
                mx.inputs["Fac"].default_value = tw.default_value
            g.links.new(out_sock, mx.inputs[1]); g.links.new(tr.outputs[0], mx.inputs[2])
            out_sock = mx.outputs[0]
        for l in list(p.outputs["BSDF"].links):
            g.links.new(out_sock, l.to_socket)

# 2. Сцена для съёмки.
sc = bpy.data.scenes.new("EyeShot")
sc.render.engine = "CYCLES"
sc.cycles.samples = 64
sc.cycles.use_denoising = False
sc.cycles.max_bounces = 2
sc.cycles.transparent_max_bounces = 16
sc.render.resolution_x = sc.render.resolution_y = size
sc.render.resolution_percentage = 100
sc.render.film_transparent = False
sc.view_settings.view_transform = "Standard"
sc.view_settings.look = "None"
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGB"
w = bpy.data.worlds.new("EyeShotWorld"); sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.0, 0.0, 0.0, 1)
cam = bpy.data.objects.new("EyeCam", bpy.data.cameras.new("EyeCam"))
cam.data.type = "ORTHO"
cam.location = (0, -10, 0); cam.rotation_euler = (radians(90), 0, 0)   # смотрит в +Y на «лицо» глаза (оно в −Y)
sc.collection.objects.link(cam); sc.camera = cam

KEYS = {"Iris - Small", "Iris - Large", "Pupil - Small", "Pupil - Large", "Lens Shape",
        "Pupil Modifier - Vertical Slit", "Pupil Modifier - Horizontal Slit", "Pupil Modifier - Star"}

def setup(name, v):
    src = bpy.data.objects[f"Eye_{v['preset']}_R" if v["preset"] != "Mat" else "Eye_Mat_R.001"]
    me = src.data.copy(); me.name = f"EyeShot_{name}"
    key = me.shape_keys
    if key.animation_data:
        key.animation_data_clear()
    kb = key.key_blocks
    base = {k.name: src.data.shape_keys.key_blocks[k.name].value for k in kb}   # значения пресета (уже от drivers)
    for k in kb:
        k.value = base[k.name]
    for arg, small, large in (("iris", "Iris - Small", "Iris - Large"), ("pupil", "Pupil - Small", "Pupil - Large")):
        if v.get(arg) is not None:
            a = v[arg]
            kb[small].value, kb[large].value = max(0.0, -a), max(0.0, a)
    for arg, kname in (("vslit", "Pupil Modifier - Vertical Slit"), ("hslit", "Pupil Modifier - Horizontal Slit"),
                       ("star", "Pupil Modifier - Star"), ("lens", "Lens Shape")):
        if v.get(arg) is not None:
            kb[kname].value = v[arg]
    for slot in range(len(me.materials)):
        m = me.materials[slot].copy(); m.name = f"EyeShot_{name}_{slot}"
        me.materials[slot] = m
        grp = next(n for n in m.node_tree.nodes if n.bl_idname == "ShaderNodeGroup")
        edits = dict(EYEBALL_DEFAULTS) if slot == 0 else {}
        edits.update(v.get("E" if slot == 0 else "I") or {})
        for k2, val in edits.items():
            grp.inputs[k2].default_value = val
    ob = bpy.data.objects.new(f"EyeShot_{name}", me)
    for mod in src.modifiers:
        if mod.type == "SUBSURF":
            s = ob.modifiers.new("Subsurf", "SUBSURF"); s.levels = s.render_levels = mod.render_levels
    sc.collection.objects.link(ob)
    xs = [vt.co.x for vt in me.vertices]; zs = [vt.co.z for vt in me.vertices]
    cam.data.ortho_scale = max(max(xs) - min(xs), max(zs) - min(zs)) * 0.97   # край кадра чуть внутри контура
    return ob, {k.name: round(k.value, 3) for k in kb if k.name in KEYS}

os.makedirs(out_dir, exist_ok=True)
for name in names:
    v = VARIANTS[name]
    ob, keys = setup(name, v)
    sc.render.filepath = os.path.join(out_dir, f"eye_{name}.png")
    bpy.ops.render.render(write_still=True, scene=sc.name)
    print("EYEKIT", name, v["preset"], keys, "->", sc.render.filepath)
    sc.collection.objects.unlink(ob)
