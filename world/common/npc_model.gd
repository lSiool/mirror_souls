class_name NpcModel
extends Node3D
## Живой облик жителя вместо капсулы: модель на скелете гуманоида, клипы — из общей библиотеки (HeroModel.clip_library)
## и свои (video2rig, §8.3 «Чем заняты жители»). Ходит между своими местами (SPOTS) и на каждом занят делом; говорит —
## поворачивается к герою. Уходит к себе и возвращается по игровому времени (goes_home).
## Новый житель — строка в LOOKS и Npc.look; без файла модели остаётся капсула.

const LOOKS := {
	&"glassblower": {
		scene = "res://assets/characters/glassblower/glassblower.glb",
		height = 1.75,
		walk = &"Walk",
		pace = 1.1,
		## Сидит на табурете: клипы «сел» и «встал»; aisle — глубина прохода перед печью, по нему ходит между местами и домой.
		sit = &"Sitting_Enter", stand = &"Sitting_Exit",
		aisle = -3.15,
		## Блик по материалам модели: ткань матовая, кожа чуть лоснится (как у Кузнеца, EnemyModel.SPECULAR).
		shine = {"cloth": 0.12, "leather": 0.3, "skin": 0.3, "glass": 0.6},
		## Игровое время, с: первый уход, как часто и на сколько (автор, 2026-12-25: примерно 15 минут).
		first = 1200.0, every = 3600.0, away = 900.0,
		## Места по кругу, первое — главное. at — от Npc (x, z); yaw — куда лицом; turn — насколько поворачивается к герою;
		## wakes — группа, которой достаётся stir(), когда он пришёл; acts — свои клипы (CLIPS), times — сколько дел подряд, rest — сколько секунд стоит между ними.
		spots = [
			## Сидит у горелки на краю стола и лепит фигурку.
			{at = Vector2(0.0, -2.5), yaw = 1.2, turn = 0.6, sits = true, idle = &"Sitting_Idle", talk = &"Sitting_Talking",
				acts = [&"figure_shape", &"figure_frown"], times = [3, 5], rest = [1.5, 5.0]},
			## Стоит за прилавком и протирает склянку.
			{at = Vector2(-2.8, -1.98), yaw = 0.25, turn = 1.1, idle = &"Idle", talk = &"Idle_Talking",
				acts = [&"wipe_light", &"wipe_check"], times = [2, 4], rest = [0.0, 1.5]},
			## Смотрит в зеркало правды (§8.14).
			{at = Vector2(-2.965, -4.115), yaw = -2.442, turn = 2.6, wakes = &"truth_mirror", idle = &"Idle", talk = &"Idle_Talking",
				acts = [&"mirror_goggles", &"mirror_touch"], times = [1, 2], rest = [1.0, 2.5]},
		],
		clips = "res://assets/characters/glassblower/clips/%s.glb",
		## Предметы: узел <имя>Grip ведёт клип, вне дела лежат на своём месте (rest — в пространстве Npc).
		tools = {
			&"Flask": {scene = "res://assets/props/glass_tools/prop_flask.glb", rest = Transform3D(Basis.IDENTITY, Vector3(-2.72, 1.04, -1.36))},
			&"Rod": {scene = "res://assets/props/glass_tools/prop_figure_tools.glb", rest = Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.42, 0.925, -2.12))},
			&"Tweezers": {scene = "res://assets/props/glass_tools/prop_figure_tools.glb", rest = Transform3D(Basis(Vector3.UP, 0.9), Vector3(0.62, 0.915, -2.14))},
		},
		## Горелка на краю стола: стоит всегда, там, где её держит клип «фигурка» (от главного места).
		burner = Vector3(0.0, 0.78, 0.157),
	},
	## Кузнец часовни: куёт у наковальни, правит шлем на чурбаке у горна, осматривает другой за верстаком, точит меч (docs/characters/npcs/chapel_smith.md).
	&"chapel_smith": {
		scene = "res://assets/characters/chapel_smith/chapel_smith.glb",
		height = 1.8,
		walk = &"Walk",
		pace = 1.1,
		sit = &"Sitting_Enter", stand = &"Sitting_Exit",
		## Проход за наковальней.
		aisle = -4.43,
		shine = {"cloth": 0.12, "leather": 0.3, "skin": 0.3, "hair": 0.15},
		spots = [
			## at — под наковальню: клипы сняты в 0,58 м от неё.
			{at = Vector2(0.0, -4.43), yaw = 0.0, turn = 0.9, idle = &"Idle", talk = &"Idle_Talking",
				acts = [&"forge_hammer", &"forge_hammer", &"forge_look"], times = [6, 9], rest = [0.0, 0.0], take = &"forge_take"},
			## Сидит у горна и правит шлем на чурбаке (STUMP в build_village.py); side — откуда заходит: сзади табурет.
			{at = Vector2(-1.81, -3.95), side = Vector2(-1.0, -3.95), yaw = 0.0, turn = 0.5, sits = true, idle = &"Sitting_Idle", talk = &"Sitting_Talking",
				acts = [&"helmet_fix"], times = [4, 6], rest = [0.0, 0.0], take = &"stump_take"},
			## Сидит за верстаком (BENCH): ударит по шлему, поднимет к свету, посмотрит.
			{at = Vector2(1.1, -6.34), side = Vector2(0.5, -6.34), yaw = 0.0, turn = 0.5, sits = true, idle = &"Sitting_Idle", talk = &"Sitting_Talking",
				acts = [&"helmet_look"], times = [2, 3], rest = [0.0, 0.0], take = &"bench_take"},
			## Точит меч (STONE, GRIND): камень стоит от него так же, как в съёмке, — нога на педали.
			{at = Vector2(1.333, -3.947), side = Vector2(0.72, -3.45), yaw = deg_to_rad(55.0), turn = 0.4, sits = true, idle = &"Grind_Idle", talk = &"Grind_Talking",
				acts = [&"sword_grind", &"sword_check"], times = [2, 4], rest = [0.0, 0.0], take = &"grind_take"},
		],
		## Клип с чужими ногами: сидит у точила — ноги по бокам станины, как в деле, а не сквозь неё.
		mixed = {&"Grind_Idle": [&"Sitting_Idle", &"sword_grind"], &"Grind_Talking": [&"Sitting_Talking", &"sword_grind"]},
		clips = "res://assets/characters/chapel_smith/clips/%s.glb",
		## Говорит — молот и клещи с заготовкой лежат на наковальне. fit — где готовая модель относительно хвата (video2rig/game_clips.py).
		## hand — предмет сидит на кости этой кисти, а не идёт своей дорожкой рядом (автор, 2026-12-27); rolls — рукоять
		## проворачивается в кулаке, как в клипе; остальные в деле сидят твёрдо.
		## Где такой предмет лежит (rest) — первый кадр клипа `take` на его месте.
		tools = {
			&"Hammer": {hand = &"RightHand", scene = "res://assets/props/smith/prop_smith_hammer.glb",
				fit = Transform3D(Vector3(0.1641, 0.5056, 0.1411), Vector3(0.3260, -0.2140, 0.3878), Vector3(0.4114, -0.0321, -0.3636), Vector3(-0.0384, 0.0248, -0.0459))},
			&"Tongs": {hand = &"LeftHand", scene = "res://assets/props/smith/prop_smith_tongs.glb"},
			## Второй молот — у чурбака, прислонён; шлем стоит там же, где в первом кадре клипа.
			&"HelmetHammer": {hand = &"RightHand", scene = "res://assets/props/smith/prop_smith_hammer.glb",
				fit = Transform3D(Vector3(-0.1059, 0.5396, 0.0100), Vector3(0.3537, 0.0617, 0.4167), Vector3(0.4077, 0.0867, -0.3589), Vector3(-0.0414, -0.0077, -0.0492))},
			&"Helmet": {scene = "res://assets/props/smith/prop_smith_helmet.glb",
				fit = Transform3D(Vector3(0.3584, 0.0504, 0.0769), Vector3(-0.0515, 0.3664, 0.0000), Vector3(-0.0762, -0.0107, 0.3619), Vector3(-0.0026, -0.0046, 0.0121)),
				rest = Transform3D(Basis.IDENTITY, Vector3(-1.7699, 0.7847, -3.4621))},
			## Молот и шлем на верстаке.
			&"BenchHammer": {hand = &"RightHand", scene = "res://assets/props/smith/prop_smith_hammer.glb",
				fit = Transform3D(Vector3(0.0591, 0.5431, -0.0638), Vector3(0.0810, 0.0548, 0.5412), Vector3(0.5408, -0.0676, -0.0741), Vector3(-0.0094, -0.0069, -0.0637))},
			&"BenchHelmet": {scene = "res://assets/props/smith/prop_smith_helmet.glb",
				fit = Transform3D(Vector3(0.3431, 0.0000, 0.1386), Vector3(0.0000, 0.3700, 0.0000), Vector3(-0.1386, 0.0000, 0.3431), Vector3(-0.0052, -0.0042, 0.0113)),
				rest = Transform3D(Basis.IDENTITY, Vector3(1.3952, 1.1459, -5.8819))},
			## Меч лежит на станине точила, слева от камня.
			&"Sword": {hand = &"RightHand", rolls = true, scene = "res://assets/props/smith/prop_smith_sword.glb",
				fit = Transform3D(Vector3(-0.9403, -0.0959, -0.0959), Vector3(0.1347, -0.5790, -0.7410), Vector3(0.0164, -0.7471, 0.5866), Vector3(0.0714, 0.0127, 0.0147))},
		},
	},
	## Травница (docs/characters/npcs/herbalist.md): у стола с травами и на коленях за своей грядкой. Во дворе она всегда в фартуке.
	&"herbalist": {
		scene = "res://assets/characters/herbalist/herbalist.glb",
		height = 1.68,
		walk = &"Walk",
		pace = 1.15,
		## Дорожка перед столом.
		aisle = -0.95,
		shine = {"cloth": 0.12, "leather": 0.3, "skin": 0.3, "face": 0.3, "hair": 0.15},
		spots = [
			{at = Vector2(0.9, -1.45), yaw = 0.3, turn = 1.3, idle = &"Idle", talk = &"Idle_Talking", acts = [], times = [3, 5], rest = [4.0, 7.0]},
			## Срезает спелое — один раз, срезанное само не отрастает; потом только осматривает. still — подол лежит, как снято.
			## enter — опускается на колени и берёт серпик; встаёт — он же назад.
			## leave — встала и вытирает лицо рукавом: всегда после земли. wiped — на какой секунде лицо чистое (оно под рукавом).
			{at = Vector2(6.2, -2.35), side = Vector2(5.3, -2.35), yaw = 0.0, turn = 0.0, still = true, dirty = true, enter = &"garden_kneel", leave = &"garden_wipe", wiped = 1.2, idle = &"Garden_Idle", talk = &"Garden_Talking",
				acts = [&"garden_harvest", &"garden_inspect"], once = [&"garden_harvest"], times = [4, 6], rest = [0.0, 0.0],
				## Грядка той же ширины, что в съёмке: у неё и стоят руки.
				props = {"res://assets/props/village/prop_herbbed.glb": Transform3D(Vector3(0.62, 0.0, 0.0), Vector3(0.0, 0.8, 0.0), Vector3(0.0, 0.0, 0.42), Vector3(0.0, 0.0, 0.46)),
					"res://assets/characters/herbalist/clips/garden_plants.glb": Transform3D.IDENTITY}},
		],
		## Байки: «вот такой!» и «связали» (Npc.line_acts).
		tales = [&"tale_beast", &"tale_rope"],
		mixed = {&"Garden_Idle": [&"Idle", &"garden_inspect"], &"Garden_Talking": [&"Idle_Talking", &"garden_inspect"]},
		clips = "res://assets/characters/herbalist/clips/%s.glb",
		## lies — где вещь без дела: первый кадр этого клипа. Без дела серпик лежит на борту грядки.
		tools = {
			&"Sickle": {scene = "res://assets/characters/herbalist/clips/garden_tools.glb", lies = &"garden_kneel"},
			&"Herb": {scene = "res://assets/characters/herbalist/clips/garden_tools.glb", lies = &"garden_harvest"},
			&"BigLeaf": {scene = "res://assets/characters/herbalist/clips/garden_leaf.glb", lies = &"garden_inspect"},
		},
		dirt = "res://assets/characters/herbalist/herbalist_dirt.png",
	},
}
## Ключ формы модели: подол лежит на коленях, пока сидит (tools/characters/glassblower/add_seat_shape.py).
const SEAT_SHAPE := &"seat"
const RAG_SHADER := preload("res://world/common/rag.gdshader")
const RAG_SIDE := 15
## Кадры клипов video2rig.
const ACT_FPS := 24.0
const BLEND := 0.45
## Шаг, под который снят клип Walk (HeroModel.WALK_SPEED), и рост манекена.
const WALK_SPEED := 1.6
const WALK_HEIGHT := 1.83
const TURN := 4.0
## Кости, которые клип из `mixed` берёт у дела.
const SEATED: Array[StringName] = [&"Hips", &"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes"]
## С какой скоростью брошенное точило докручивается до педали внизу, рад/с.
const COAST := 5.0
## После разговора не уходит столько секунд.
const STAY := 8.0

