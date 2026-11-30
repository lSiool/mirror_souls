extends SceneTree
## Сравнение позы покоя скелетов героя (hero.glb) и манекена UAL: направления костей рук и ног в мировых осях.
##   "/c/Program Files/Godot/Godot.exe" --headless --path . -s res://tools/characters/hero/rest_check.gd

const MODELS := ["res://assets/characters/hero/hero.glb", "res://assets/characters/mannequin/ual1.glb"]
const CHAINS := [["LeftUpperArm", "LeftLowerArm"], ["LeftLowerArm", "LeftHand"], ["LeftHand", "LeftMiddleProximal"],
		["LeftUpperLeg", "LeftLowerLeg"], ["Hips", "Spine"]]


func _initialize() -> void:
	for path in MODELS:
		var scene := (load(path) as PackedScene).instantiate()
		var sk := scene.find_child("GeneralSkeleton", true, false) as Skeleton3D
		print(path.get_file())
		for c in CHAINS:
			var a := sk.get_bone_global_rest(sk.find_bone(c[0]))
			var b := sk.get_bone_global_rest(sk.find_bone(c[1]))
			var d := (b.origin - a.origin).normalized()
			print("  %-14s → %-18s dir (%.2f, %.2f, %.2f)  bone Y-axis (%.2f, %.2f, %.2f)" % [c[0], c[1], d.x, d.y, d.z, a.basis.y.x, a.basis.y.y, a.basis.y.z])
		scene.free()
	quit()
