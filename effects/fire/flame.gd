class_name Flame
extends MeshInstance3D
## Пламя (§6.2): квад с живым огнём из листа кадров (flame.gdshader; лист — tools/fx/fire_sheet.py). Из него
## собраны костры (FireSpot), огненная лужа склянки, наконечник огненной стрелы, огонь духа на молоте Кузнеца
## и на костяных руках. Цвета — палитрой (PALETTES), у каждого пламени своё место в петле.

const SHADER := preload("res://effects/fire/flame.gdshader")
## Палитра: [ядро, пламя, кончики].
const PALETTES := {
	&"fire": [Color(1.0, 0.84, 0.5), Color(1.0, 0.42, 0.08), Color(0.55, 0.07, 0.015)],
	&"spirit": [Color(0.72, 0.5, 1.0), Color(0.4, 0.12, 0.95), Color(0.13, 0.02, 0.36)],
}
## Листы кадров — разный огонь, чтобы пожар не повторялся: файл, сетка кадров и запасной лист.
## bed — костёр, torch — узкий язык, creep — низкая полоса по земле, roar — пожар стеной, hearth — тихий костерок.
## Три последних сняты MiniMax H3 и лежат только локально (docs/LICENSES.md): без файла горит запасной.
const SHEETS := {
	&"bed": ["res://effects/fire/sheets/bed.webp", Vector2(8, 8), &"bed"],
	&"torch": ["res://effects/fire/sheets/torch.webp", Vector2(8, 8), &"torch"],
	&"creep": ["res://effects/fire/sheets/local/creep.webp", Vector2(4, 16), &"bed"],
	&"roar": ["res://effects/fire/sheets/local/roar.webp", Vector2(8, 8), &"bed"],
	&"hearth": ["res://effects/fire/sheets/local/hearth.webp", Vector2(8, 8), &"torch"],
}
## Насколько верхушка отстаёт от движения очага, с; дальше PULL_MAX высот не вытягивается.
const DRAG := 0.12
const PULL_MAX := 0.7

static var _materials := {}

## Угасание: 1 — горит в полную силу, 0 — погас.
var fade := 1.0:
	set(value):
		fade = value
		set_instance_shader_parameter(&"fade", value)

## Очаг на весу и в движении (рука духа, молот, факел, стрела): верхушка отстаёт и тянется следом, низ растворяется.
var trails := false:
	set(value):
		trails = value
		set_process(value)
		set_instance_shader_parameter(&"hang", 1.0 if value else 0.0)

var _pull := Vector3.ZERO
var _last := Vector3.INF


func _init() -> void:
	set_process(false)


## Общий материал палитры: им же красят частицы-языки (Кузнец).
static func material(palette: StringName = &"fire", kind: StringName = &"torch") -> ShaderMaterial:
	var key := StringName("%s_%s" % [palette, kind])
	if not _materials.has(key):
		var colors: Array = PALETTES[palette]
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		var sheet: Array = SHEETS[kind]
		if not ResourceLoader.exists(sheet[0]):
			sheet = SHEETS[sheet[2]]
		mat.set_shader_parameter(&"sheet", load(sheet[0]))
		mat.set_shader_parameter(&"grid", sheet[1])
		mat.set_shader_parameter(&"core_color", colors[0])
		mat.set_shader_parameter(&"flame_color", colors[1])
		mat.set_shader_parameter(&"tip_color", colors[2])
		_materials[key] = mat
	return _materials[key]


## Язык пламени размером size (ширина × высота); основание — в точке узла, растёт вверх.
## surface — поверхность под огнём (flame.gdshader, `surface`): нули — ровная земля, плоский низ; на скате
## крыши — (сдвиг конька по x от центра, высота конька над низом квада, наклон dy/dx).
## kind — какой огонь (SHEETS); пусто — по пропорциям: широкий костёр или узкий язык.
static func make(size: Vector2, palette: StringName = &"fire", surface := Vector3.ZERO, kind: StringName = &"") -> Flame:
	var flame := Flame.new()
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = Vector3(0.0, size.y * 0.5, 0.0)
	flame.mesh = quad
	if kind == &"":
		kind = &"bed" if size.x > size.y else &"torch"
	flame.material_override = material(palette, kind)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.set_instance_shader_parameter(&"seed", randf() * 10.0)
	flame.set_instance_shader_parameter(&"dim", size)
	flame.set_instance_shader_parameter(&"surface", surface)
	return flame


func _process(delta: float) -> void:
	var at := global_position
	if _last != Vector3.INF and delta > 0.0:
		var height: float = (mesh as QuadMesh).size.y * global_basis.get_scale().y
		var want := ((_last - at) / delta * DRAG).limit_length(height * PULL_MAX)
		_pull = _pull.lerp(want, 1.0 - exp(-14.0 * delta))
		set_instance_shader_parameter(&"pull", _pull)
	_last = at