enum State { HERE, RISING, LEAVING, HOME, RETURNING, SITTING }
## Инструмент места с клипом `take`: берёт — работает — кладёт (тот же клип назад).
enum Hands { EMPTY, TAKING, FULL, PUTTING }
## Кладёт быстрее, чем берёт; когда с ним заговорили — ещё быстрее.
const PUT_PACE := 1.15
const PUT_HURRY := 1.7

var look: Dictionary
var state := State.HERE
var anim: AnimationPlayer
## Дверь, за которой его дом, и то, что видно, только пока он дома (свет в окне). Пусто — никуда не уходит.
var door: Node3D
var home_light: Node3D

## Место, где он сейчас (или куда идёт): строка SPOTS.
var spot: Dictionary
## Занят делом: имя клипа; пусто — отдыхает или говорит.
var act := &""
var hands := Hands.EMPTY

var _spot_index := 0
## Прежнее место: с него он уходит, пока идёт на новое.
var _last_spot := {}
## Откуда встаёт.
var _rose := {}
var _acts_left := 0
var _next_act := 0
## Дела: клип → {body — кости, grips — имя предмета → движение, rag — кадры тряпки}.
var _acts := {}
## Предметы: имя → узел (у Npc, а не у модели: остаются на столе, когда он ушёл).
var _tools := {}
## Насколько предмет в руке: 0 — на столе, 1 — в руке.
var _held := {}
var _held_by := &""
var _skeleton: Skeleton3D
## Предметы на кости кисти (tools.hand).
var _in_hand: Array[StringName] = []
## Где предметы лежат без дела, в пространстве Npc.
var _rests := {}
## Место предмета в кисти сейчас и в миг смены клипа: проворот рукояти переходит плавно.
var _palm := {}
var _palm_was := {}
var _palm_mix := 1.0
## Положит инструмент — и уйдёт на следующее место.
var _moving_on := false
var _rag: MeshInstance3D
var _shapes: Array[MeshInstance3D] = []
## Подол на костях (SkirtSway и его пружина): на коленях не работает — лежит, как снято.
var _skirt: Array[SkeletonModifier3D] = []
## Дела, которые делаются один раз (spots.once), — сделанные.
var _done: Array[StringName] = []
## Кожа лица и слой земли на ней (look.dirt).
var _face: BaseMaterial3D
var _dirt: StandardMaterial3D
var _seat := 0.0
var _stone: Grindstone
var _path: Array[Vector3] = []
var _hold := 0.0
var _talk := 0.0
var _stay := 0.0
var _listener: Node3D


