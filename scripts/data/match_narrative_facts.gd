class_name MatchNarrativeFacts
extends RefCounted


const STREAK_MIN := 5
const HOT_FORM_MIN := 3
const FORM_WINDOW := 5
const CLEAR_LEAD_MIN := 0


static func _placeholders(count: int) -> String:
	var parts := PackedStringArray()
	for _i in range(count):
		parts.append("?")
	return ",".join(parts)


static func load_table(season: Object, competition_id: String) -> Dictionary:
	var out := {"rows": [], "by_club": {}, "competition_id": competition_id,
		"wins_first": false}
	if season == null or competition_id == "":
		return out
	var record: Variant = season.get("record")
	if record == null:
		return out
	var wins_first := LeagueStandings.wins_before_gd(competition_id)
	out["wins_first"] = wins_first
	var recorded: Array = record.standings.table(competition_id)
	var rows: Array = []
	var by_club := {}
	for raw in recorded:
		var r: Dictionary = raw
		var row := {
			"club_id": str(r.get("club_id", "")),
			"club_name": str(r.get("club_name", r.get("name", ""))),
			"club_abbr": str(r.get("club_abbr", "")),
			"played": int(r.get("played", 0)),
			"won": int(r.get("won", 0)),
			"drawn": int(r.get("drawn", 0)),
			"lost": int(r.get("lost", 0)),
			"gf": int(r.get("gf", 0)),
			"ga": int(r.get("ga", 0)),
			"points": int(r.get("points", 0)),
			"position": int(r.get("position", 0)),
		}
		rows.append(row)
		by_club[str(row["club_id"])] = row
	out["rows"] = rows
	out["by_club"] = by_club
	return out


static func load_tie(fixture: Dictionary, billing: MatchBilling, home_id: String,
		away_id: String) -> Dictionary:
	var cid := str(fixture.get("competition_id", ""))
	var stage := str(fixture.get("stage", ""))
	if cid == "" or stage == "":
		return {}
	if not (CompetitionRules.is_cup(cid) or CompetitionRules.is_continental(cid)):
		return {}
	if CompetitionRules.is_continental(cid) and stage == CompetitionRules.LEAGUE_STAGE:
		return {}
	var fixture_id := str(fixture.get("id", ""))
	var parts := fixture_id.split("-")
	if parts.size() < 2 or not parts[parts.size() - 2].is_valid_int():
		return {}
	var tie_index := int(parts[parts.size() - 2])
	var tie := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
		[cid, stage, tie_index])
	if tie.is_empty():
		return {}
	var leg := int(fixture.get("leg", 1))
	var legs := int(billing.legs)
	if legs <= 0:
		legs = maxi(leg, 1)
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var tie_home_team := TeamData.get_team(tie_home)
	var tie_away_team := TeamData.get_team(tie_away)
	var home_goals := int(tie.get("home_goals", 0))
	var away_goals := int(tie.get("away_goals", 0))
	var rule := CompetitionRules.round_rule(cid, stage)
	var round_name := str(rule.get("name", "")).to_lower()
	var final := stage.to_upper() in ["F", "FINAL"] or round_name == "final"
	var has_aggregate := legs > 1 or leg > 1 or home_goals > 0 or away_goals > 0
	return {
		"tie_index": tie_index,
		"tie_home": tie_home, "tie_away": tie_away,
		"tie_home_name": str(tie_home_team.get("name", tie_home)),
		"tie_away_name": str(tie_away_team.get("name", tie_away)),
		"tie_home_abbr": str(tie_home_team.get("abbr", tie_home)),
		"tie_away_abbr": str(tie_away_team.get("abbr", tie_away)),
		"home_goals": home_goals, "away_goals": away_goals,
		"leg": leg, "legs": legs,
		"level": home_goals == away_goals,
		"has_aggregate": has_aggregate,
		"fixture_home": home_id, "fixture_away": away_id,
		"final": final,
	}


