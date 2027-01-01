class_name StorylinePredicates
extends RefCounted


const STRENGTH_GAP := 9.0
const REPUTATION_GAP := 25


static func raw_pre(fx: Dictionary, date: String, ctx: Dictionary) -> String:
	if not MatchStorylinesScore.competitive(fx):
		return ""
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var knockout := CompetitionRules.is_knockout_tie(cid, stage)
	if knockout and stage == "F":
		return "FINAL"
	if knockout and stage == "SF":
		return "SEMI-FINAL"
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	if knockout:
		if pre_mismatch(fx, ctx):
			return "GIANT-KILLING"
		return "KNOCKOUT"
	var table: Dictionary = (ctx.get("tables", {}) as Dictionary).get(cid, {})
	var by_club: Dictionary = table.get("by_club", {})
	var home_row: Dictionary = by_club.get(home, {})
	var away_row: Dictionary = by_club.get(away, {})
	if not home_row.is_empty() and not away_row.is_empty() \
			and int(home_row.get("played", 0)) > 0 and int(away_row.get("played", 0)) > 0:
		var hp := int(home_row.get("position", 0))
		var ap := int(away_row.get("position", 0))
		var gap := absi(int(home_row.get("points", 0)) - int(away_row.get("points", 0)))
		if hp <= 2 and ap <= 2 and gap <= 3:
			return "TITLE RACE"
		if hp <= 4 and ap <= 4:
			return "TOP-4 CLASH"
		var rules: Dictionary = (ctx.get("rules_by", {}) as Dictionary).get(cid, {})
		var total := int(rules.get("clubs", (table.get("rows", []) as Array).size()))
		var down := maxi(int(rules.get("relegation_places", 3)),
			int(rules.get("floor_places", 0)))
		if down > 0 and total > down and hp > total - down and ap > total - down:
			return "RELEGATION"
	if MatchStorylines.is_derby(home, away):
		return "DERBY"
	var forms: Dictionary = ctx.get("forms", {})
	if streak_run(forms, home, date) >= 5 or streak_run(forms, away, date) >= 5:
		return "STREAK"
	var pressure: Dictionary = ctx.get("pressure", {})
	if float(pressure.get(home, 0.0)) >= 0.60 \
			or float(pressure.get(away, 0.0)) >= 0.60:
		return "HOT SEAT"
	return ""


static func pre_mismatch(fx: Dictionary, ctx: Dictionary) -> bool:
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var clubs: Dictionary = ctx.get("clubs", {})
	var ht := int((clubs.get(home, {}) as Dictionary).get("tier", 0))
	var at := int((clubs.get(away, {}) as Dictionary).get("tier", 0))
	if ht > 0 and at > 0 and ht != at:
		return true
	var hs := float((clubs.get(home, {}) as Dictionary).get("strength", 0.0))
	var away_strength := float((clubs.get(away, {}) as Dictionary).get("strength", 0.0))
	if hs > 0.0 and away_strength > 0.0:
		return absf(hs - away_strength) >= STRENGTH_GAP
	var reps: Dictionary = ctx.get("reps", {})
	var hr := int(reps.get(home, 0))
	var ar := int(reps.get(away, 0))
	return hr > 0 and ar > 0 and absi(hr - ar) >= REPUTATION_GAP


