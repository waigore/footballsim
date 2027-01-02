class_name HudManagersCopy
extends RefCounted


static func lines(card: Dictionary, engine: MatchEngine) -> Array:
	var out := []
	var kind: String = str(card.get("type", ""))
	if kind == "tactics":
		var changes: Array = card.get("changes", [])
		for i in range(mini(3, changes.size())):
			out.append(str(changes[i]))
		out.append("now %s · %s" % [str(card.get("formation", "")),
			str(card.get("mentality", "")).replace("_", " ")])
	elif kind == "injury":
		out.append(str(card.get("text", "")))
		out.append("%d on the pitch · %s" % [int(card.get("headcount", 0)),
			reason_label(str(card.get("reason", "")))])
	else:
		var team: int = int(card.get("team", 0))
		var sub_limit: int = int(engine.teams[team].get("sub_limit", MatchEngine.SUB_LIMIT))
		var windows: int = int(engine.teams[team].get("window_limit", MatchEngine.SUB_WINDOWS))
		var where := ""
		if bool(card.get("at_half_time", false)):
			where = " · at the extra-time break" if str(card.get("reason", "")) == "extra_time" else " · at the interval"
		var rows: Array = card.get("changes", [])
		if rows.size() >= 2:
			for row in rows:
				out.append(str(row))
		else:
			out.append(str(card.get("text", "")))
		out.append("%d/%d subs · window %d/%d%s" % [
			int(engine.teams[team]["subs_made"]), sub_limit,
			int(card.get("window", 0)), windows, where])
	return out


static func reason_label(reason: String) -> String:
	match reason:
		"no_change":
			return "no change left"
		"no_window":
			return "no stoppage left"
		"no_bench":
			return "no eligible substitute left"
	return "injury"


static func tactics_reason_cue(reason: String) -> String:
	match reason:
		"goal_for":
			return "AFTER GOAL"
		"goal_against":
			return "CONCEDED"
		"red_against":
			return "DOWN TO TEN"
		"red_for":
			return "EXTRA MAN"
		"chasing":
			return "CHASING"
		"fatigue":
			return "TIRED LEGS"
		"half_time":
			return "HALF-TIME"
		"et_break":
			return "EXTRA TIME"
		"opponent_change":
			return "COUNTERING"
	return ""


static func heading(card: Dictionary) -> String:
	var kind := str(card.get("type", ""))
	if kind == "tactics":
		var cue := tactics_reason_cue(str(card.get("reason", "")))
		return cue if cue != "" else "TACTICS"
	if kind == "injury":
		return "INJURY"
	if str(card.get("reason", "")) == "injury":
		return "INJURY CHANGE"
	if kind == "substitution":
		var count := int(card.get("batch_size", 1))
		var rows: Array = card.get("changes", [])
		if rows.size() > count:
			count = rows.size()
		if count == 2:
			return "DOUBLE CHANGE"
		if count >= 3:
			return "TRIPLE CHANGE"
	return "CHANGE"


static func change_row(event: Dictionary) -> String:
	var on_name := str(event.get("on_name", event.get("player", "")))
	var off_name := str(event.get("off_name", ""))
	if off_name == "":
		return str(event.get("text", ""))
	return "%s on for %s" % [on_name, off_name]


static func wrapped_rows(card: Dictionary, engine: MatchEngine, font: Font,
		vp: Vector2) -> Array:
	var w := HudManagersLayout.width_for(vp)
	var role: StringName = HudManagersLayout.COMPACT_ROW_ROLE \
		if HudLayout.is_compact(vp) else HudManagersLayout.ROW_ROLE
	var rows: Array = []
	for raw in lines(card, engine):
		rows.append_array(HudManagersLayout.wrap_text(str(raw), font, w - 40.0, role))
	return HudManagersLayout.fit(rows, vp)
