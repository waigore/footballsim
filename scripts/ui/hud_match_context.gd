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
var narrative: Dictionary = {}
var in_highlight := false
var names_visible := true
var token_scale := 1.0
var replay_banner := 0.0


static func read_scene(game: Variant) -> HudMatchContext:
	var out := HudMatchContext.new()
	if game == null:
		return out
	var probe := HostProbe.new(game)
	out.mode = probe.text("mode")
	out.fast = probe.flag("fast_mode")
	out.paused = probe.flag("paused")
	out.match_time = probe.number("match_time")
	out.skip_armed = probe.flag("skip_armed")
	out.result_hold = probe.flag("result_hold")
	out.focus_id = int(probe.number("focus_id", -1.0))
	out.hover_id = int(probe.number("hover_id", -1.0))
	out.billing = probe.field("billing")
	out.engine = probe.field("engine") as MatchEngine
	out.in_highlight = probe.flag("in_highlight")
	var raw: Variant = probe.field("narrative_context")
	if raw is Dictionary:
		out.narrative = raw
	elif out.billing is MatchBilling:
		var meta: Variant = (out.billing as MatchBilling).get_meta(&"narrative", {})
		if meta is Dictionary:
			out.narrative = meta
	out.names_visible = probe.flag("names_visible", true)
	out.token_scale = probe.number("token_scale", 1.0)
	out.replay_banner = probe.number("replay_banner")
	return out


func over(phase: String) -> bool:
	return phase == "full_time"