static func build(id: StringName) -> NpcModel:
	if not LOOKS.has(id) or not ResourceLoader.exists(LOOKS[id].scene):
		return null
	var model := NpcModel.new()
	model.name = &"Model"
	model.look = LOOKS[id]
	return model


## Дома ли житель в этот миг игрового времени: одинаково в любой комнате и после загрузки.
static func is_away(data: Dictionary, seconds: float) -> bool:
	return data.has("away") and seconds >= data.first and fposmod(seconds - data.first, data.every) < data.away


func _ready() -> void:
	var body: Node3D = (load(look.scene) as PackedScene).instantiate()
	body.scale = Vector3.ONE * look.height
	add_child(body)
	_skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	KeepVolume.attach(_skeleton)
	var sway := SkirtSway.attach(_skeleton)
	if sway:
		_skirt = [sway, _skeleton.get_node(^"SkirtSpring")]
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i) as BaseMaterial3D
			material.metallic_specular = look.shine.get(material.resource_name, 0.3)
			if material.resource_name == "face" and look.has("dirt"):
				_face = material
		if part.find_blend_shape_by_name(SEAT_SHAPE) >= 0:
			_shapes.append(part)
	anim = AnimationPlayer.new()
	body.add_child(anim)
	anim.add_animation_library(&"", _clips())
	anim.playback_default_blend_time = BLEND
	_lay_tools()
	_lay_props()
	_grip_hands()
	_take_spot(0)
	position = place(spot)
	rotation.y = spot.yaw
	_seat = 1.0 if spot.get("sits", false) else 0.0
	_rest()
	if door and is_away(look, GameState.play_seconds):
		_set_home(true)


