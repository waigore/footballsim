class_name MatchStorylinesScore
extends RefCounted


const PRESSURE_FLOOR := 0.60
const LATE_MINUTE := 85
const STREAK_MIN := 5
const UPSET_REP_GAP := 100
const TITLE_GAP := 3
const TOP_PLACES := 4


static func competitive(fixture: Dictionary) -> bool:
	var cid := str(fixture.get("competition_id", ""))
	return cid != "" and CompetitionRules.kind(cid) != "friendly"


static func played_competitive(fixture: Dictionary) -> bool:
	if str(fixture.get("status", "")) != "played":
		return false
	if not competitive(fixture):
		return false
	return str(fixture.get("result_kind", "")) == ""


static func round_rule(cid: String, stage: String, ctx: Dictionary) -> Dictionary:
	var rules_by: Variant = ctx.get("rules_by", {})
	if rules_by is Dictionary and (rules_by as Dictionary).has(cid):
		var comp_rules: Variant = (rules_by as Dictionary).get(cid, {})
		if comp_rules is Dictionary and (comp_rules as Dictionary).has("rounds"):
			for raw in (comp_rules as Dictionary).get("rounds", []):
				if raw is Dictionary \
						and str((raw as Dictionary).get("id", "")) == stage:
					return raw as Dictionary
			return {}
	return CompetitionRules.round_rule(cid, stage)


static func tie_legs(fixture: Dictionary, ctx: Dictionary) -> Dictionary:
	var cid := str(fixture.get("competition_id", ""))
	var stage := str(fixture.get("stage", ""))
	var raw_leg := int(fixture.get("leg", 0))
	var rule := round_rule(cid, stage, ctx)
	var rule_legs := int(rule.get("legs", 1))
	if rule_legs <= 0:
		rule_legs = 1
	return {"leg": raw_leg, "legs": maxi(rule_legs, maxi(raw_leg, 1))}


static func pre(fixture: Dictionary, ctx: Dictionary) -> Dictionary:
	if str(fixture.get("status", "")) == "played" or not competitive(fixture):
		return {}
	var cid := str(fixture.get("competition_id", ""))
	var stage := str(fixture.get("stage", ""))
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var kind := CompetitionRules.kind(cid)
	var knockout := (CompetitionRules.is_cup(cid) or kind == "continental") \
		and stage != "" and stage != CompetitionRules.LEAGUE_STAGE
	if knockout:
		var tie := tie_legs(fixture, ctx)
		if stage == "F":
			return {"tag": "FINAL", "weight": 100.0, "facts": tie}
		if stage == "SF":
			return {"tag": "SEMI-FINAL", "weight": 95.0, "facts": tie}
		var clubs: Dictionary = (ctx.get("clubs", {}) as Dictionary)
		var ht := int((clubs.get(home, {}) as Dictionary).get("tier", 0))
		var at := int((clubs.get(away, {}) as Dictionary).get("tier", 0))
		if ht > 0 and at > 0 and ht > at:
			return {"tag": "GIANT-KILLING", "weight": 50.0 + float(ht - at) * 2.0,
				"facts": {"home_tier": ht, "away_tier": at}}
		return {"tag": "KNOCKOUT", "weight": 90.0, "facts": tie}
	var rules: Dictionary = (ctx.get("rules_by", {}) as Dictionary).get(cid, {})
	var table: Dictionary = (ctx.get("tables", {}) as Dictionary).get(cid, {})
	var by_club: Dictionary = table.get("by_club", {})
	var home_row: Dictionary = by_club.get(home, {})
	var away_row: Dictionary = by_club.get(away, {})
	if not home_row.is_empty() and not away_row.is_empty() \
			and int(home_row.get("played", 0)) > 0 and int(away_row.get("played", 0)) > 0:
		var hp := int(home_row.get("position", 0))
		var ap := int(away_row.get("position", 0))
		var gap := absi(int(home_row.get("points", 0)) - int(away_row.get("points", 0)))
		var places := {
			"home_place": "%d%s" % [hp, _suffix(hp)],
			"away_place": "%d%s" % [ap, _suffix(ap)],
		}
		if hp <= 2 and ap <= 2 and gap <= TITLE_GAP:
			var facts := places.duplicate()
			facts["gap"] = gap
			return {"tag": "TITLE RACE", "weight": 80.0 - float(gap) * 2.0, "facts": facts}
		if hp <= TOP_PLACES and ap <= TOP_PLACES:
			return {"tag": "TOP-4 CLASH", "weight": 70.0 - float(maxi(hp, ap)),
				"facts": places}
		var total := int(rules.get("clubs", (table.get("rows", []) as Array).size()))
		var down := maxi(int(rules.get("relegation_places", 3)),
			int(rules.get("floor_places", 0)))
		if down > 0 and total > down and hp > total - down and ap > total - down:
			return {"tag": "RELEGATION",
				"weight": 60.0 + float(maxi(hp, ap) - (total - down)), "facts": places}
	if MatchStorylines.is_derby(home, away):
		return {"tag": "DERBY", "weight": 55.0, "facts": {}}
	var date := str(fixture.get("kickoff", "")).substr(0, 10)
	var run := MatchStorylinesContext.best_streak(ctx.get("forms", {}), home, away, date)
	if not run.is_empty():
		var run_club := str(run.get("run_club_name", ""))
		if run_club == home:
			run["run_club_name"] = str(fixture.get("home_name", home))
		elif run_club == away:
			run["run_club_name"] = str(fixture.get("away_name", away))
		return {"tag": "STREAK", "weight": 45.0 + float(int(run.get("run", 0))) * 2.0,
			"facts": run}
	var pressure: Dictionary = ctx.get("pressure", {})
	var hp2 := float(pressure.get(home, 0.0))
	var ap2 := float(pressure.get(away, 0.0))
	var top_club := home if hp2 >= ap2 else away
	var top_pressure := maxf(hp2, ap2)
	if top_pressure >= PRESSURE_FLOOR:
		var name := str(fixture.get("home_name", home)) if top_club == home \
			else str(fixture.get("away_name", away))
		return {"tag": "HOT SEAT", "weight": 40.0 + top_pressure * 10.0,
			"facts": {"run_club_name": name, "pressure": top_pressure}}
	return {}


