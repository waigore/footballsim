class_name TestScratch
extends RefCounted

const LIVE := "_live.txt"
const STALE_SECONDS := 3600

static var _claimed: Dictionary = {}

static var save_dir: String = "":
	set(value):
		save_dir = value
		LeagueSave.dir = value if value != "" else LeagueSave.DEFAULT_DIR

static var stray_save: LeagueSave:
	get:
		return LeagueSave.new()


static func cache_dir() -> String:
	return "user://_pristine_cache_%d" % OS.get_process_id()


static func cached(stem: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_cache_file(stem))


static func keep(stem: String, bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(cache_dir())
	var out := FileAccess.open(_cache_file(stem), FileAccess.WRITE)
	if out == null:
		return
	out.store_buffer(bytes)
	out.close()


static func _cache_file(stem: String) -> String:
	return cache_dir().path_join(stem + ".sqlite")


static func dir(name: String) -> String:
	var folder := _claim(name)
	DirAccess.make_dir_recursive_absolute(folder)
	_touch(folder.path_join(LIVE))
	return folder


static func new_dir(name: String) -> String:
	var folder := "user://%s_%d" % [name, OS.get_process_id()]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	DirAccess.make_dir_recursive_absolute(folder)
	_touch(folder.path_join(LIVE))
	return folder


static func file(name: String) -> String:
	var ext := name.get_extension()
	if ext == "":
		return dir(name)
	return "user://%s_%d.%s" % [name.trim_suffix("." + ext), OS.get_process_id(), ext]


static func clear(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	for name in DirAccess.get_files_at(folder):
		if name == LIVE:
			continue
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
	_touch(folder.path_join(LIVE))


static func release(folder: String) -> void:
	_drop(folder)


static func _claim(stem: String) -> String:
	if not _claimed.has(stem):
		_claimed[stem] = true
		_sweep()
	return "user://%s_%d" % [stem, OS.get_process_id()]


static func _sweep() -> void:
	var now := int(Time.get_unix_time_from_system())
	for name in DirAccess.get_directories_at("user://"):
		_reap("user://" + name, now)
	_stale_cache(now)
	TestSharedCache.prune(now)


static func _stale_cache(now: int) -> void:
	for name in DirAccess.get_directories_at("user://"):
		if not name.begins_with("_pristine_cache_"):
			continue
		if name == cache_dir().get_file():
			continue
		var path := "user://" + name
		if not _stale(path, now):
			continue
		_drop(path)


static func _reap(path: String, now: int) -> void:
	var entry := path.get_file()
	var cut := entry.rfind("_")
	if cut <= 0 or not entry.substr(cut + 1).is_valid_int():
		return
	if int(entry.substr(cut + 1)) == OS.get_process_id():
		return
	if not _stale(path, now):
		return
	_drop(path)


static func _stale(path: String, now: int) -> bool:
	var stamp := FileAccess.get_file_as_string(path.path_join(LIVE)).strip_edges()
	if stamp.is_valid_int():
		return now - int(stamp) >= STALE_SECONDS
	var seen := FileAccess.get_modified_time(path)
	return seen <= 0 or now - seen >= STALE_SECONDS


static func _drop(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	var trash := absolute.get_base_dir().path_join(
		"_trash_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.rename_absolute(absolute, trash) != OK:
		return
	_remove_tree(trash)


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
		return
	for name in dir.get_directories():
		_remove_tree(absolute.path_join(name))
	for name in dir.get_files():
		DirAccess.remove_absolute(absolute.path_join(name))
	dir = null
	DirAccess.remove_absolute(absolute)


static func _touch(path: String) -> void:
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out != null:
		out.store_string(str(int(Time.get_unix_time_from_system())))
		out.close()
