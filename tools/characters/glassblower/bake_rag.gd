extends SceneTree
## Кадры тряпки (bake_rag.py) -> текстура для шейдера world/common/rag.gdshader.
## <godot> --headless --path . -s tools/characters/glassblower/bake_rag.gd -- <кадры.bin> <res://….res>


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var raw := FileAccess.get_file_as_bytes(args[0])
	var image := Image.create_from_data(raw.decode_s32(0), raw.decode_s32(4), false, Image.FORMAT_RGBAH, raw.slice(8))
	print("RAG ", args[1], " ", image.get_size(), " ", error_string(ResourceSaver.save(ImageTexture.create_from_image(image), args[1], ResourceSaver.FLAG_COMPRESS)))
	quit()