static func post(fixture: Dictionary, events: Array, ctx: Dictionary) -> Dictionary:
	if not played_competitive(fixture):
		return {}
	var cid := str(fixture.get("competition_id", ""))
	var stage := str(fixture.get("stage", ""))
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var home_name := str(fixture.get("home_name", home))
	var away_name := str(fixture.get("away_name", away))
	var hg := int(fixture.get("home_goals", 0))
	var ag := int(fixture.get("away_goals", 0))
	var ph := int(fixture.get("pens_home", -1))
	var pa := int(fixture.get("pens_away", -1))
	var shootout := ph >= 0 and pa >= 0 and ph != pa
	var winner := ""
	var loser := ""
	if hg > ag:
		winner = home
		loser = away
	elif ag > hg:
		winner = away
		loser = home
	elif shootout:
		winner = home if ph > pa else away
		loser = away if ph > pa else home
	var winner_name := ""
	var loser_name := ""
	if winner == home:
		winner_name = home_name
		loser_name = away_name
	elif winner == away:
		winner_name = away_name
		loser_name = home_name
	var base := {"winner_name": winner_name, "loser_name": loser_name,
		"winner_id": winner, "loser_id": loser, "score_text": "%d–%d" % [hg, ag]}
	if ph >= 0 and pa >= 0:
		base["pens_home"] = ph
		base["pens_away"] = pa
	var goals := _goals(events)
	var drama := _post_drama(fixture, events, ctx, base, goals, _flow(goals, home))
	if not drama.is_empty():
		return drama
	var table: Dictionary = (ctx.get("tables", {}) as Dictionary).get(cid, {})
	var by_club: Dictionary = table.get("by_club", {})
	if winner != "" and not table.is_empty() and by_club.has(winner) and by_club.has(loser):
		var wrow: Dictionary = by_club.get(winner, {})
		if int(wrow.get("position", 0)) == 1 \
				and int(wrow.get("points", 0)) - 3 < _second_points(table):
			return {"tag": "NEW LEADERS", "weight": 55.0, "facts": base}
	var date := str(fixture.get("kickoff", "")).substr(0, 10)
	var forms: Dictionary = ctx.get("forms", {})
	if loser != "":
		var marks := MatchStorylinesContext.marks_before(forms, loser, date)
		var unbeaten := MatchStorylinesContext.prefix_run(marks, "L")
		if unbeaten >= STREAK_MIN:
			var facts4 := base.duplicate()
			facts4["run"] = unbeaten
			return {"tag": "STREAK SNAPPED", "weight": 50.0 + float(unbeaten),
				"facts": facts4}
	if winner != "":
		var wmarks := MatchStorylinesContext.marks_before(forms, winner, date)
		var run := MatchStorylinesContext.prefix_run(wmarks, "L") + 1
		if run >= STREAK_MIN:
			var facts5 := base.duplicate()
			facts5["run"] = run
			return {"tag": "STREAK", "weight": 45.0 + float(run), "facts": facts5}
	if stage == "F" and (CompetitionRules.is_cup(cid)
			or CompetitionRules.kind(cid) == "continental"):
		return {"tag": "FINAL", "weight": 40.0, "facts": base}
	if MatchStorylines.is_derby(home, away):
		return {"tag": "DERBY", "weight": 35.0, "facts": base}
	return {}


