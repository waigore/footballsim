extends "res://tools/shots/harness.gd"

## The one shots entrypoint: runs a theme from `catalogue.json`.
##
##   godot --path . --script res://tools/shots/run.gd -- --theme=league_shots
##   godot --path . --script res://tools/shots/run.gd -- --theme=league_shots,deal_shots
##   godot --path . --script res://tools/shots/run.gd -- --list
##
## Scenario bodies live under `res://tools/shots/scenarios/<group>.gd`, one inner
## class per former theme. This runner is the one SceneTree and keeps the harness
## (the render helpers); a scenario delegates boot/frames/shots back to it.

const CATALOGUE := "res://tools/shots/catalogue.json"
const SCENARIO_PREFIX := "res://tools/shots/scenarios/"

var _themes: Dictionary = {}


func _initialize() -> void:
	_load_catalogue()
	var wanted := _parse_themes()
	if wanted.is_empty():
		print("EXIT no theme (pass --theme=<id> or --list)")
		quit(1)
		return
	var code := await _run(wanted)
	quit(code)


func _load_catalogue() -> void:
	var text := FileAccess.get_file_as_string(CATALOGUE)
	if text == "":
		push_error("run.gd: the catalogue is missing (%s)" % CATALOGUE)
		return
	var data = JSON.parse_string(text)
	if not data is Dictionary or not data.has("themes"):
		push_error("run.gd: the catalogue is not a themes map")
		return
	for entry in data["themes"]:
		_themes[str(entry.get("id", ""))] = entry


func _parse_themes() -> Array:
	var out: Array = []
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if text == "--list":
			_list()
			return []
		if not text.begins_with("--theme="):
			continue
		for token in text.substr("--theme=".length()).split(","):
			var id := str(token).strip_edges()
			if id != "":
				out.append(id)
	return out


func _list() -> void:
	for id in _themes.keys():
		var entry: Dictionary = _themes[id]
		print("%-28s %-8s %s" % [id, str(entry.get("kind", "")), str(entry.get("group", ""))])


func _run(wanted: Array) -> int:
	var code := 0
	for id in wanted:
		var entry = _themes.get(id)
		if entry == null:
			print("EXIT unknown theme %s" % id)
			return 1
		var group := str(entry.get("group", ""))
		var script := load("%s%s.gd" % [SCENARIO_PREFIX, group])
		if script == null:
			print("EXIT no scenario module for %s (%s)" % [id, group])
			return 1
		var scenario = script.get(id).new()
		scenario.attach(self)
		print("THEME %s kind=%s group=%s" % [id, str(entry.get("kind", "")), group])
		await scenario.call("_initialize")
		code = maxi(code, scenario.exit_code())
	print("EXIT")
	return code

