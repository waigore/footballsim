class_name E2EScratch
extends RefCounted

## Shared per-PID scratch isolation for headless E2E runners (#3168).
##   var scratch := E2EScratch.new()
##   scratch.setup("all-leagues")
##   ...
##   scratch.cleanup()
##
## Every checkout shares one Godot user:// directory, so fixed folder names let
## concurrent runs delete each other's saves. setup() creates private per-PID
## folders, points the save, cache and custom-content static dirs at them and
## resets the shared database and repository. cleanup() runs on both pass and
## fail paths: it closes the save, resets caches, restores every static dir to
## its DEFAULT_DIR / CACHE_DIR and removes everything the run wrote.

const PREFIX := "e2e_"

var leg := ""
var save_dir := ""
var cache_dir := ""
var club_dir := ""
var comp_dir := ""
var prefs_path := ""
var dirs: Array[String] = []
var active := false

func setup(name: String, bind_custom_clubs := true, bind_custom_comps := true) -> void:
	leg = name
	var pid := OS.get_process_id()
	save_dir = _make("user://%s%s_saves_%d" % [PREFIX, name, pid])
	cache_dir = _make("user://%s%s_cache_%d" % [PREFIX, name, pid])
	prefs_path = "user://%s%s_prefs_%d.cfg" % [PREFIX, name, pid]
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	if bind_custom_clubs:
		club_dir = _make("user://%s%s_clubs_%d" % [PREFIX, name, pid])
		CustomClubStore.dir = club_dir
	if bind_custom_comps:
		comp_dir = _make("user://%s%s_comps_%d" % [PREFIX, name, pid])
		CustomCompetitionStore.dir = comp_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	active = true

## Extra save folder under the same private per-PID root (for runners that keep
## one save per viewport or scenario).
func new_save_dir(suffix: String) -> String:
	var pid := OS.get_process_id()
	return _make("user://%s%s_saves_%d_%s" % [PREFIX, leg, pid, suffix])


func new_cache_dir(suffix: String) -> String:
	var pid := OS.get_process_id()
	return _make("user://%s%s_cache_%d_%s" % [PREFIX, leg, pid, suffix])


func cleanup() -> void:
	LeagueSave.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	if not club_dir.is_empty():
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	if not comp_dir.is_empty():
		CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	for folder in dirs.duplicate():
		_remove_tree(folder)
	dirs.clear()
	if not prefs_path.is_empty() and FileAccess.file_exists(prefs_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs_path))
	active = false

func _make(folder: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	if not dirs.has(folder):
		dirs.append(folder)
	return folder

func _remove_tree(folder: String) -> void:
	var path := ProjectSettings.globalize_path(folder)
	if not DirAccess.dir_exists_absolute(folder):
		return
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full := path.path_join(entry)
			if dir.current_is_dir():
				_remove_tree(folder.path_join(entry))
			else:
				DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)
	if dirs.has(folder):
		dirs.erase(folder)
