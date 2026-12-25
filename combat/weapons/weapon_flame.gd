class_name WeaponFlame
extends Node3D
## Огонь на конце оружия (факел-дубина, 2026-11-29): язык пламени (Flame) и тёплый свет с дрожью, как у фонаря.
## Ставится на видимую копию оружия в руке модели (PlayerArms._sync_hand). Только у живого героя: в группе
## open_flame (рудничный газ Firedamp загорается сам) и со светом; у копий (отзвук, отражение, экран
## снаряжения) свет выключен и в группу не входит. Свечи (WallCandle) зажигает только фонарь (решение 2026-11-18).
## _init без аргументов: узел копируется duplicate() вместе с оружием.

const COLOR := Color(1.0, 0.6, 0.26)
const FLICKER := 0.15

var light: OmniLight3D
var _energy := 2.2
var _t := 0.0


static func make(weapon: WeaponData) -> WeaponFlame:
	var flame := WeaponFlame.new()
	flame._energy = weapon.flame_energy
	flame.light.light_energy = weapon.flame_energy
	flame.light.omni_range = weapon.flame_range
	return flame


func _init() -> void:
	name = &"WeaponFlame"
	var fire := Flame.make(Vector2(0.24, 0.42))
	fire.position = Vector3(0.0, 0.05, 0.0)
	fire.trails = true
	add_child(fire)
	light = OmniLight3D.new()
	light.light_color = COLOR
	light.light_energy = _energy
	light.omni_range = 7.0
	light.omni_attenuation = 1.3
	light.position = Vector3(0.0, 0.15, 0.2)
	add_child(light)


func _enter_tree() -> void:
	var live := _live()
	light.visible = live
	if live:
		add_to_group(&"open_flame")
	elif is_in_group(&"open_flame"):
		remove_from_group(&"open_flame")


## Огонь у живого героя: среди предков — Player.
func _live() -> bool:
	var node := get_parent()
	while node:
		if node is Player:
			return true
		node = node.get_parent()
	return false


func _process(delta: float) -> void:
	# Пламя всегда вверх, как бы ни шёл взмах.
	global_basis = Basis.IDENTITY.scaled(global_basis.get_scale())
	if light.visible:
		_t += delta
		light.light_energy = _energy * (1.0 + FLICKER * sin(_t * 23.0) * sin(_t * 7.3))