## Точка места в пространстве Npc; высота пола — своя.
func place(where: Dictionary) -> Vector3:
	return Vector3(where.at.x, position.y, where.at.y)


## Свои копии нужных клипов: по кругу, не трогая общую библиотеку.
func _clips() -> AnimationLibrary:
	var all := HeroModel.clip_library()
	var own := AnimationLibrary.new()
	var names: Array = [look.walk]
	for where: Dictionary in look.spots:
		names.append_array([where.idle, where.talk])
		for clip: StringName in where.acts + ([where.take] if where.has("take") else []) + ([where.enter] if where.has("enter") else []) + ([where.leave] if where.has("leave") else []):
			_acts[clip] = _load_act(clip)
			if _acts[clip]:
				own.add_animation(clip, _acts[clip].body)
	for clip: StringName in look.get("tales", []):
		var tale := _load_act(clip)
		if tale:
			tale.body.loop_mode = Animation.LOOP_NONE
			own.add_animation(clip, tale.body)
	var once: Array = [look.sit, look.stand] if look.has("sit") else []
	for clip: StringName in names + once:
		if own.has_animation(clip):
			continue
		var mix: Array = look.get("mixed", {}).get(clip, [])
		var copy: Animation = all.get_animation(mix[0] if mix else clip).duplicate()
		if mix and _acts[mix[1]]:
			_take_legs(copy, _acts[mix[1]].body)
		copy.loop_mode = Animation.LOOP_NONE if clip in once else Animation.LOOP_LINEAR
		own.add_animation(clip, copy)
	return own


## Таз и ноги — неподвижно, как в первом кадре дела.
func _take_legs(clip: Animation, from: Animation) -> void:
	for t in range(clip.get_track_count() - 1, -1, -1):
		if clip.track_get_path(t).get_concatenated_subnames() in SEATED:
			clip.remove_track(t)
	for t in from.get_track_count():
		var bone := String(from.track_get_path(t).get_concatenated_subnames())
		if StringName(bone) not in SEATED and not bone.begins_with("Skirt"):
			continue
		var to := clip.add_track(from.track_get_type(t))
		clip.track_set_path(to, from.track_get_path(t))
		clip.track_insert_key(to, 0.0, from.track_get_key_value(t, 0))


## Клип дела: кости — плееру, предметы — отдельно. В файле у каждого узла свой клип, а чужие дорожки — неподвижные.
func _load_act(clip: StringName) -> Dictionary:
	return read_act(look.clips % clip)


static func read_act(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var scene := (load(path) as PackedScene).instantiate()
	var from := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var data := {body = Animation.new(), grips = {}, hold = {}, touch = {}, rag = null}
	for part_name in from.get_animation_list():
		var part := from.get_animation(part_name)
		var grip := part_name.ends_with("Grip")
		var into: Animation = Animation.new() if grip else data.body
		into.length = part.length
		for t in part.get_track_count():
			var owner_name := String(part.track_get_path(t))
			if owner_name == part_name if grip else not owner_name.ends_with("Grip"):
				part.copy_track(t, into)
		if grip:
			data.grips[StringName(part_name.trim_suffix("Grip"))] = into
	scene.free()
	var rag := path.replace(".glb", "_rag.res")
	if ResourceLoader.exists(rag):
		data.rag = load(rag)
	return data


## Предметы — на свои места; горелка — на стол; тряпка — пока спрятана.
func _lay_tools() -> void:
	for id: StringName in look.get("tools", {}):
		var tool: Dictionary = look.tools[id]
		var node := _whole(tool.scene, tool.fit) if tool.has("fit") else _part(tool.scene, "%sMesh" % id)
		if node:
			_rests[id] = _lies(tool.lies, id) if tool.has("lies") else tool.get("rest", Transform3D.IDENTITY)
			node.transform = _rests[id]
			_tools[id] = node
			_held[id] = 0.0
	if look.has("burner"):
		var main: Dictionary = look.spots[0]
		var at := Transform3D(Basis(Vector3.UP, main.yaw), place(main)) * (look.burner as Vector3)
		for part: String in ["BurnerLamp", "BurnerFlame"]:
			var node := _part("res://assets/props/glass_tools/prop_figure_tools.glb", part)
			if node:
				node.position = at
	var points := PackedVector3Array()
	var cells := PackedVector2Array()
	var index := PackedInt32Array()
	for i in RAG_SIDE:
		for j in RAG_SIDE:
			points.append(Vector3.ZERO)
			cells.append(Vector2(i, j) / (RAG_SIDE - 1.0))
			if i < RAG_SIDE - 1 and j < RAG_SIDE - 1:
				var k := i * RAG_SIDE + j
				index.append_array([k, k + 1, k + RAG_SIDE + 1, k, k + RAG_SIDE + 1, k + RAG_SIDE])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = points
	arrays[Mesh.ARRAY_TEX_UV2] = cells
	arrays[Mesh.ARRAY_INDEX] = index
	var cloth := ArrayMesh.new()
	cloth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	cloth.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.2, 2.0))
	_rag = MeshInstance3D.new()
	_rag.name = &"Rag"
	_rag.mesh = cloth
	_rag.visible = false
	var material := ShaderMaterial.new()
	material.shader = RAG_SHADER
	_rag.material_override = material
	add_child(_rag)


