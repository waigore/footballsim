class_name HudMatchContext
extends RefCounted


var mode := ""
var fast := false
var paused := false
var match_time := 0.0
var skip_armed := false
var result_hold := false
var focus_id := -1
var hover_id := -1
var billing: Variant = null
var engine: MatchEngine = null
var names_visible := true
var token_scale := 1.0
var replay_banner := 0.0


static func read_scene(game: Variant) -> HudMatchContext:
	var out := HudMatchContext.new()
	if game == null:
		return out
	out.mode = _text(game, "mode")
	out.fast = _flag(game, "fast_mode")
	out.paused = _flag(game, "paused")
	out.match_time = _number(game, "match_time")
	out.skip_armed = _flag(game, "skip_armed")
	out.result_hold = _flag(game, "result_hold")
	out.focus_id = int(_number(game, "focus_id", -1.0))
	out.hover_id = int(_number(game, "hover_id", -1.0))
	out.billing = _field(game, "billing")
	out.engine = _field(game, "engine") as MatchEngine
	out.names_visible = _flag(game, "names_visible", true)
	out.token_scale = _number(game, "token_scale", 1.0)
	out.replay_banner = _number(game, "replay_banner")
	return out


func over(phase: String) -> bool:
	return phase == "full_time"


static func _field(game: Variant, name: String) -> Variant:
	return game.get(name)


static func _flag(game: Variant, name: String, fallback: bool = false) -> bool:
	var value: Variant = _field(game, name)
	return bool(value) if value != null else fallback


static func _number(game: Variant, name: String, fallback: float = 0.0) -> float:
	var value: Variant = _field(game, name)
	return float(value) if value != null else fallback


static func _text(game: Variant, name: String) -> String:
	var value: Variant = _field(game, name)
	return str(value) if value != null else ""