static func load_streaks(home_id: String, away_id: String, home_comp: String,
		away_comp: String, date: String) -> Dictionary:
	var out := {"home": {}, "away": {}}
	if date == "" or home_id == "" or away_id == "":
		return out
	var comps: Array = []
	for pair in [[home_comp, home_id], [away_comp, away_id]]:
		var comp := str(pair[0])
		if comp != "" and CompetitionRules.kind(comp) == "league" and not comps.has(comp):
			comps.append(comp)
	if comps.is_empty():
		return out
	var marks := _placeholders(comps.size())
	var sql := ("SELECT competition_id, home_club_id, away_club_id, home_goals, away_goals "
		+ "FROM league_fixture WHERE status = 'played' AND result_kind <> 'void' "
		+ "AND stage = '' AND kickoff <= ? AND competition_id IN (" + marks + ") "
		+ "AND (home_club_id IN (?, ?) OR away_club_id IN (?, ?)) "
		+ "ORDER BY kickoff ASC, kickoff_time ASC, id ASC;")
	var binds: Array = [date]
	binds.append_array(comps)
	binds.append_array([home_id, away_id, home_id, away_id])
	var marks_by := {home_id: []}
	if away_id != home_id:
		marks_by[away_id] = []
	var comp_by := {home_id: home_comp, away_id: away_comp}
	for raw in PLDatabase.rows(sql, binds):
		var r: Dictionary = raw
		var comp := str(r.get("competition_id", ""))
		var h := str(r.get("home_club_id", ""))
		var a := str(r.get("away_club_id", ""))
		var hg := int(r.get("home_goals", 0))
		var ag := int(r.get("away_goals", 0))
		if marks_by.has(h) and comp == str(comp_by.get(h, "")):
			(marks_by[h] as Array).append("W" if hg > ag else ("D" if hg == ag else "L"))
		if marks_by.has(a) and comp == str(comp_by.get(a, "")):
			(marks_by[a] as Array).append("W" if ag > hg else ("D" if ag == hg else "L"))
	for key in ["home", "away"]:
		var club := home_id if key == "home" else away_id
		var streak := _trailing(marks_by.get(club, []))
		if streak.is_empty():
			continue
		var team := TeamData.get_team(club)
		streak["club_id"] = club
		streak["club_name"] = str(team.get("name", club))
		streak["club_abbr"] = str(team.get("abbr", club))
		out[key] = streak
	return out


static func _trailing(marks: Array) -> Dictionary:
	if marks.is_empty():
		return {}
	var unbeaten := 0
	for i in range(marks.size() - 1, -1, -1):
		if str(marks[i]) == "L":
			break
		unbeaten += 1
	var winless := 0
	for i in range(marks.size() - 1, -1, -1):
		if str(marks[i]) == "W":
			break
		winless += 1
	var best := 0
	var kind := ""
	if unbeaten >= STREAK_MIN:
		best = unbeaten
		kind = "unbeaten"
	if winless >= STREAK_MIN and winless > best:
		best = winless
		kind = "winless"
	if kind == "":
		return {}
	return {"kind": kind, "run": best}


static func load_pressure(home_id: String, away_id: String, home_team: Dictionary,
		away_team: Dictionary, date: String) -> Dictionary:
	var out := {"home": {}, "away": {}}
	if home_id == "" or away_id == "":
		return out
	var ids: Array = [home_id]
	if away_id != home_id:
		ids.append(away_id)
	var details := JobPressure.batch(ids)
	var seats := {}
	if PLDatabase.table_exists("club_seat"):
		for raw in PLDatabase.select_in(
				"SELECT club_id, state, board_patience, appointed_on FROM club_seat WHERE",
				"club_id", ids, ";"):
			var r: Dictionary = raw
			seats[str(r.get("club_id", ""))] = r
	for key in ["home", "away"]:
		var club := home_id if key == "home" else away_id
		var team: Dictionary = home_team if key == "home" else away_team
		var detail: Dictionary = details.get(club, {})
		var seat: Dictionary = seats.get(club, {})
		var pressure := float(detail.get("pressure", 0.0))
		var played := int(detail.get("played", 0))
		out[key] = {
			"club_id": club,
			"club_name": str(team.get("name", club)),
			"club_abbr": str(team.get("abbr", club)),
			"manager": str(team.get("manager", "")),
			"pressure": pressure,
			"played": played,
			"band": JobPressure.band_for(seat, pressure, played, date),
		}
	return out


