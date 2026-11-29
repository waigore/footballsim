class_name MatchPort
extends RefCounted


var game = null


func _init(host: Variant = null) -> void:
	game = host


func _has(field: String) -> bool:
	return is_instance_valid(game) and field in game


func alive() -> bool:
	return is_instance_valid(game)


func engine():
	return game.engine if _has("engine") else null


func prematch():
	return game.prematch if _has("prematch") else null


func home_id() -> String:
	return str(game.home_id) if _has("home_id") else ""


func away_id() -> String:
	return str(game.away_id) if _has("away_id") else ""


func set_teams(home: String, away: String) -> void:
	if _has("home_id"):
		game.home_id = home
	if _has("away_id"):
		game.away_id = away
	if _has("seeded"):
		game.seeded += randi_range(1, 9999)


func new_match() -> void:
	if "new_match" in game:
		game.new_match(int(game.seeded))


func match_started() -> bool:
	return bool(game.match_started) if _has("match_started") else false


func set_match_started(on: bool) -> void:
	if _has("match_started"):
		game.match_started = on


func fixture_arg_given() -> bool:
	return bool(game.fixture_arg_given) if _has("fixture_arg_given") else false


func open_select(from_menu: bool = false) -> void:
	if "open_select" in game:
		game.open_select(from_menu)


func result_recorded() -> bool:
	return bool(game.result_recorded) if _has("result_recorded") else false


func set_result_recorded(on: bool) -> void:
	if _has("result_recorded"):
		game.result_recorded = on


func hold_result(on: bool) -> void:
	if _has("result_hold"):
		game.result_hold = on


func quiet() -> void:
	if _has("fast_mode"):
		game.fast_mode = false
	if _has("in_highlight"):
		game.in_highlight = false
	if _has("highlight_until"):
		game.highlight_until = -1.0


func on_engine_event() -> Callable:
	if "on_engine_event" in game:
		return Callable(game, "on_engine_event")
	return Callable()


func play_goal_clip(pack: Dictionary, on_done: Callable) -> void:
	if "play_goal_clip" in game:
		game.play_goal_clip(pack, on_done)
