class_name DebugIncidentStore
extends RefCounted


const ROOT := "user://debug/incidents"
const ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const PREFIX := "DBG-"
const KEY_LEN := 5
const FRAMES := ["crop", "full"]
const PREVIEW := 60

var root := ROOT
var incidents := {}
var images := {}
var traces := {}
var rng := RandomNumberGenerator.new()


func _init(dir: String = ROOT) -> void:
	root = dir
	rng.randomize()


static func valid_key(key: String) -> bool:
	if not key.begins_with(PREFIX) or key.length() != PREFIX.length() + KEY_LEN:
		return false
	for ch in key.substr(PREFIX.length()):
		if not ALPHABET.contains(ch):
			return false
	return true


func dir_of(key: String) -> String:
	return root.path_join(key)


func new_key() -> String:
	while true:
		var key := PREFIX
		for i in range(KEY_LEN):
			key += ALPHABET[rng.randi_range(0, ALPHABET.length() - 1)]
		if not incidents.has(key) and not DirAccess.dir_exists_absolute(dir_of(key)):
			return key
	return ""


func add(incident: Dictionary, full: Image, crop: Image, trace: Dictionary = {}) -> String:
	var key := new_key()
	incident["key"] = key
	incident["files"] = {"crop": "crop.png" if crop != null else "",
		"full": "full.png" if full != null else "",
		"match_trace": "match_trace.json" if not trace.is_empty() else ""}
	incidents[key] = incident
	images[key] = {"crop": crop, "full": full}
	if not trace.is_empty():
		traces[key] = trace
	return key


func persist(key: String) -> bool:
	if not incidents.has(key):
		return false
	var dir := dir_of(key)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_write_json(dir.path_join("incident.json"), incidents[key])
	for frame in FRAMES:
		var img: Image = images[key].get(frame)
		if img != null:
			FrameGrab.save_png(img, dir.path_join("%s.png" % frame))
	if traces.has(key):
		_write_json(dir.path_join("match_trace.json"), traces[key])
	return true


func get_incident(key: String) -> Dictionary:
	if incidents.has(key):
		return incidents[key]
	return _read_json(key, "incident.json")


func trace_of(key: String) -> Dictionary:
	if traces.has(key):
		return traces[key]
	return _read_json(key, "match_trace.json")


func png(key: String, frame: String = "crop") -> PackedByteArray:
	if not FRAMES.has(frame) or not valid_key(key):
		return PackedByteArray()
	if images.has(key):
		var img: Image = images[key].get(frame)
		return img.save_png_to_buffer() if img != null else PackedByteArray()
	var path := dir_of(key).path_join("%s.png" % frame)
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func keys() -> Array:
	var out: Array = incidents.keys()
	for key in DirAccess.get_directories_at(root) if DirAccess.dir_exists_absolute(root) else []:
		if valid_key(key) and not out.has(key):
			out.append(key)
	return out


func list() -> Array:
	var out: Array = []
	for key in keys():
		var incident := get_incident(key)
		if incident.is_empty():
			continue
		var files: Dictionary = incident.get("files", {})
		out.append({"key": key, "tag": str(incident.get("tag", "")),
			"created_at": str(incident.get("created_at", "")),
			"screen": str(incident.get("screen", "")),
			"has_match_trace": str(files.get("match_trace", "")) != "",
			"comment_preview": str(incident.get("comment", "")).left(PREVIEW)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["created_at"]) < str(b["created_at"]))
	return out


func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "  "))


func _read_json(key: String, file_name: String) -> Dictionary:
	var path := dir_of(key).path_join(file_name)
	if not valid_key(key) or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
