class_name CommentaryContext
extends RefCounted


var _ctx: Dictionary = {}
var _opened := false
var _abandoned := false
var _extra_time := false
var _shootout_live := false
var _pens := Vector2i(-1, -1)
var _score: Array = [0, 0]
var _live_goals: Dictionary = {}
var _live_yellows: Dictionary = {}

static var _kept: Array = []


func _init(context: Dictionary = {}) -> void:
	_ctx = context


static func narrator(ctx: Variant) -> Callable:
	if ctx is Dictionary and not (ctx as Dictionary).is_empty() \
			and not bool((ctx as Dictionary).get("friendly", false)):
		var made := CommentaryContext.new(ctx)
		_kept.clear()
		_kept.append(made)
		return Callable(made, "narrate")
	return CommentaryRender.render


func narrate(kind: String, pick: int, fields: Dictionary) -> String:
	var base := CommentaryRender.render(kind, pick, fields)
	if _ctx.is_empty() or bool(_ctx.get("friendly", false)):
		return base
	match kind:
		"kickoff":
			return _kickoff(base)
		"goal":
			return _goal(base, fields)
		"card":
			return _card(base, fields)
		"half_time":
			return _break(base, "half_time", fields)
		"full_time", "full_time_pens":
			return _break(base, "full_time", fields)
		"extra_time", "extra_time_break":
			return _break(base, "et_break", fields)
		"extra_time_start", "extra_time_second":
			_extra_time = true
		"shootout_start":
			_shootout_live = true
		"shootout_end":
			_shootout_live = false
			_pens = _pens_from_end(fields)
		"abandoned":
			_abandoned = true
	return base


static func break_line(ctx: Dictionary, phase: String, state: Dictionary) -> String:
	return CommentaryConsequences.break_line(ctx, phase, state)


static func stakes_subtitle(ctx: Dictionary) -> String:
	return str(ctx.get("stakes_line", ""))


func _kickoff(base: String) -> String:
	var first := not _opened
	_opened = true
	var stakes := str(_ctx.get("stakes_line", ""))
	if not first or stakes == "":
		return base
	return "KICK-OFF: %s" % stakes


func _goal(base: String, fields: Dictionary) -> String:
	var hg := int(fields.get("home_goals", 0))
	var ag := int(fields.get("away_goals", 0))
	var team_short := str(fields.get("team_short", ""))
	var home_short := str(_ctx.get("home_short", ""))
	var is_home: bool = team_short == home_short
	var prev_hg: int = hg - (1 if is_home else 0)
	var prev_ag: int = ag - (0 if is_home else 1)
	var scorer := str(fields.get("player", "Unknown"))
	var own := bool(fields.get("own_goal", false))
	var key := _key(team_short, scorer)
	var line := _aggregate_swing(scorer, prev_hg, prev_ag, hg, ag)
	if line == "":
		line = _table_swing(scorer, is_home, prev_hg, prev_ag, hg, ag)
	if line == "" and not own:
		line = _milestone_line(scorer, key)
	if line == "" and not own:
		line = _golden_boot_line(scorer, key)
	if line == "" and not own:
		line = _reunion_line(scorer, key)
	if line == "":
		line = _lifeline_line(scorer, is_home)
	if not own and key != "":
		_live_goals[key] = int(_live_goals.get(key, 0)) + 1
	_score = [hg, ag]
	return base if line == "" else line


func _aggregate_swing(scorer: String, prev_hg: int, prev_ag: int, hg: int,
		ag: int) -> String:
	var agg: Dictionary = _ctx.get("aggregate", {})
	if agg.is_empty() or not bool(agg.get("has_aggregate", false)):
		return ""
	var before := CommentaryConsequences.aggregate_totals(_ctx, prev_hg, prev_ag)
	var after := CommentaryConsequences.aggregate_totals(_ctx, hg, ag)
	var before_level := int(before[0]) == int(before[1])
	var after_level := int(after[0]) == int(after[1])
	var before_leader := _agg_leader(agg, before)
	var after_leader := _agg_leader(agg, after)
	if after_level and not before_level:
		return "GOAL! %s — AGG %d–%d, LEVEL" % [scorer, int(after[0]), int(after[1])]
	if after_leader != "" and after_leader != before_leader:
		var abbr := str(agg.get("tie_home_abbr", "")) \
			if after_leader == str(agg.get("tie_home", "")) \
			else str(agg.get("tie_away_abbr", ""))
		return "GOAL! %s — AGG %d–%d, %s AHEAD" % [scorer, int(after[0]),
			int(after[1]), abbr]
	return ""


func _agg_leader(agg: Dictionary, totals: Array) -> String:
	if int(totals[0]) > int(totals[1]):
		return str(agg.get("tie_home", ""))
	if int(totals[1]) > int(totals[0]):
		return str(agg.get("tie_away", ""))
	return ""


func _table_swing(scorer: String, is_home: bool, prev_hg: int, prev_ag: int,
		hg: int, ag: int) -> String:
	var table: Dictionary = _ctx.get("table", {})
	if (table.get("rows", []) as Array).is_empty():
		return ""
	var before := CommentaryConsequences.project_positions(_ctx, prev_hg, prev_ag)
	var after := CommentaryConsequences.project_positions(_ctx, hg, ag)
	if before.is_empty() or after.is_empty():
		return ""
	var home_id := str(_ctx.get("home_id", ""))
	var away_id := str(_ctx.get("away_id", ""))
	var scoring_id := home_id if is_home else away_id
	var other_id := away_id if is_home else home_id
	for club in [scoring_id, other_id]:
		var prev := int(before.get(club, 0))
		var now := int(after.get(club, 0))
		if prev <= 0 or now <= 0 or prev == now:
			continue
		var abbr := str(_ctx.get("home_abbr", "")) if club == home_id \
			else str(_ctx.get("away_abbr", ""))
		var verb := "UP TO" if now < prev else "DOWN TO"
		return "GOAL! %s — %s %s %s AS IT STANDS" % [scorer, abbr, verb,
			PreMatchCopy.place(now).to_upper()]
	return ""


