class_name SaveStore
extends RefCounted
## Надёжная запись и чтение сохранения (§8.9): что бы ни случилось с файлом, прогресс не
## пропадает молча. Про саму игру ничего не знает — что писать, решает GameState.
##
## - Запись атомарна: сначала <файл>.tmp, проверка, что он читается, и только потом замена.
##   Прежнее годное сохранение перед заменой остаётся рядом как <файл>.bak.
## - Конверт с контрольной суммой: оборванная запись и правка руками видны при чтении.
## - Чтение: основной файл; не читается — он откладывается как <имя>_corrupt_<время>.sav
##   (новая игра его не затрёт), берётся .bak.
## - Версии: migrate(data, from) переводит данные на версию выше; перед переводом — копия
##   <имя>_backup_v<N>_<время>.sav. Сохранение из более новой версии не трогается.
## - Старый формат (до конверта, версия 1) читается как есть.

enum Status {
	NONE,      ## сохранения нет
	OK,        ## прочитано
	RESTORED,  ## основной файл испорчен и отложен, прочитана прежняя копия
	FAILED,    ## есть, но не читается (note — почему)
}

const FORMAT := 2
const KEEP_BACKUPS := 3
const KEEP_CORRUPT := 5


static func exists(path: String) -> bool:
	return FileAccess.file_exists(path)


## Записать data как сохранение версии version. false — не удалось, прежний файл цел.
static func write(path: String, data: Dictionary, version: int) -> bool:
	var body := var_to_str(data)
	var envelope := {"format": FORMAT, "version": version, "at": Time.get_datetime_string_from_system(),
		"sum": body.sha256_text(), "data": body}
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("Не удалось сохранить игру: %s" % tmp)
		return false
	file.store_string(var_to_str(envelope))
	file.close()
	# Диск кончился или запись оборвалась — заменять годный файл нечем.
	if not _open(FileAccess.get_file_as_string(tmp)).ok:
		push_warning("Сохранение не записалось целиком: %s" % tmp)
		DirAccess.remove_absolute(tmp)
		return false
	# Копия — только с годного файла: испорченный не должен затереть прежнюю годную копию.
	if exists(path) and _open(FileAccess.get_file_as_string(path)).ok:
		DirAccess.copy_absolute(path, path + ".bak")
	if DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(path)
		if DirAccess.rename_absolute(tmp, path) != OK:
			push_warning("Не удалось заменить сохранение: %s" % path)
			return false
	return true


## Прочитать сохранение и довести до версии version. Возвращает
## {status: Status, data: Dictionary, note: String, at: String}; data пуст, если читать нечего; at — когда записано.
## set_aside = false — только посмотреть: файлы не трогаются (испорченные не откладываются).
static func read(path: String, version: int, migrate := Callable(), set_aside := true) -> Dictionary:
	var result := {"status": Status.NONE, "data": {}, "note": "", "at": ""}
	var broken := false
	for source: String in [path, path + ".bak"]:
		if not exists(source):
			continue
		# Копия без основного файла — сохранение удалено нарочно: копию не поднимаем.
		if source != path and not broken:
			break
		var opened := _open(FileAccess.get_file_as_string(source))
		if not opened.ok:
			broken = true
			result.status = Status.FAILED
			result.note = "Сохранение повреждено и отложено." if set_aside else "Сохранение повреждено."
			if set_aside:
				_set_aside(path, source)
			continue
		result.at = opened.at if opened.at != "" else _local_time(FileAccess.get_modified_time(source))
		var from: int = opened.version
		if from > version:
			result.status = Status.FAILED
			result.note = "Сохранение сделано более новой версией игры."
			return result
		var data: Dictionary = opened.data
		if from < version:
			if not migrate.is_valid():
				result.status = Status.FAILED
				result.note = "Сохранение старой версии не читается."
				return result
			if set_aside:
				backup(source, "v%d" % from, path)
			for step in range(from, version):
				data = migrate.call(data, step)
		# Прежняя копия становится основным файлом: следующее чтение найдёт её уже без подсказок.
		if broken and set_aside:
			DirAccess.copy_absolute(source, path)
		result.status = Status.RESTORED if broken else Status.OK
		result.note = "Сохранение было повреждено — восстановлено из прежней копии." if broken else ""
		result.data = data
		return result
	return result