static func load_scoring(competition_id: String) -> Dictionary:
	var out := {"players": {}, "ranked": [], "leader": {}, "clear": 0}
	if competition_id == "" or not PLDatabase.table_exists("league_player_stat"):
		return out
	var rows := PLDatabase.rows(
		"SELECT s.player_id, s.club_id, s.goals, s.assists, p.name AS player_name, "
		+ "c.name AS club_name, c.abbr AS club_abbr FROM league_player_stat s "
		+ "JOIN player p ON p.id = s.player_id JOIN club c ON c.id = s.club_id "
		+ "WHERE s.competition_id = ? AND s.goals > 0;", [competition_id])
	var ranked: Array = []
	var by_id := {}
	for raw in rows:
		var r: Dictionary = raw
		var item := {
			"player_id": str(r.get("player_id", "")),
			"name": str(r.get("player_name", "")),
			"club_id": str(r.get("club_id", "")),
			"club_name": str(r.get("club_name", "")),
			"team_abbr": str(r.get("club_abbr", "")),
			"goals": int(r.get("goals", 0)),
			"assists": int(r.get("assists", 0)),
		}
		ranked.append(item)
		by_id[str(item["player_id"])] = item
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("goals", 0)) != int(b.get("goals", 0)):
			return int(a.get("goals", 0)) > int(b.get("goals", 0))
		if int(a.get("assists", 0)) != int(b.get("assists", 0)):
			return int(a.get("assists", 0)) > int(b.get("assists", 0))
		return str(a.get("name", "")) < str(b.get("name", "")))
	out["ranked"] = ranked
	out["players"] = by_id
	if not ranked.is_empty():
		var leader: Dictionary = ranked[0]
		var second := int((ranked[1] as Dictionary).get("goals", 0)) if ranked.size() > 1 else 0
		out["leader"] = leader
		out["clear"] = int(leader.get("goals", 0)) - second
	return out


static func load_form(player_ids: Array, limit: int = FORM_WINDOW) -> Dictionary:
	var out := {}
	if player_ids.is_empty() or not PLDatabase.table_exists("player_form"):
		return out
	var rows := PLDatabase.select_in(
		"SELECT player_id, goals FROM player_form WHERE", "player_id", player_ids,
		" ORDER BY kickoff ASC, fixture_id ASC;")
	var per: Dictionary = {}
	for raw in rows:
		var r: Dictionary = raw
		var pid := str(r.get("player_id", ""))
		if not per.has(pid):
			per[pid] = []
		(per[pid] as Array).append(int(r.get("goals", 0)))
	for pid in player_ids:
		var goals: Array = per.get(str(pid), [])
		var take := goals.slice(maxi(goals.size() - limit, 0), goals.size())
		var total := 0
		for value in take:
			total += int(value)
		if total >= HOT_FORM_MIN:
			out[str(pid)] = {"goals_last5": total}
	return out


static func load_reunions(home_ids: Array, away_ids: Array, home_id: String,
		away_id: String, home_abbr: String, away_abbr: String,
		home_name: String, away_name: String) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_history"):
		return out
	var ids: Array = []
	ids.append_array(home_ids)
	ids.append_array(away_ids)
	if ids.is_empty():
		return out
	var rows := PLDatabase.select_in(
		"SELECT player_id, club_id FROM player_history WHERE", "player_id", ids,
		" AND kind = 'spell';")
	var former: Dictionary = {}
	for raw in rows:
		var r: Dictionary = raw
		var pid := str(r.get("player_id", ""))
		if not former.has(pid):
			former[pid] = {}
		(former[pid] as Dictionary)[str(r.get("club_id", ""))] = true
	for raw in home_ids:
		var pid := str(raw)
		if (former.get(pid, {}) as Dictionary).has(away_id):
			out[pid] = {"former_club_id": away_id, "former_club_name": away_name,
				"former_club_abbr": away_abbr}
	for raw in away_ids:
		var pid := str(raw)
		if (former.get(pid, {}) as Dictionary).has(home_id):
			out[pid] = {"former_club_id": home_id, "former_club_name": home_name,
				"former_club_abbr": home_abbr}
	return out


static func load_discipline(competition_id: String, player_ids: Array,
		matchday: int) -> Dictionary:
	var out := {"cutoffs": [], "rows": {}, "last": 0, "matchday": matchday,
		"league": false}
	if competition_id == "" or CompetitionRules.kind(competition_id) != "league":
		return out
	out["league"] = true
	var last := YellowCards.last_matchday(competition_id)
	out["last"] = last
	out["cutoffs"] = YellowCards.cutoffs_for(last)
	var wanted := {}
	for raw in player_ids:
		wanted[str(raw)] = true
	if PLDatabase.table_exists("league_discipline"):
		for raw in PLDatabase.rows(
				"SELECT player_id, yellows, yellow_mark FROM league_discipline "
				+ "WHERE competition_id = ?;", [competition_id]):
			var r: Dictionary = raw
			var pid := str(r.get("player_id", ""))
			if not wanted.has(pid):
				continue
			(out["rows"] as Dictionary)[pid] = {
				"yellows": int(r.get("yellows", 0)),
				"yellow_mark": int(r.get("yellow_mark", 0)),
			}
	return out
