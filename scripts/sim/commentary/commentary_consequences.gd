class_name CommentaryConsequences
extends RefCounted


const PRESSURE_BANDS := ["under_pressure", "on_the_brink"]
const GOLDEN_BOOT_MIN := 5


static func break_line(ctx: Dictionary, phase: String, state: Dictionary) -> String:
	if ctx.is_empty() or bool(ctx.get("friendly", false)):
		return ""
	if bool(state.get("abandoned", false)):
		return ""
	if phase == "shootout":
		return ""
	var hg := int(state.get("home_goals", 0))
	var ag := int(state.get("away_goals", 0))
	match phase:
		"half_time":
			return _half_time_line(ctx, hg, ag)
		"et_break":
			return _et_break_line(ctx, hg, ag)
		"full_time":
			return _full_time_line(ctx, hg, ag, state)
	return ""


static func aggregate_totals(ctx: Dictionary, home_goals: int, away_goals: int) -> Array:
	var agg: Dictionary = ctx.get("aggregate", {})
	var base := [int(agg.get("home_goals", 0)), int(agg.get("away_goals", 0))]
	var tie_home := str(agg.get("tie_home", ""))
	var fixture_home := str(agg.get("fixture_home", ctx.get("home_id", "")))
	if fixture_home == tie_home:
		base[0] = int(base[0]) + home_goals
		base[1] = int(base[1]) + away_goals
	else:
		base[0] = int(base[0]) + away_goals
		base[1] = int(base[1]) + home_goals
	return base


static func project_positions(ctx: Dictionary, home_goals: int,
		away_goals: int) -> Dictionary:
	var table: Dictionary = ctx.get("table", {})
	var rows: Array = table.get("rows", [])
	var home_id := str(ctx.get("home_id", ""))
	var away_id := str(ctx.get("away_id", ""))
	if rows.is_empty() or home_id == "" or away_id == "":
		return {}
	var win_points := int(ctx.get("win_points", 3))
	var draw_points := int(ctx.get("draw_points", 1))
	var projected: Array = []
	for raw in rows:
		var row: Dictionary = (raw as Dictionary).duplicate()
		if str(row.get("club_id", "")) == home_id:
			_apply_row(row, home_goals, away_goals, win_points, draw_points)
		elif str(row.get("club_id", "")) == away_id:
			_apply_row(row, away_goals, home_goals, win_points, draw_points)
		projected.append(row)
	var order := LeagueStandings.rank_order(bool(table.get("wins_first", false)),
		LeagueStandings.by_name)
	projected.sort_custom(order)
	var out := {}
	for i in range(projected.size()):
		out[str((projected[i] as Dictionary).get("club_id", ""))] = i + 1
	return out


static func _apply_row(row: Dictionary, mine: int, theirs: int, win_points: int,
		draw_points: int) -> void:
	row["played"] = int(row.get("played", 0)) + 1
	row["gf"] = int(row.get("gf", 0)) + mine
	row["ga"] = int(row.get("ga", 0)) + theirs
	if mine > theirs:
		row["won"] = int(row.get("won", 0)) + 1
		row["points"] = int(row.get("points", 0)) + win_points
	elif mine < theirs:
		row["lost"] = int(row.get("lost", 0)) + 1
	else:
		row["drawn"] = int(row.get("drawn", 0)) + 1
		row["points"] = int(row.get("points", 0)) + draw_points


static func _half_time_line(ctx: Dictionary, hg: int, ag: int) -> String:
	var agg: Dictionary = ctx.get("aggregate", {})
	if not agg.is_empty() and bool(agg.get("has_aggregate", false)):
		var totals := aggregate_totals(ctx, hg, ag)
		var high := maxi(int(totals[0]), int(totals[1]))
		var low := mini(int(totals[0]), int(totals[1]))
		if high == low:
			return "LEVEL ON AGGREGATE"
		var abbr := str(agg.get("tie_home_abbr", "")) if int(totals[0]) > int(totals[1]) \
			else str(agg.get("tie_away_abbr", ""))
		return "AS IT STANDS: %s LEAD %d–%d ON AGG" % [abbr, high, low]
	return _table_line(ctx, hg, ag)


static func _et_break_line(ctx: Dictionary, hg: int, ag: int) -> String:
	var agg: Dictionary = ctx.get("aggregate", {})
	if not agg.is_empty() and bool(agg.get("has_aggregate", false)):
		var totals := aggregate_totals(ctx, hg, ag)
		var high := maxi(int(totals[0]), int(totals[1]))
		var low := mini(int(totals[0]), int(totals[1]))
		if high == low:
			return "AGG %d–%d · EXTRA TIME DECIDES IT" % [high, low]
		var abbr := str(agg.get("tie_home_abbr", "")) if int(totals[0]) > int(totals[1]) \
			else str(agg.get("tie_away_abbr", ""))
		return "AGG %d–%d · %s AHEAD" % [high, low, abbr]
	if hg == ag:
		return "LEVEL · EXTRA TIME DECIDES IT"
	var abbr := str(ctx.get("home_abbr", "")) if hg > ag else str(ctx.get("away_abbr", ""))
	return "EXTRA TIME · %s LEAD %d–%d" % [abbr, maxi(hg, ag), mini(hg, ag)]