## Копия сохранения рядом с ним: <имя>_backup_<reason>_<время>.sav; хранятся KEEP_BACKUPS последних.
## base — чьё это сохранение (копию .bak кладём под именем основного файла). Возвращает путь копии.
static func backup(source: String, reason: String, base := "") -> String:
	if not exists(source):
		return ""
	var stem := (base if base != "" else source).get_basename()
	var to := "%s_backup_%s_%s.sav" % [stem, reason, _stamp()]
	if DirAccess.copy_absolute(source, to) != OK:
		push_warning("Не удалось сделать копию сохранения: %s" % to)
		return ""
	_prune(stem + "_backup_", KEEP_BACKUPS)
	return to


## Все файлы сохранения path: основной, копия, временный. Для «удалить сохранение» и тестов.
static func remove(path: String) -> void:
	for file: String in [path, path + ".bak", path + ".tmp"]:
		if exists(file):
			DirAccess.remove_absolute(file)


## Файлы, начинающиеся с prefix (полный путь), от старых к новым.
static func files(prefix: String) -> Array[String]:
	var found: Array[String] = []
	var dir := prefix.get_base_dir()
	var start := prefix.get_file()
	for file in DirAccess.get_files_at(dir):
		if file.begins_with(start):
			found.append(dir.path_join(file))
	found.sort()
	return found


## Разобрать текст файла: {ok, version, data, at}. Понимает конверт и старый формат без него.
static func _open(text: String) -> Dictionary:
	var bad := {"ok": false, "version": 0, "data": {}, "at": ""}
	if text.strip_edges() == "":
		return bad
	var parsed: Variant = str_to_var(text)
	if not parsed is Dictionary:
		return bad
	if not parsed.has("format"):
		# До конверта: версия лежала прямо в данных.
		if not parsed.has("version") or not parsed.has("extra"):
			return bad
		return {"ok": true, "version": int(parsed["version"]), "data": parsed, "at": ""}
	var body: Variant = parsed.get("data")
	if not body is String or (body as String).sha256_text() != parsed.get("sum"):
		return bad
	var data: Variant = str_to_var(body)
	if not data is Dictionary:
		return bad
	return {"ok": true, "version": int(parsed.get("version", 0)), "data": data, "at": str(parsed.get("at", ""))}


static func _set_aside(path: String, source: String) -> void:
	var stem := path.get_basename()
	var to := "%s_corrupt_%s%s.sav" % [stem, _stamp(), "_bak" if source != path else ""]
	if DirAccess.rename_absolute(source, to) != OK:
		push_warning("Не удалось отложить испорченное сохранение: %s" % source)
		return
	push_warning("Сохранение не читается, отложено: %s" % to)
	_prune(stem + "_corrupt_", KEEP_CORRUPT)


static func _prune(prefix: String, keep: int) -> void:
	var found := files(prefix)
	# По времени, а не по имени: в имени раньше стоит причина, и копия «deleted» всегда казалась бы самой старой.
	found.sort_custom(func(a: String, b: String) -> bool: return _stamp_of(a) < _stamp_of(b))
	while found.size() > keep:
		DirAccess.remove_absolute(found.pop_front())


## Время из имени копии: «…_2026-12-27_02-39-36_933.sav» → «2026-12-27_02-39-36_933.sav».
static func _stamp_of(file: String) -> String:
	var found := RegEx.create_from_string("\\d{4}-\\d\\d-\\d\\d_.*$").search(file.get_file())
	return found.get_string() if found else ""


## Время файла по местным часам — как в конверте.
static func _local_time(unix: int) -> String:
	return Time.get_datetime_string_from_unix_time(unix + int(Time.get_time_zone_from_system()["bias"]) * 60)


## Время для имени файла; с миллисекундами — две копии подряд не затирают друг друга.
static func _stamp() -> String:
	return "%s_%03d" % [Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_"),
		Time.get_ticks_msec() % 1000]