## Где вещь в первом кадре клипа — на том месте, где его играют.
func _lies(clip: StringName, id: StringName) -> Transform3D:
	for where: Dictionary in look.spots:
		if (clip in where.acts or clip == where.get("enter", &"")) and _acts[clip]:
			return Transform3D(Basis(Vector3.UP, where.yaw), place(where)) * _grip_at(_acts[clip].grips[id], id, 0.0)
	return Transform3D.IDENTITY


## Неподвижное на местах (spots.props): грядка и то, что в ней растёт; земля на лице — пока заготовка.
func _lay_props() -> void:
	for where: Dictionary in look.spots:
		for path: String in where.get("props", {}):
			var thing := (load(path) as PackedScene).instantiate() as Node3D
			thing.transform = Transform3D(Basis(Vector3.UP, where.yaw), place(where)) * (where.props[path] as Transform3D)
			get_parent().add_child.call_deferred(thing)
	if _face:
		_dirt = StandardMaterial3D.new()
		_dirt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dirt.albedo_texture = load(look.dirt)
		_dirt.roughness = 0.95
		_face.next_pass = null


## Предметы на кисти: в каждом клипе — где предмет в ладони, по кадрам; где лежит — первый кадр «берёт».
func _grip_hands() -> void:
	for id: StringName in _tools:
		if look.tools[id].has("hand"):
			_in_hand.append(id)
	for where: Dictionary in look.spots:
		for clip: StringName in where.acts:
			_hold_tracks(_acts[clip], true)
		if not where.has("take") or not _acts[where.take]:
			continue
		var take: Dictionary = _acts[where.take]
		_hold_tracks(take, false)
		var stands := Transform3D(Basis(Vector3.UP, where.yaw), place(where))
		for id: StringName in take.hold:
			# начало отсчёта предмета у клипов разное, хват — один: им кончается «берёт» и начинается дело
			var same: Transform3D = take.hold[id][-1].affine_inverse() * (_acts[where.acts[0]].hold[id][0] as Transform3D)
			for frame in take.hold[id].size():
				take.hold[id][frame] *= same
			_rests[id] = stands * _grip_at(take.grips[id], id, 0.0) * same
			take.touch[id] = _touch(take.grips[id], id)
	if not _in_hand.is_empty():
		_skeleton.skeleton_updated.connect(_hold_tools)


## Место предмета в кисти на каждом кадре клипа; в деле (firm) — одно на весь клип, кроме rolls: импорт костей неточен, и молот гулял в кулаке на сантиметр.
func _hold_tracks(data: Dictionary, firm: bool) -> void:
	if data.is_empty() or not data.hold.is_empty():
		return
	for id: StringName in data.grips:
		if id not in _in_hand:
			continue
		var bones := _bones_in_clip(data.body, look.tools[id].hand)
		data.hold[id] = []
		for frame in 1 if firm and not look.tools[id].get("rolls", false) else roundi(data.grips[id].length * ACT_FPS) + 1:
			data.hold[id].append(_hand_in_clip(data.body, bones, frame / ACT_FPS).affine_inverse() * _grip_at(data.grips[id], id, frame / ACT_FPS))


## До какой секунды клипа «берёт» предмет ещё лежит.
func _touch(clip: Animation, id: StringName) -> float:
	var lies := _grip_at(clip, id, 0.0)
	var at := 0.0
	while at < clip.length:
		var grip := _grip_at(clip, id, at + 1.0 / ACT_FPS)
		if grip.origin.distance_to(lies.origin) > 0.001 or grip.basis.get_rotation_quaternion().angle_to(lies.basis.get_rotation_quaternion()) > 0.01:
			break
		at += 1.0 / ACT_FPS
	return at


func _grip_at(clip: Animation, id: StringName, at: float) -> Transform3D:
	var path := NodePath("%sGrip" % id)
	var size := clip.find_track(path, Animation.TYPE_SCALE_3D)
	return Transform3D(Basis(clip.rotation_track_interpolate(clip.find_track(path, Animation.TYPE_ROTATION_3D), at)).scaled_local(
			clip.scale_track_interpolate(size, at) if size >= 0 else Vector3.ONE), clip.position_track_interpolate(clip.find_track(path, Animation.TYPE_POSITION_3D), at))


## Кости от кисти до корня и их дорожки в клипе: [кость, дорожка поворота, дорожка сдвига].
func _bones_in_clip(clip: Animation, hand: StringName) -> Array:
	var tracks := {}
	for t in clip.get_track_count():
		tracks["%s/%d" % [clip.track_get_path(t).get_concatenated_subnames(), clip.track_get_type(t)]] = t
	var bones := []
	var bone := _skeleton.find_bone(hand)
	while bone >= 0:
		var title := _skeleton.get_bone_name(bone)
		bones.append([bone, tracks.get("%s/%d" % [title, Animation.TYPE_ROTATION_3D], -1), tracks.get("%s/%d" % [title, Animation.TYPE_POSITION_3D], -1)])
		bone = _skeleton.get_bone_parent(bone)
	return bones


## Кисть в клипе в эту секунду, в пространстве модели.
func _hand_in_clip(clip: Animation, bones: Array, at: float) -> Transform3D:
	var pose := Transform3D.IDENTITY
	for row: Array in bones:
		var own := _skeleton.get_bone_rest(row[0])
		if row[1] >= 0:
			own.basis = Basis(clip.rotation_track_interpolate(row[1], at))
		if row[2] >= 0:
			own.origin = clip.position_track_interpolate(row[2], at) * _skeleton.motion_scale
		pose = own * pose
	return _of_model(pose)