func _milestone_line(scorer: String, key: String) -> String:
	if key == "":
		return ""
	var pre := int((_ctx.get("race_totals", {}) as Dictionary).get(key, 0))
	var live_before := int(_live_goals.get(key, 0))
	var total := pre + live_before + 1
	if not (_ctx.get("milestones", []) as Array).has(total):
		return ""
	return "GOAL! %s — %s GOAL OF THE SEASON" % [scorer,
		PreMatchCopy.place(total).to_upper()]


func _golden_boot_line(scorer: String, key: String) -> String:
	var scoring: Dictionary = _ctx.get("scoring", {})
	if (scoring.get("ranked", []) as Array).is_empty() or key == "":
		return ""
	var race: Dictionary = _ctx.get("race_totals", {})
	var pre := int(race.get(key, 0))
	var live_before := int(_live_goals.get(key, 0))
	var after := pre + live_before + 1
	if after < CommentaryConsequences.GOLDEN_BOOT_MIN:
		return ""
	var other_max := 0
	for other in race.keys():
		if str(other) == key:
			continue
		var total := int(race[other]) + int(_live_goals.get(other, 0))
		if total > other_max:
			other_max = total
	var before := pre + live_before
	if after > other_max and before <= other_max:
		return "GOAL! %s — GOLDEN BOOT LEAD (%d GOALS)" % [scorer, after]
	return ""


func _reunion_line(scorer: String, key: String) -> String:
	if key == "":
		return ""
	var reunion: Dictionary = (_ctx.get("reunion_by_key", {}) as Dictionary).get(key, {})
	if reunion.is_empty():
		return ""
	return "GOAL! %s — AGAINST FORMER CLUB %s" % [scorer,
		str(reunion.get("former_club_abbr", ""))]


func _lifeline_line(scorer: String, is_home: bool) -> String:
	var pressure: Dictionary = _ctx.get("pressure", {})
	var info: Dictionary = pressure.get("home" if is_home else "away", {})
	if not CommentaryConsequences.PRESSURE_BANDS.has(str(info.get("band", ""))):
		return ""
	var manager := str(info.get("manager", ""))
	if manager == "":
		return ""
	return "GOAL! %s — LIFELINE FOR %s" % [scorer, manager.to_upper()]


func _card(base: String, fields: Dictionary) -> String:
	if str(fields.get("card", "")) != "yellow":
		return base
	var player := str(fields.get("player", ""))
	if player == "":
		return base
	var live_after := int(_live_yellows.get(player, 0)) + 1
	_live_yellows[player] = live_after
	var line := _ban_line(player, live_after)
	return base if line == "" else line


func _ban_line(player: String, live_after: int) -> String:
	if not bool(_ctx.get("league", false)):
		return ""
	var rec: Dictionary = (_ctx.get("discipline", {}) as Dictionary).get(player, {})
	if rec.is_empty():
		return ""
	var pre := int(rec.get("yellows", 0))
	var mark := int(rec.get("yellow_mark", 0))
	var matchday := int(_ctx.get("matchday", 0))
	for raw in _ctx.get("cutoffs", []):
		var step: Dictionary = raw
		var cards := int(step.get("cards", 0))
		if cards <= 0 or mark >= cards or pre >= cards:
			continue
		if matchday > int(step.get("by", 0)):
			continue
		if pre + live_after == cards:
			return "YELLOW! %s — %s BOOKING, MISSES NEXT LEAGUE MATCH" % [player,
				PreMatchCopy.place(cards).to_upper()]
		return ""
	return ""


func _break(base: String, phase: String, fields: Dictionary) -> String:
	var state := {"abandoned": _abandoned, "extra_time": _extra_time}
	if phase == "half_time":
		state["home_goals"] = int(fields.get("a_score", 0))
		state["away_goals"] = int(fields.get("b_score", 0))
	elif fields.has("a_score"):
		state["home_goals"] = int(fields.get("a_score", 0))
		state["away_goals"] = int(fields.get("b_score", 0))
	else:
		state["home_goals"] = int(_score[0])
		state["away_goals"] = int(_score[1])
	state["shootout_done"] = false
	state["pens_home"] = -1
	state["pens_away"] = -1
	if fields.has("pens_a") and fields.has("pens_b"):
		state["pens_home"] = int(fields.get("pens_a", -1))
		state["pens_away"] = int(fields.get("pens_b", -1))
		state["shootout_done"] = true
	elif _pens.x >= 0 and not _shootout_live:
		state["pens_home"] = _pens.x
		state["pens_away"] = _pens.y
		state["shootout_done"] = true
	var line := CommentaryConsequences.break_line(_ctx, phase, state)
	return base if line == "" else line


func _pens_from_end(fields: Dictionary) -> Vector2i:
	var winner := str(fields.get("team_short", ""))
	var scored := int(fields.get("pens_for", 0))
	var missed := int(fields.get("pens_against", 0))
	if winner == str(_ctx.get("home_short", "")):
		return Vector2i(scored, missed)
	return Vector2i(missed, scored)


static func _key(team_short: String, name: String) -> String:
	if team_short == "" or name == "":
		return ""
	return "%s|%s" % [team_short.to_upper(), name]
