extends GdToolsTest

const CATALOGUE := "res://tools/shots/catalogue.json"
const SHOT_NAMES := "res://tools/shots/shot_names.json"
const SCENARIO_DIR := "res://tools/shots/scenarios"


func _json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	assert_ne(text, "", "missing fixture %s" % path)
	var data = JSON.parse_string(text)
	assert_true(data is Dictionary, "%s is not a JSON object" % path)
	return data


func _modules() -> Array:
	var out: Array = []
	for file in DirAccess.get_files_at(SCENARIO_DIR):
		if file.get_extension() == "gd":
			out.append("%s/%s" % [SCENARIO_DIR, file])
	return out


func test_catalogue_lists_every_former_theme() -> void:
	var former: Dictionary = _json(SHOT_NAMES)["themes"]
	var listed := {}
	for entry in _json(CATALOGUE)["themes"]:
		listed[str(entry["id"])] = true
	assert_eq(listed.size(), former.size(),
		"the catalogue holds %d themes, the former drivers %d" % [listed.size(), former.size()])
	for id in former.keys():
		assert_true(listed.has(id), "the catalogue lost the %s theme" % id)


func test_every_theme_resolves_to_an_inner_class() -> void:
	var sources := {}
	for module in _modules():
		sources[module] = FileAccess.get_file_as_string(module)
	for entry in _json(CATALOGUE)["themes"]:
		var id := str(entry["id"])
		var group := str(entry.get("group", ""))
		var script := "%s/%s.gd" % [SCENARIO_DIR, group]
		assert_true(sources.has(script), "%s names no scenario module %s" % [id, script])
		assert_true(sources[script].contains("class %s extends" % id),
			"%s has no class in %s" % [id, script])


func test_every_theme_keeps_its_former_shot_names() -> void:
	var former: Dictionary = _json(SHOT_NAMES)["themes"]
	var sources := {}
	for module in _modules():
		sources[module] = FileAccess.get_file_as_string(module)
	var listed := {}
	for entry in _json(CATALOGUE)["themes"]:
		listed[str(entry["id"])] = str(entry.get("group", ""))
	for id in former.keys():
		var group := str(listed.get(id, ""))
		assert_ne(group, "", "the catalogue lost the %s theme" % id)
		var source := str(sources.get("%s/%s.gd" % [SCENARIO_DIR, group], ""))
		for shot in former[id]:
			assert_true(source.contains("\"%s\"" % shot),
				"%s lost the %s SHOT name" % [id, shot])


func test_kinds_are_known() -> void:
	var known := ["capture", "probe", "clip"]
	for entry in _json(CATALOGUE)["themes"]:
		assert_true(known.has(str(entry.get("kind", ""))),
			"%s has an unknown kind %s" % [str(entry["id"]), str(entry.get("kind", ""))])