## Поза кости → пространство модели, без масштаба роста.
func _of_model(pose: Transform3D) -> Transform3D:
	return (global_transform.affine_inverse() * _skeleton.global_transform * pose).orthonormalized()


## Предметы на кисти: ставятся, когда поза кадра готова, — кулак и рукоять не расходятся ни в ударе, ни на переходе клипов.
## До касания (и когда положил) предмет лежит на своём месте.
func _hold_tools() -> void:
	var data: Dictionary = _acts.get(act, {})
	var at := _act_time()
	for id: StringName in _in_hand:
		var places: Array = data.get("hold", {}).get(id, [])
		var held: bool = not places.is_empty() and at > data.touch.get(id, -1.0)
		_held[id] = 1.0 if held else 0.0
		if not held:
			_palm.erase(id)
			_tools[id].transform = _rests[id]
			continue
		var frame := clampf(at * ACT_FPS, 0.0, places.size() - 1.0)
		var place: Transform3D = places[floori(frame)].interpolate_with(places[ceili(frame)], frame - floorf(frame))
		if _palm_mix < 1.0 and _palm_was.has(id):
			place = (_palm_was[id] as Transform3D).interpolate_with(place, smoothstep(0.0, 1.0, _palm_mix))
		_palm[id] = place
		_tools[id].transform = transform * _of_model(_skeleton.get_bone_global_pose(_skeleton.find_bone(look.tools[id].hand))) * place


## Секунда клипа дела. Доигранный клип плеер уже отпустил — остаётся последний кадр.
func _act_time() -> float:
	if act == &"":
		return 0.0
	if state == State.RISING and act == _rose.get("enter", act):
		return _hold                           # клип идёт назад
	if anim.current_animation == act:
		return anim.current_animation_position
	return 0.0 if hands == Hands.PUTTING else _acts[act].body.length


## Деталь набора предметов — копия узла из файла, у Npc.
func _part(path: String, node_name: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene := (load(path) as PackedScene).instantiate()
	var node := scene.find_child(node_name, true, false) as Node3D
	if node:
		node.get_parent().remove_child(node)
		node.owner = null
		# Npc ещё собирает детей — предмет встаёт кадром позже.
		get_parent().add_child.call_deferred(node)
	scene.free()
	return node


## Готовая модель предмета целиком, сдвинутая так, чтобы начало узла было в точке хвата.
func _whole(path: String, fit: Transform3D) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var node := Node3D.new()
	var body := (load(path) as PackedScene).instantiate() as Node3D
	body.transform = fit
	node.add_child(body)
	get_parent().add_child.call_deferred(node)
	return node


func _exit_tree() -> void:
	for node: Node3D in _tools.values():
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()


## Говорит с героем столько секунд.
## tale — клип рассказа (look.tales): один раз, потом обычный разговор. У грядки, на коленях, не играется.
func talk(to: Node3D, seconds: float, tale := &"") -> void:
	if state != State.HERE:
		return
	_listener = to
	_talk = seconds
	_stay = seconds + STAY
	_moving_on = false
	if hands == Hands.EMPTY:
		act = &""
		anim.speed_scale = 1.0
		if anim.has_animation(tale) and not spot.get("still", false):
			anim.play(tale)
			anim.queue(spot.talk)
		else:
			anim.play(spot.talk)
	elif hands != Hands.PUTTING:
		_put_away(PUT_HURRY)                   # сперва кладёт инструмент


## Можно ли с ним поговорить: на месте и никуда не идёт.
func is_here() -> bool:
	return state == State.HERE


func _process(delta: float) -> void:
	match state:
		State.HERE:
			_stand(delta)
			if door and _stay <= 0.0 and is_away(look, GameState.play_seconds):
				if hands == Hands.EMPTY:
					_get_up()
				elif hands != Hands.PUTTING:
					_put_away(PUT_PACE)
		State.RISING:
			_hold -= delta
			if _hold <= 0.0 and _wipes():
				pass
			elif _hold <= 0.0:
				if door and is_away(look, GameState.play_seconds):
					_go(State.LEAVING, _way_home())
				else:
					_go(State.RETURNING, _way_to_spot())
		State.SITTING:
			rotation.y = lerp_angle(rotation.y, spot.yaw, 1.0 - exp(-2.0 * TURN * delta))
			_hold -= delta
			if _hold <= 0.0:
				state = State.HERE
				_rest()
				if spot.has("wakes"):
					get_tree().call_group(spot.wakes, &"stir")
		State.HOME:
			if not is_away(look, GameState.play_seconds):
				_set_home(false)
				var way := _way_home()
				way.reverse()
				position = way[0]
				way.append(place(spot))
				_swing_door()
				_go(State.RETURNING, way)
		_:
			_walk(delta)
	_carry(delta)


func _stand(delta: float) -> void:
	_stay = maxf(_stay - delta, 0.0)
	var yaw: float = spot.yaw
	if hands == Hands.TAKING or hands == Hands.PUTTING:
		_talk = maxf(_talk - delta, 0.0)
		_hold -= delta
		if _hold <= 0.0:
			_hands_done()
	elif _talk > 0.0:
		_talk -= delta
		if is_instance_valid(_listener):
			var to := _listener.global_position - global_position
			yaw += clampf(angle_difference(yaw, atan2(to.x, to.z)), -spot.turn, spot.turn)
		if _talk <= 0.0:
			_rest()
	else:
		_hold -= delta
		if _hold <= 0.0:
			_next()
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-TURN * delta))