static func _post_drama(fixture: Dictionary, events: Array, ctx: Dictionary,
		base: Dictionary, goals: Array, flow: Array) -> Dictionary:
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var hg := int(fixture.get("home_goals", 0))
	var ag := int(fixture.get("away_goals", 0))
	var winner := home if hg > ag else (away if ag > hg else "")
	var loser := away if hg > ag else (home if ag > hg else "")
	if int(fixture.get("pens_home", -1)) >= 0:
		return {"tag": "SHOOTOUT", "weight": 100.0, "facts": base}
	if int(fixture.get("extra_time", 0)) == 1:
		return {"tag": "EXTRA TIME", "weight": 95.0, "facts": base}
	var reps: Dictionary = ctx.get("reps", {})
	var clubs: Dictionary = ctx.get("clubs", {})
	if winner != "":
		var wrep := int(reps.get(winner, 0))
		var lrep := int(reps.get(loser, 0))
		var wt := int((clubs.get(winner, {}) as Dictionary).get("tier", 0))
		var lt := int((clubs.get(loser, {}) as Dictionary).get("tier", 0))
		var tier_gap := wt > 0 and lt > 0 and wt > lt
		if lrep - wrep >= UPSET_REP_GAP or tier_gap:
			var facts := base.duplicate()
			facts["gap"] = maxi(lrep - wrep, (wt - lt) * 50 if tier_gap else 0)
			return {"tag": "UPSET", "weight": 80.0 + float(int(facts["gap"])), "facts": facts}
		var decisive := _decisive_goal(flow, winner, home)
		if not decisive.is_empty() and int(decisive.get("minute", 0)) >= LATE_MINUTE:
			var facts2 := base.duplicate()
			facts2["minute"] = int(decisive.get("minute", 0))
			facts2["player_name"] = str(decisive.get("player_name", ""))
			return {"tag": "LATE WINNER", "weight": 75.0 + float(int(facts2["minute"])),
				"facts": facts2}
		if _has_red(events, winner):
			return {"tag": "10-MAN WIN", "weight": 70.0, "facts": base}
		if _trailed(flow, winner, home):
			return {"tag": "COMEBACK", "weight": 65.0, "facts": base}
	var hat := _hat_trick(goals)
	if not hat.is_empty():
		var facts3 := base.duplicate()
		facts3["player_name"] = str(hat.get("name", ""))
		facts3["goals"] = int(hat.get("goals", 0))
		return {"tag": "HAT-TRICK", "weight": 60.0 + float(int(facts3["goals"])),
			"facts": facts3}
	return {}


static func _goals(events: Array) -> Array:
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
		var ma := int(a.get("minute", 0))
		var mb := int(b.get("minute", 0))
		if ma != mb:
			return ma < mb
		return int(a.get("id", 0)) < int(b.get("id", 0)))
	return out


static func _flow(goals: Array, home_id: String) -> Array:
	var hs := 0
	var as_goals := 0
	var out: Array = []
	for raw in goals:
		var g: Dictionary = raw
		if str(g.get("club_id", "")) == home_id and home_id != "":
			hs += 1
		else:
			as_goals += 1
		var raw_name = g.get("player_name", null)
		var name := "" if raw_name == null else str(raw_name)
		if name == "":
			raw_name = g.get("detail", null)
			name = "" if raw_name == null else str(raw_name)
		out.append({"minute": int(g.get("minute", 0)), "club": str(g.get("club_id", "")),
			"home": hs, "away": as_goals, "player_id": str(g.get("player_id", "")),
			"player_name": name if name != "" else "Unknown",
			"own_goal": bool(g.get("_own", false))})
	return out


static func _decisive_goal(flow: Array, winner: String, home_id: String) -> Dictionary:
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


static func _trailed(flow: Array, winner: String, home_id: String) -> bool:
	if winner == "":
		return false
	for raw in flow:
		var row: Dictionary = raw
		var mine := int(row.get("home" if winner == home_id else "away", 0))
		var theirs := int(row.get("away" if winner == home_id else "home", 0))
		if mine < theirs:
			return true
	return false


static func _has_red(events: Array, club: String) -> bool:
	for raw in events:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		if str(e.get("club_id", "")) != club:
			continue
		if str(e.get("kind", "")) == "red" or int(e.get("second_yellow", 0)) == 1:
			return true
	return false


static func _hat_trick(goals: Array) -> Dictionary:
	var counts := {}
	var names := {}
	for raw in goals:
		var g: Dictionary = raw
		if bool(g.get("_own", false)):
			continue
		var pid := str(g.get("player_id", ""))
		if pid == "":
			continue
		counts[pid] = int(counts.get(pid, 0)) + 1
		names[pid] = str(g.get("player_name", ""))
	var best := ""
	for pid in counts.keys():
		if int(counts[pid]) >= 3 and (best == "" or int(counts[pid]) > int(counts[best])):
			best = str(pid)
	if best == "":
		return {}
	return {"player_id": best, "name": str(names.get(best, "")), "goals": int(counts[best])}


static func _second_points(table: Dictionary) -> int:
	var rows: Array = table.get("rows", [])
	if rows.size() < 2:
		return 0
	return int((rows[1] as Dictionary).get("points", 0))


static func _suffix(n: int) -> String:
	var t := n % 100
	if t >= 11 and t <= 13:
		return "th"
	match n % 10:
		1:
			return "st"
		2:
			return "nd"
		3:
			return "rd"
	return "th"
