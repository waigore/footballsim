class_name MatchNarrativeContext
extends RefCounted


static func build(home_id: String, away_id: String, fixture: Dictionary,
		season: Object, sides: Dictionary = {}) -> Dictionary:
	var home := TeamData.get_team(home_id)
	var away := TeamData.get_team(away_id)
	var billing := MatchBilling.new()
	billing.bind_fixture(home_id, fixture, away_id)
	if billing.friendly or not _live(season) or home.is_empty() or away.is_empty():
		return exhibition(home_id, away_id, home, away)
	var cid := str(fixture.get("competition_id", ""))
	if cid == "":
		cid = billing.competition_id
	var stage := str(fixture.get("stage", ""))
	var kind := CompetitionRules.kind(cid)
	var league := kind == "league"
	var league_stage := league \
		or (CompetitionRules.is_continental(cid) and stage == CompetitionRules.LEAGUE_STAGE)
	var knockout := stage != "" and not league_stage
	var matchday := billing.matchday
	var date := str(fixture.get("kickoff", "")).substr(0, 10)
	var rules := CompetitionRules.rules(cid)
	var home_short := str(home.get("short", home.get("abbr", home_id)))
	var away_short := str(away.get("short", away.get("abbr", away_id)))
	var home_abbr := str(home.get("abbr", home_short))
	var away_abbr := str(away.get("abbr", away_short))
	var lineup: Dictionary = _lineups(sides, home_id, away_id, home_short, away_short)
	var facts: Dictionary = _facts(season, fixture, billing, cid, home_id, away_id, home,
		away, date, matchday, league_stage, lineup)
	_enrich(lineup["all"], facts["scoring"], facts["form"], facts["reunions"],
		facts["discipline"], league, matchday)
	var maps: Dictionary = _maps(lineup["all"], facts["scoring"], facts["discipline"])
	var places: Array = _positions(facts["table"], home_id, away_id)
	var aggregate: Dictionary = facts["aggregate"]
	var ctx := {
		"friendly": false,
		"competition_id": cid,
		"competition_kind": kind,
		"league": league,
		"league_stage": league_stage,
		"knockout": knockout,
		"stage": stage,
		"final": _final_flag(aggregate, cid, stage),
		"matchday": matchday,
		"date": date,
		"home_id": home_id, "away_id": away_id,
		"home_name": str(home.get("name", home_id)),
		"away_name": str(away.get("name", away_id)),
		"home_short": home_short, "away_short": away_short,
		"home_abbr": home_abbr, "away_abbr": away_abbr,
		"derby": MatchStorylines.is_derby(home_id, away_id),
		"table": facts["table"],
		"home_position": int(places[0]), "away_position": int(places[1]),
		"aggregate": aggregate,
		"streaks": facts["streaks"],
		"pressure": facts["pressure"],
		"scoring": facts["scoring"],
		"squad_by_key": maps["squad"],
		"race_totals": maps["race"],
		"reunion_by_key": maps["reunion_by_key"],
		"discipline": maps["names"],
		"cutoffs": facts["discipline"].get("cutoffs", []),
		"last_matchday": int(facts["discipline"].get("last", 0)),
		"win_points": int(rules.get("win_points", 3)),
		"draw_points": int(rules.get("draw_points", 1)),
		"relegation_places": int(rules.get("relegation_places", 0)),
		"milestones": MatchNarrativeLines.MILESTONES,
		"home_starters": lineup["home"], "away_starters": lineup["away"],
		"giant_killing": _giant_killing(date, fixture),
	}
	MatchNarrativeLines.apply(ctx)
	return ctx


static func _lineups(sides: Dictionary, home_id: String, away_id: String,
		home_short: String, away_short: String) -> Dictionary:
	var home_out := _out_ids(sides.get("home_absences", []))
	var away_out := _out_ids(sides.get("away_absences", []))
	var home_players := _xi_entries(sides.get("home_xi", []), home_id, home_short,
		home_out, str(sides.get("home_stand_in", "")))
	var away_players := _xi_entries(sides.get("away_xi", []), away_id, away_short,
		away_out, str(sides.get("away_stand_in", "")))
	var all: Array = []
	all.append_array(home_players)
	all.append_array(away_players)
	var home_ids: Array = []
	var away_ids: Array = []
	_collect_ids(home_players, home_ids)
	_collect_ids(away_players, away_ids)
	var all_ids: Array = []
	all_ids.append_array(home_ids)
	all_ids.append_array(away_ids)
	return {"home": home_players, "away": away_players, "all": all,
		"home_ids": home_ids, "away_ids": away_ids, "all_ids": all_ids}


