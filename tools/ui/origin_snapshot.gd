extends Node
## Снимок экрана выбора героя (OriginSelect, §1.3): обе карточки, фигуры в стойке.
## Нужен рендер — запускать без --headless:
## "/c/Program Files/Godot/Godot.exe" --path . res://tools/ui/origin_snapshot.tscn
## Картинка — user://ui_snapshots/origin_select.png (и _spin.png — через секунду, фигура повернулась).

const OUT := "user://ui_snapshots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var select := OriginSelect.new()
	select.allow_back = true
	add_child(select)
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/origin_select.png" % OUT)
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/origin_select_spin.png" % OUT)
	get_tree().quit()