static func _full_time_line(ctx: Dictionary, hg: int, ag: int,
		state: Dictionary) -> String:
	if bool(ctx.get("knockout", false)):
		var outcome := _knockout_line(ctx, hg, ag, state)
		if outcome != "":
			return outcome
	var streak := _streak_line(ctx, hg, ag)
	if streak != "":
		return streak
	return _table_line(ctx, hg, ag)


static func _knockout_line(ctx: Dictionary, hg: int, ag: int,
		state: Dictionary) -> String:
	var agg: Dictionary = ctx.get("aggregate", {})
	if not agg.is_empty():
		var legs := int(agg.get("legs", 1))
		var leg := int(agg.get("leg", 1))
		if legs > 1 and leg < legs:
			return ""
	var winner_id := ""
	if not agg.is_empty() and bool(agg.get("has_aggregate", false)):
		var totals := aggregate_totals(ctx, hg, ag)
		if int(totals[0]) > int(totals[1]):
			winner_id = str(agg.get("tie_home", ""))
		elif int(totals[1]) > int(totals[0]):
			winner_id = str(agg.get("tie_away", ""))
	else:
		if hg > ag:
			winner_id = str(ctx.get("home_id", ""))
		elif ag > hg:
			winner_id = str(ctx.get("away_id", ""))
	if winner_id == "" and bool(state.get("shootout_done", false)):
		var ph := int(state.get("pens_home", -1))
		var pa := int(state.get("pens_away", -1))
		if ph >= 0 and pa >= 0 and ph != pa:
			winner_id = str(ctx.get("home_id", "")) if ph > pa \
				else str(ctx.get("away_id", ""))
	if winner_id == "":
		return ""
	var home_id := str(ctx.get("home_id", ""))
	var home_abbr := str(ctx.get("home_abbr", ""))
	var away_abbr := str(ctx.get("away_abbr", ""))
	var winner_abbr := home_abbr if winner_id == home_id else away_abbr
	var loser_abbr := away_abbr if winner_id == home_id else home_abbr
	var final := bool(ctx.get("final", false)) or bool(agg.get("final", false))
	if final:
		return "%s WIN THE TROPHY" % winner_abbr
	return "%s THROUGH · %s OUT" % [winner_abbr, loser_abbr]


static func _streak_line(ctx: Dictionary, hg: int, ag: int) -> String:
	var streaks: Dictionary = ctx.get("streaks", {})
	var best := ""
	var best_run := 0
	for key in ["home", "away"]:
		var info: Dictionary = streaks.get(key, {})
		if info.is_empty():
			continue
		var mine := hg if key == "home" else ag
		var theirs := ag if key == "home" else hg
		var kind := str(info.get("kind", ""))
		var continues := false
		if kind == "unbeaten":
			continues = mine >= theirs
		elif kind == "winless":
			continues = mine <= theirs
		if not continues:
			continue
		var new_run := int(info.get("run", 0)) + 1
		if new_run > best_run:
			best_run = new_run
			best = "%s %s IN %d" % [str(info.get("club_abbr", "")),
				kind.to_upper(), new_run]
	return best


static func _table_line(ctx: Dictionary, hg: int, ag: int) -> String:
	var table: Dictionary = ctx.get("table", {})
	var rows: Array = table.get("rows", [])
	if rows.is_empty():
		return ""
	var after := project_positions(ctx, hg, ag)
	if after.is_empty():
		return ""
	var home_id := str(ctx.get("home_id", ""))
	var away_id := str(ctx.get("away_id", ""))
	var pre_by: Dictionary = table.get("by_club", {})
	var total := rows.size()
	var releg := int(ctx.get("relegation_places", 0))
	var best: Dictionary = {}
	var pairs := [
		[home_id, str(ctx.get("home_abbr", ""))],
		[away_id, str(ctx.get("away_abbr", ""))],
	]
	for raw in pairs:
		var pair: Array = raw
		var club := str(pair[0])
		var abbr := str(pair[1])
		if club == "":
			continue
		var pre := int((pre_by.get(club, {}) as Dictionary).get("position", 0))
		var post := int(after.get(club, 0))
		if post <= 0:
			continue
		var moved := pre > 0 and post != pre
		var at_top := post == 1 and pre != 1
		var in_bottom := releg > 0 and post > total - releg \
			and not (pre > total - releg)
		if not moved and not at_top and not in_bottom:
			continue
		var rank := 1
		if moved and post < pre:
			rank = 3
		elif at_top or in_bottom:
			rank = 2
		if best.is_empty() or rank > int(best.get("rank", 0)):
			best = {"rank": rank, "abbr": abbr, "post": post}
	if best.is_empty():
		return ""
	return "AS IT STANDS: %s %s" % [str(best["abbr"]),
		PreMatchCopy.place(int(best["post"])).to_upper()]