static func _facts(season: Object, fixture: Dictionary, billing: MatchBilling, cid: String,
		home_id: String, away_id: String, home: Dictionary, away: Dictionary,
		date: String, matchday: int, league_stage: bool, lineup: Dictionary) -> Dictionary:
	var all_ids: Array = lineup["all_ids"]
	var home_abbr := str(home.get("abbr", home_id))
	var away_abbr := str(away.get("abbr", away_id))
	var table := MatchNarrativeFacts.load_table(season, cid) if league_stage else {}
	return {
		"table": table,
		"aggregate": MatchNarrativeFacts.load_tie(fixture, billing, home_id, away_id),
		"streaks": MatchNarrativeFacts.load_streaks(home_id, away_id,
			str(home.get("competition_id", "")), str(away.get("competition_id", "")), date),
		"pressure": MatchNarrativeFacts.load_pressure(home_id, away_id, home, away, date),
		"scoring": MatchNarrativeFacts.load_scoring(cid),
		"form": MatchNarrativeFacts.load_form(all_ids),
		"reunions": MatchNarrativeFacts.load_reunions(lineup["home_ids"], lineup["away_ids"],
			home_id, away_id, home_abbr, away_abbr, str(home.get("name", home_id)),
			str(away.get("name", away_id))),
		"discipline": MatchNarrativeFacts.load_discipline(cid, all_ids, matchday),
	}


static func _positions(table: Dictionary, home_id: String, away_id: String) -> Array:
	var by_club: Dictionary = table.get("by_club", {})
	return [int((by_club.get(home_id, {}) as Dictionary).get("position", 0)),
		int((by_club.get(away_id, {}) as Dictionary).get("position", 0))]


static func _giant_killing(date: String, fixture: Dictionary) -> Dictionary:
	var id := str(fixture.get("id", ""))
	if date == "" or id == "":
		return {}
	var stories := MatchStorylines.day(date)
	var entries: Dictionary = stories.get("entries", {})
	var entry: Dictionary = entries.get(id, {})
	if str(entry.get("tag", "")) != "GIANT-KILLING":
		return {}
	var raw: Variant = entry.get("facts", {})
	return raw if raw is Dictionary else {}


static func _final_flag(aggregate: Dictionary, cid: String, stage: String) -> bool:
	if not aggregate.is_empty():
		return bool(aggregate.get("final", false))
	if stage == "":
		return false
	var rule := CompetitionRules.round_rule(cid, stage)
	return stage.to_upper() in ["F", "FINAL"] \
		or str(rule.get("name", "")).to_lower() == "final"


static func _maps(all: Array, scoring: Dictionary, discipline: Dictionary) -> Dictionary:
	var squad := {}
	var race := {}
	for raw in all:
		var entry: Dictionary = raw
		var name := str(entry.get("name", ""))
		if name == "" or str(entry.get("player_id", "")) == "":
			continue
		var key := _key(str(entry.get("team_short", "")), name)
		if not squad.has(key):
			squad[key] = {"player_id": str(entry["player_id"]), "name": name,
				"team_short": str(entry.get("team_short", "")),
				"goals": int(entry.get("goals", 0)),
				"assists": int(entry.get("assists", 0)),
				"reunion": entry.get("reunion", {})}
		if not race.has(key):
			race[key] = int(entry.get("goals", 0))
	for raw in scoring.get("ranked", []):
		var item: Dictionary = raw
		var key := _key(str(item.get("team_abbr", "")), str(item.get("name", "")))
		if key != "" and not race.has(key):
			race[key] = int(item.get("goals", 0))
	var reunion_by_key := {}
	var names := {}
	var ambiguous := {}
	for raw in all:
		var entry: Dictionary = raw
		var name := str(entry.get("name", ""))
		if name == "":
			continue
		if not (entry.get("reunion", {}) as Dictionary).is_empty():
			reunion_by_key[_key(str(entry.get("team_short", "")), name)] = entry["reunion"]
		if ambiguous.has(name):
			continue
		if names.has(name):
			names.erase(name)
			ambiguous[name] = true
			continue
		var row: Dictionary = (discipline.get("rows", {}) as Dictionary).get(
			str(entry.get("player_id", "")), {})
		names[name] = {"player_id": str(entry.get("player_id", "")),
			"yellows": int(row.get("yellows", 0)),
			"yellow_mark": int(row.get("yellow_mark", 0)),
			"club_id": str(entry.get("club_id", "")),
			"team_short": str(entry.get("team_short", ""))}
	return {"squad": squad, "race": race, "reunion_by_key": reunion_by_key,
		"names": names}