static func raw_post(fx: Dictionary, events: Array, ctx: Dictionary) -> String:
	if not MatchStorylinesScore.played_competitive(fx):
		return ""
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var cid := str(fx.get("competition_id", ""))
	var hg := int(fx.get("home_goals", 0))
	var ag := int(fx.get("away_goals", 0))
	var winner := home if hg > ag else (away if ag > hg else "")
	var loser := away if hg > ag else (home if ag > hg else "")
	if int(fx.get("pens_home", -1)) >= 0:
		return "SHOOTOUT"
	if int(fx.get("extra_time", 0)) == 1:
		return "EXTRA TIME"
	var clubs: Dictionary = ctx.get("clubs", {})
	if winner != "":
		var wt := int((clubs.get(winner, {}) as Dictionary).get("tier", 0))
		var lt := int((clubs.get(loser, {}) as Dictionary).get("tier", 0))
		if wt > 0 and lt > 0 and wt > lt:
			return "UPSET"
		if not (wt > 0 and lt > 0 and wt < lt):
			var ws := float((clubs.get(winner, {}) as Dictionary).get("strength", 0.0))
			var ls := float((clubs.get(loser, {}) as Dictionary).get("strength", 0.0))
			if ws > 0.0 and ls > 0.0:
				if ls - ws >= STRENGTH_GAP:
					return "UPSET"
			else:
				var reps: Dictionary = ctx.get("reps", {})
				var wr := int(reps.get(winner, 0))
				var lr := int(reps.get(loser, 0))
				if wr > 0 and lr > 0 and lr - wr >= REPUTATION_GAP:
					return "UPSET"
	var goals := goals(events)
	var flow := flow(goals, home)
	if winner != "":
		var decisive := decisive(flow, winner, home)
		if not decisive.is_empty() and int(decisive.get("minute", 0)) >= 85:
			return "LATE WINNER"
		if has_red(events, winner):
			return "10-MAN WIN"
		if trailed(flow, winner, home):
			return "COMEBACK"
	if hat_trick(goals):
		return "HAT-TRICK"
	var table: Dictionary = (ctx.get("tables", {}) as Dictionary).get(cid, {})
	var by_club: Dictionary = table.get("by_club", {})
	if winner != "" and not table.is_empty() and by_club.has(winner) and by_club.has(loser):
		var wrow: Dictionary = by_club.get(winner, {})
		var rows: Array = table.get("rows", [])
		var second: int = int((rows[1] as Dictionary).get("points", 0)) if rows.size() > 1 else 0
		if int(wrow.get("position", 0)) == 1 and int(wrow.get("points", 0)) - 3 < second:
			return "NEW LEADERS"
	var date := str(fx.get("kickoff", "")).substr(0, 10)
	var forms: Dictionary = ctx.get("forms", {})
	if loser != "" and unbeaten_before(forms, loser, date) >= 5:
		return "STREAK SNAPPED"
	if winner != "" and unbeaten_before(forms, winner, date) + 1 >= 5:
		return "STREAK"
	var stage := str(fx.get("stage", ""))
	if stage == "F" and (CompetitionRules.is_cup(cid)
			or CompetitionRules.kind(cid) == "continental"):
		return "FINAL"
	if MatchStorylines.is_derby(home, away):
		return "DERBY"
	return ""


static func unbeaten_before(forms: Dictionary, club: String, date: String) -> int:
	return MatchStorylinesContext.prefix_run(
		MatchStorylinesContext.marks_before(forms, club, date), "L")


static func streak_run(forms: Dictionary, club: String, date: String) -> int:
	var marks := MatchStorylinesContext.marks_before(forms, club, date)
	return maxi(MatchStorylinesContext.prefix_run(marks, "L"),
		MatchStorylinesContext.prefix_run(marks, "W"))


static func goals(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		var kind := str(e.get("kind", ""))
		if kind != "goal" and kind != "own_goal":
			continue
		var row: Dictionary = e.duplicate()
		row["_own"] = kind == "own_goal" or int(e.get("own_goal", 0)) == 1
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("minute", 0)) != int(b.get("minute", 0)):
			return int(a.get("minute", 0)) < int(b.get("minute", 0))
		return int(a.get("id", 0)) < int(b.get("id", 0)))
	return out


static func flow(goals: Array, home_id: String) -> Array:
	var hs := 0
	var as_goals := 0
	var out: Array = []
	for raw in goals:
		var g: Dictionary = raw
		if str(g.get("club_id", "")) == home_id and home_id != "":
			hs += 1
		else:
			as_goals += 1
		out.append({"minute": int(g.get("minute", 0)), "club": str(g.get("club_id", "")),
			"home": hs, "away": as_goals})
	return out


static func decisive(flow: Array, winner: String, home_id: String) -> Dictionary:
	if flow.is_empty() or winner == "":
		return {}
	var start := -1
	for i in range(flow.size()):
		var row: Dictionary = flow[i]
		var mine := int(row.get("home" if winner == home_id else "away", 0))
		var theirs := int(row.get("away" if winner == home_id else "home", 0))
		if mine > theirs:
			if start < 0:
				start = i
		else:
			start = -1
	if start < 0 or str((flow[start] as Dictionary).get("club", "")) != winner:
		return {}
	return flow[start]


static func trailed(flow: Array, winner: String, home_id: String) -> bool:
	if winner == "":
		return false
	for raw in flow:
		var row: Dictionary = raw
		var mine := int(row.get("home" if winner == home_id else "away", 0))
		var theirs := int(row.get("away" if winner == home_id else "home", 0))
		if mine < theirs:
			return true
	return false


static func has_red(events: Array, club: String) -> bool:
	for raw in events:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		if str(e.get("club_id", "")) != club:
			continue
		if str(e.get("kind", "")) == "red" or int(e.get("second_yellow", 0)) == 1:
			return true
	return false


static func hat_trick(goals: Array) -> bool:
	var counts := {}
	for raw in goals:
		var g: Dictionary = raw
		if bool(g.get("_own", false)):
			continue
		var pid := str(g.get("player_id", ""))
		if pid == "":
			continue
		counts[pid] = int(counts.get(pid, 0)) + 1
		if int(counts[pid]) >= 3:
			return true
	return false