## Берёт инструмент места.
func _take_up() -> void:
	hands = Hands.TAKING
	_start(spot.take)
	anim.play(spot.take)
	anim.seek(0.0)
	_hold = _acts[spot.take].body.length


## Кладёт: клип «берёт» назад — с конца или с того кадра, на котором прервали.
func _put_away(pace: float) -> void:
	var again := hands == Hands.TAKING
	var left := _act_time() if again else (_acts[spot.take].body as Animation).length
	hands = Hands.PUTTING
	if not again:
		_start(spot.take)
	anim.play(spot.take, -1.0, -pace, not again)
	_hold = left / pace


func _hands_done() -> void:
	if hands == Hands.TAKING:
		hands = Hands.FULL
		_next()
		return
	hands = Hands.EMPTY
	if _talk > 0.0:
		act = &""
		anim.play(spot.talk)
	elif _moving_on:
		_move_on()
	else:
		_rest()


func _start(clip: StringName) -> void:
	_palm_was = _palm.duplicate()
	_palm_mix = 0.0
	act = clip
	anim.speed_scale = 1.0


## Передышка между делами.
func _rest(least := 0.0) -> void:
	act = &""
	_hold = maxf(randf_range(spot.rest[0], spot.rest[1]), least)
	anim.speed_scale = 1.0
	if _hold > BLEND:
		anim.play(spot.idle)


## Следующее дело на этом месте; все сделаны — на следующее место.
func _next() -> void:
	if act != &"" and _acts_left > 0 and hands == Hands.EMPTY and randf() < 0.5:
		_rest()
		if _hold > BLEND:
			return
	if spot.acts.is_empty():
		_acts_left -= 1
		if _acts_left <= 0 and _stay <= 0.0 and look.spots.size() > 1:
			_move_on()
			return
		_rest()
		return
	while spot.acts[_next_act % spot.acts.size()] in _done:
		_next_act += 1
	var clip: StringName = spot.acts[_next_act % spot.acts.size()]
	if _acts_left <= 0 or not _acts[clip]:
		if _stay > 0.0:
			_acts_left = 1
			if hands == Hands.FULL:
				_next()                            # ждёт героя за делом, инструмент из рук не выпускает
				return
			_rest(1.0)
			return
		if look.spots.size() < 2 and _acts[clip]:
			_take_spot(0)                      # место одно — дела идут по кругу
			_next()
			return
		if look.spots.size() < 2:
			_rest(1.0)
			return
		_moving_on = hands == Hands.FULL
		if _moving_on:
			_put_away(PUT_PACE)
		else:
			_move_on()
		return
	if hands == Hands.EMPTY and spot.has("take") and _acts[spot.take]:
		_take_up()
		return
	_acts_left -= 1
	_next_act += 1
	if clip in spot.get("once", []):
		_done.append(clip)
	_start(clip)
	# дела начинаются и кончаются в одной позе (close_ends.py): подряд сходятся и без долгого перехода
	anim.play(clip)
	anim.seek(0.0)
	_hold = _acts[clip].body.length


func _move_on() -> void:
	_moving_on = false
	var was_sitting: bool = spot.get("sits", false)
	_take_spot(_spot_index + 1)
	_get_up(was_sitting, _last_spot)


func _take_spot(index: int) -> void:
	_last_spot = spot
	_spot_index = index % look.spots.size()
	spot = look.spots[_spot_index]
	_acts_left = randi_range(spot.times[0], spot.times[1])


## Точило крутится по клипу — вместе с ногой на педали; бросил — докручивается, пока педаль не внизу.
func _spin(delta: float) -> void:
	var clip: Animation = _acts.get(act, {}).get("grips", {}).get(&"Turn")
	if clip:
		_stone = get_tree().get_first_node_in_group(&"grindstone") as Grindstone
	if _stone == null:
		return
	_stone.blade = _tools.get(&"Sword") if clip else null
	if clip:
		_stone.turn = clip.position_track_interpolate(clip.find_track(^"TurnGrip", Animation.TYPE_POSITION_3D), _act_time()).x
	else:
		_stone.turn = move_toward(_stone.turn, ceilf(_stone.turn / TAU - 0.01) * TAU, COAST * delta)


## Предметы и тряпка: в деле — в руках по клипу, без дела — плавно на своё место; фартук — на коленях, пока сидит.
func _carry(delta: float) -> void:
	var sits: bool = state == State.HERE and spot.get("sits", false)
	if state == State.SITTING:
		sits = _hold < 0.7
	_seat = move_toward(_seat, 1.0 if sits else 0.0, delta / 0.5)
	for part in _shapes:
		part.set_blend_shape_value(part.find_blend_shape_by_name(SEAT_SHAPE), smoothstep(0.0, 1.0, _seat))
	_spin(delta)
	_ground(delta)
	_palm_mix = move_toward(_palm_mix, 1.0, delta / BLEND)
	if act != &"":
		_held_by = act
	var data: Dictionary = _acts.get(_held_by, {})
	if data.is_empty():
		return
	var at := _act_time()
	for id: StringName in _tools:
		if id in _in_hand:
			continue                           # ставит _hold_tools
		var clip: Animation = data.grips.get(id)
		var busy := clip != null and act != &""
		_held[id] = move_toward(_held[id], 1.0 if busy else 0.0, delta / BLEND)
		var node: Node3D = _tools[id]
		var rest: Transform3D = _rests[id]
		if clip == null and look.tools[id].get("lies", &"") in _done:
			node.visible = false            # срезано и убрано
			continue
		if clip == null or _held[id] <= 0.0:
			node.transform = rest
			continue
		node.transform = rest.interpolate_with(transform * _grip_at(clip, id, at), smoothstep(0.0, 1.0, _held[id]))
	var cloth := _rag.material_override as ShaderMaterial
	var open: float = _held.get(&"Flask", 0.0)
	_rag.visible = data.rag != null and open > 0.0
	if _rag.visible:
		cloth.set_shader_parameter("frames", data.rag)
		cloth.set_shader_parameter("frame", at * ACT_FPS)
		cloth.set_shader_parameter("grow", smoothstep(0.4, 1.0, open))