static func exhibition(home_id: String, away_id: String, home: Dictionary,
		away: Dictionary) -> Dictionary:
	return {
		"friendly": true,
		"competition_id": "", "competition_kind": "", "league": false,
		"league_stage": false, "knockout": false, "stage": "", "final": false,
		"matchday": 0, "date": "",
		"home_id": home_id, "away_id": away_id,
		"home_name": str(home.get("name", home_id)),
		"away_name": str(away.get("name", away_id)),
		"home_short": str(home.get("short", home.get("abbr", home_id))),
		"away_short": str(away.get("short", home.get("abbr", away_id))),
		"home_abbr": str(home.get("abbr", home_id)),
		"away_abbr": str(away.get("abbr", away_id)),
		"derby": false,
		"table": {"rows": [], "by_club": {}, "wins_first": false, "competition_id": ""},
		"home_position": 0, "away_position": 0,
		"aggregate": {},
		"streaks": {"home": {}, "away": {}},
		"pressure": {"home": {}, "away": {}},
		"scoring": {"players": {}, "ranked": [], "leader": {}, "clear": 0},
		"squad_by_key": {}, "race_totals": {}, "reunion_by_key": {},
		"discipline": {}, "cutoffs": [], "last_matchday": 0,
		"win_points": 3, "draw_points": 1, "relegation_places": 0,
		"milestones": MatchNarrativeLines.MILESTONES,
		"home_starters": [], "away_starters": [],
		"news_tag": "", "news_detail": "", "stakes_line": "", "subplots": [],
		"giant_killing": {},
	}


static func _live(season: Object) -> bool:
	if season == null:
		return false
	return season.get("save") != null and season.get("record") != null


static func _out_ids(rows: Array) -> Dictionary:
	var out := {}
	for raw in rows:
		var r: Dictionary = raw
		var id := str(r.get("player_id", r.get("id", "")))
		if id != "":
			out[id] = true
	return out


static func _xi_entries(xi: Array, club_id: String, team_short: String,
		out_ids: Dictionary, stand_in: String) -> Array:
	var out: Array = []
	for raw in xi:
		var p: Dictionary = raw
		var pid := str(p.get("id", ""))
		var name := str(p.get("name", ""))
		if pid == "" and name == "":
			continue
		out.append({
			"player_id": pid, "name": name, "club_id": club_id,
			"team_short": team_short,
			"eligible": pid != "" and not out_ids.has(pid) and name != stand_in,
			"goals": 0, "assists": 0, "hot_last5": 0, "reunion": {}, "tightrope": {},
		})
	return out


static func _collect_ids(entries: Array, out: Array) -> void:
	for raw in entries:
		var id := str((raw as Dictionary).get("player_id", ""))
		if id != "" and not out.has(id):
			out.append(id)


static func _enrich(entries: Array, scoring: Dictionary, form: Dictionary,
		reunions: Dictionary, discipline: Dictionary, league: bool, matchday: int) -> void:
	var players: Dictionary = scoring.get("players", {})
	var rows: Dictionary = discipline.get("rows", {})
	var last := int(discipline.get("last", 0))
	for raw in entries:
		var entry: Dictionary = raw
		var pid := str(entry.get("player_id", ""))
		var stat: Dictionary = players.get(pid, {})
		entry["goals"] = int(stat.get("goals", 0))
		entry["assists"] = int(stat.get("assists", 0))
		entry["hot_last5"] = int((form.get(pid, {}) as Dictionary).get("goals_last5", 0))
		entry["reunion"] = reunions.get(pid, {})
		if not league:
			continue
		var row: Dictionary = rows.get(pid, {})
		var yellows := int(row.get("yellows", 0))
		var mark := int(row.get("yellow_mark", 0))
		var tight := YellowCards.tightrope(yellows, mark, matchday, last)
		if not tight.is_empty():
			entry["tightrope"] = tight


static func _key(team_short: String, name: String) -> String:
	if team_short == "" or name == "":
		return ""
	return "%s|%s" % [team_short.to_upper(), name]
