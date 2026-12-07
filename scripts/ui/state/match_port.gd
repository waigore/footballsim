class_name MatchPort
extends RefCounted


var game: Variant = null

var _probe := HostProbe.new()


func _init(host: Variant = null) -> void:
	_probe.host = host
	game = host


func alive() -> bool:
	return _probe.alive()


func engine():
	return _probe.field("engine")


func prematch():
	return _probe.field("prematch")


func home_id() -> String:
	return str(_probe.field("home_id")) if _probe.has("home_id") else ""


func away_id() -> String:
	return str(_probe.field("away_id")) if _probe.has("away_id") else ""


func set_teams(home: String, away: String) -> void:
	_probe.write("home_id", home)
	_probe.write("away_id", away)
	if _probe.has("seeded"):
		game.seeded += randi_range(1, 9999)


func new_match() -> void:
	if _probe.has("new_match"):
		game.new_match(int(game.seeded))


func match_started() -> bool:
	return _probe.flag("match_started")


func set_match_started(on: bool) -> void:
	_probe.write("match_started", on)


func fixture_arg_given() -> bool:
	return _probe.flag("fixture_arg_given")


func open_select(from_menu: bool = false) -> void:
	if _probe.has("open_select"):
		game.open_select(from_menu)


func result_recorded() -> bool:
	return _probe.flag("result_recorded")


func set_result_recorded(on: bool) -> void:
	_probe.write("result_recorded", on)


func hold_result(on: bool) -> void:
	_probe.write("result_hold", on)


func quiet() -> void:
	_probe.write("fast_mode", false)
	_probe.write("in_highlight", false)
	_probe.write("highlight_until", -1.0)


func on_engine_event() -> Callable:
	if _probe.has("on_engine_event"):
		return Callable(game, "on_engine_event")
	return Callable()


func play_goal_clip(pack: Dictionary, on_done: Callable) -> void:
	if _probe.has("play_goal_clip"):
		game.play_goal_clip(pack, on_done)