## На коленях у грядки: подол лежит, как снято; лицо в земле.
func _ground(delta: float) -> void:
	var loose := 0.0 if spot.get("still", false) and (state == State.HERE or state == State.SITTING) else 1.0
	var kneel: StringName = act if state == State.SITTING or state == State.RISING else &""
	if kneel != &"" and kneel in [spot.get("enter", &""), _last_spot.get("enter", &"")]:
		loose = skirt_loose(_act_time() / _acts[kneel].body.length)     # ложится и встаёт вместе с ней
	for part in _skirt:
		part.influence = move_toward(part.influence, loose, delta / BLEND)
	if _face and spot.get("dirty", false) and state == State.HERE:
		_face.next_pass = _dirt
	elif _face and state == State.RISING and act == _rose.get("leave", &"-") and _act_time() >= _rose.wiped:
		_face.next_pass = null


## Насколько подол ещё слушается ног, пока она опускается на колени (0…1 клипа).
static func skirt_loose(part: float) -> float:
	return 1.0 - smoothstep(0.3, 0.75, part)


func _kneels(where: Dictionary) -> bool:
	return where.has("enter") and not _acts.get(where.enter, {}).is_empty()


## Встаёт с табурета; кто стоял — идёт сразу.
func _get_up(sitting: bool = spot.get("sits", false), from := spot) -> void:
	state = State.RISING
	_rose = from
	if _kneels(from):
		_start(from.enter)
		anim.play_backwards(from.enter, BLEND)
		_hold = _acts[from.enter].body.length
		return
	act = &""
	_hold = _once(&"stand") if sitting else 0.0


## Поднялась — и вытирает лицо (spots.leave); только потом идёт.
func _wipes() -> bool:
	var clip: StringName = _rose.get("leave", &"")
	if act != _rose.get("enter", &"") or _acts.get(clip, {}).is_empty():
		return false
	_start(clip)
	anim.play(clip)
	_hold = _acts[clip].body.length
	return true


func _sit_down() -> void:
	state = State.SITTING
	if _kneels(spot):
		_start(spot.enter)
		anim.play(spot.enter)
		_hold = _acts[spot.enter].body.length
		return
	_hold = _once(&"sit") if spot.get("sits", false) else BLEND
	if not spot.get("sits", false):
		anim.speed_scale = 1.0
		anim.play(spot.idle)


## Сыграть клип один раз; сколько он длится.
func _once(which: StringName) -> float:
	if not look.has(which):
		return 0.0
	anim.speed_scale = 1.0
	anim.play(look[which])
	return anim.current_animation_length


func _go(next: State, way: Array[Vector3]) -> void:
	act = &""
	state = next
	_path = way
	anim.speed_scale = look.pace / (WALK_SPEED * look.height / WALK_HEIGHT)
	anim.play(look.walk)


func _walk(delta: float) -> void:
	var to := _path[0] - position
	to.y = 0.0
	var step: float = look.pace * delta
	if to.length() <= step:
		position = _path.pop_front()
		if state == State.LEAVING and _path.size() == 1:
			_swing_door()
		if _path.is_empty():
			if state == State.LEAVING:
				_set_home(true)
			else:
				_sit_down()
		return
	position += to.normalized() * step
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-2.0 * TURN * delta))


## От своего места на проход, по нему до двери, потом в неё. Дверь в торце прохода — останавливается за шаг до неё.
func _way_home() -> Array[Vector3]:
	var at: Vector3 = get_parent().to_local(door.global_position)
	var from := place(spot) if state == State.HOME else position
	var aisle: float = look.get("aisle", from.z)
	var turn := at.x
	if absf(at.z - aisle) < 0.5:
		turn += signf(from.x - at.x) * 1.2
	return [Vector3(from.x, from.y, aisle), Vector3(turn, from.y, aisle), Vector3(at.x, from.y, at.z)]


## С прежнего места на новое — тоже по проходу; у места со стороной захода (side) — через неё.
func _way_to_spot() -> Array[Vector3]:
	var to := place(spot)
	var aisle: float = look.get("aisle", to.z)
	var way: Array[Vector3] = []
	var out := position
	if _last_spot.has("side"):
		out = Vector3(_last_spot.side.x, position.y, _last_spot.side.y)
		way.append(out)
	way.append(Vector3(out.x, position.y, aisle))
	if spot.has("side"):
		var side := Vector3(spot.side.x, position.y, spot.side.y)
		way.append_array([Vector3(side.x, position.y, aisle), side])
	else:
		way.append(Vector3(to.x, position.y, aisle))
	way.append(to)
	return way


func _set_home(inside: bool) -> void:
	visible = not inside
	if inside:
		state = State.HOME
	if home_light:
		home_light.visible = inside


## Створка — первый ребёнок двери — открывается и сама закрывается.
func _swing_door() -> void:
	var leaf := door.get_child(0) as Node3D
	var move := create_tween()
	move.tween_property(leaf, "rotation:y", -1.7, 0.5).set_trans(Tween.TRANS_SINE)
	move.tween_interval(1.4)
	move.tween_property(leaf, "rotation:y", 0.0, 0.6).set_trans(Tween.TRANS_SINE)
