class_name TestSharedCache
extends RefCounted


const ROOT := "user://_pristine_cache"
const STALE_SECONDS := 3600
const SOURCE_ROOTS := ["res://scripts", "res://data", "res://autoload",
		"res://tools/market_sim", "res://tests/support"]

static var _stamp := ""


static func cached(stem: String) -> PackedByteArray:
	var path := _file(stem)
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var bytes := FileAccess.get_file_as_bytes(path)
	if not _is_save(bytes):
		return PackedByteArray()
	return bytes


static func keep(stem: String, bytes: PackedByteArray) -> void:
	if not _is_save(bytes):
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	var path := _file(stem)
	if FileAccess.file_exists(path):
		return
	var tmp := "%s.%d.tmp" % [path, OS.get_process_id()]
	var out := FileAccess.open(tmp, FileAccess.WRITE)
	if out == null:
		return
	out.store_buffer(bytes)
	out.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),
			ProjectSettings.globalize_path(path)) != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))


static func cached_text(stem: String) -> String:
	var path := _text_file(stem)
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


static func keep_text(stem: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	var path := _text_file(stem)
	if FileAccess.file_exists(path):
		return
	var tmp := "%s.%d.tmp" % [path, OS.get_process_id()]
	var out := FileAccess.open(tmp, FileAccess.WRITE)
	if out == null:
		return
	out.store_string(text)
	out.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),
			ProjectSettings.globalize_path(path)) != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))


static func prune(now: int) -> void:
	var dir := DirAccess.open(ROOT)
	if dir == null:
		return
	for name in dir.get_files():
		var path := ROOT.path_join(name)
		var modified := FileAccess.get_modified_time(ProjectSettings.globalize_path(path))
		if modified <= 0 or now - modified >= STALE_SECONDS:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _file(stem: String) -> String:
	return ROOT.path_join("%s_%s.sqlite" % [stem, _stamp_value()])


static func _text_file(stem: String) -> String:
	return ROOT.path_join("%s_%s.txt" % [stem, _stamp_value()])


static func _stamp_value() -> String:
	if _stamp != "":
		return _stamp
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var paths: Array = []
	for root in SOURCE_ROOTS:
		_collect(root, paths)
	paths.sort()
	for path in paths:
		var modified := FileAccess.get_modified_time(ProjectSettings.globalize_path(path))
		ctx.update(("%s:%d\n" % [path, modified]).to_utf8_buffer())
	_stamp = ctx.finish().hex_encode().substr(0, 16)
	return _stamp


static func _collect(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for name in dir.get_files():
		if name.ends_with(".uid"):
			continue
		out.append(dir_path.path_join(name))
	for name in dir.get_directories():
		if name.begins_with("."):
			continue
		_collect(dir_path.path_join(name), out)


static func _is_save(bytes: PackedByteArray) -> bool:
	return bytes.size() > 100 and bytes.slice(0, 15).get_string_from_ascii() == "SQLite format 3"
