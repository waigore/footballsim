class_name MatchStorylinesContext
extends RefCounted


const STREAK_MIN := 5


static func resolve_tier(competition_id: String, stored_tier: int) -> int:
	var pyramid := LeagueTiers.tier_of(competition_id) + 1
	if pyramid > 0:
		return pyramid
	return stored_tier if stored_tier > 0 else 0


static func load_context(max_date: String, fixtures: Array) -> Dictionary:
	var club_ids: Array = []
	for raw in fixtures:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			if club != "" and not club_ids.has(club):
				club_ids.append(club)
	var comps: Array = []
	for raw in fixtures:
		var comp := str((raw as Dictionary).get("competition_id", ""))
		if comp != "" and not comps.has(comp):
			comps.append(comp)
	var fixture_comps := comps.duplicate()
	var clubs := {}
	if not club_ids.is_empty():
		for row in PLDatabase.select_in(
				"SELECT id, competition_id, tier FROM club WHERE", "id", club_ids):
			var cid := str((row as Dictionary).get("competition_id", ""))
			var tier := resolve_tier(cid, int((row as Dictionary).get("tier", 0)))
			clubs[str((row as Dictionary)["id"])] = {
				"competition_id": cid, "tier": tier}
			if cid != "" and not comps.has(cid):
				comps.append(cid)
	var rules_by := {}
	for comp in comps:
		var row := PLRepository.shared().competition(str(comp))
		var parsed: Variant = row.get("rules", {})
		if parsed is String:
			parsed = JSON.parse_string(str(parsed))
		rules_by[str(comp)] = parsed if parsed is Dictionary else {}
	var tables := _tables(comps)
	var signed_in := {}
	var reps_by_comp := {}
	if not comps.is_empty():
		var placeholders := PackedStringArray()
		for i in range(comps.size()):
			placeholders.append("?")
		var sql := "SELECT c.id, c.competition_id, c.stub, "
		if PLDatabase.table_exists("club_finance"):
			sql += "COALESCE(f.reputation, 0) AS reputation FROM club c "
			sql += "LEFT JOIN club_finance f ON f.club_id = c.id "
		else:
			sql += "0 AS reputation FROM club c "
		sql += "WHERE c.competition_id IN (%s);" % ",".join(placeholders)
		for row in PLDatabase.rows(sql, comps):
			var comp := str((row as Dictionary).get("competition_id", ""))
			if not reps_by_comp.has(comp):
				reps_by_comp[comp] = []
			(reps_by_comp[comp] as Array).append(row)
			signed_in[str((row as Dictionary).get("id", ""))] = \
				int((row as Dictionary).get("reputation", 0))
	var reps := {}
	for club in club_ids:
		reps[club] = int(signed_in.get(club, 0))
	var pressure := _pressures(club_ids, clubs, tables, reps_by_comp, signed_in)
	var forms := _forms_for(club_ids, max_date)
	var stature := _stature(club_ids, fixture_comps, rules_by)
	var strength: Dictionary = stature.get("strength", {})
	for club in club_ids:
		if clubs.has(club):
			(clubs[club] as Dictionary)["strength"] = float(strength.get(club, 0.0))
	return {"clubs": clubs, "rules_by": rules_by, "tables": tables, "reps": reps,
		"pressure": pressure, "forms": forms, "uefa": stature.get("uefa", {}),
		"conmebol": stature.get("conmebol", {}), "afc": stature.get("afc", {})}


static func _stature(club_ids: Array, comps: Array, rules_by: Dictionary) -> Dictionary:
	var continental := false
	var confederations: Array = []
	for comp in comps:
		var cid := str(comp)
		var rules: Dictionary = rules_by.get(cid, {})
		var kind := str(rules.get("kind", ""))
		if kind == "":
			kind = CompetitionRules.kind(cid)
		if kind != "continental":
			continue
		continental = true
		var conf := CompetitionRules.confederation(cid)
		if conf != "" and not confederations.has(conf):
			confederations.append(conf)
	return MatchStorylinesStature.load(club_ids, continental, confederations)


static func _tables(comps: Array) -> Dictionary:
	var tables := {}
	if not PLDatabase.table_exists("league_table") or comps.is_empty():
		return tables
	var grouped := {}
	for row in PLDatabase.select_in(
			"SELECT t.club_id, t.competition_id, t.played, t.won, t.drawn, t.lost, "
			+ "t.gf, t.ga, t.points, c.name AS club_name FROM league_table t "
			+ "JOIN club c ON c.id = t.club_id WHERE", "t.competition_id", comps):
		var comp := str((row as Dictionary).get("competition_id", ""))
		if not grouped.has(comp):
			grouped[comp] = []
		(grouped[comp] as Array).append(row)
	for comp in grouped.keys():
		var rows: Array = grouped[comp]
		rows.sort_custom(LeagueStandings.rank_order(false, LeagueStandings.by_name))
		var positions := {}
		for i in range(rows.size()):
			(rows[i] as Dictionary)["position"] = i + 1
			positions[str((rows[i] as Dictionary).get("club_id", ""))] = rows[i]
		tables[comp] = {"rows": rows, "by_club": positions}
	return tables


static func _pressures(club_ids: Array, clubs: Dictionary, tables: Dictionary,
		reps_by_comp: Dictionary, signed_in: Dictionary) -> Dictionary:
	var out := {}
	for club in club_ids:
		var info: Dictionary = clubs.get(club, {})
		var comp := str(info.get("competition_id", ""))
		var table_obj: Dictionary = tables.get(comp, {})
		var table: Dictionary = (table_obj.get("by_club", {}) as Dictionary).get(club, {})
		var played := int(table.get("played", 0))
		if table.is_empty() or played < 6:
			out[club] = 0.0
			continue
		var rep := int(signed_in.get(club, 0))
		var target := 1
		for row in reps_by_comp.get(comp, []):
			if int((row as Dictionary).get("stub", 0)) == 0 \
					and int((row as Dictionary).get("reputation", 0)) > rep:
				target += 1
		var points := int(table.get("points", 0))
		var gd := int(table.get("gf", 0)) - int(table.get("ga", 0))
		var place := 1
		for row in table_obj.get("rows", []):
			if str((row as Dictionary).get("club_id", "")) == club:
				continue
			var rp := int((row as Dictionary).get("points", 0))
			var rgd := int((row as Dictionary).get("gf", 0)) \
				- int((row as Dictionary).get("ga", 0))
			if rp > points or (rp == points and rgd > gd) \
					or (rp == points and rgd == gd \
					and int((row as Dictionary).get("gf", 0)) > int(table.get("gf", 0))):
				place += 1
		var ppg := float(points) / float(maxi(played, 1))
		var target_ppg := clampf(2.45 - 0.095 * float(target - 1), 0.55, 2.45)
		out[club] = maxf(target_ppg - ppg, 0.0) + maxf(float(place - target), 0.0) * 0.06
	return out


static func _forms_for(club_ids: Array, max_date: String) -> Dictionary:
	var out := {}
	if club_ids.is_empty() or max_date == "":
		return out
	var marks := PackedStringArray()
	var bindings: Array = [max_date]
	for club in club_ids:
		marks.append("?")
		bindings.append(club)
	var list_marks := ",".join(marks)
	bindings.append_array(club_ids)
	var rows := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, home_goals, away_goals, kickoff, competition_id "
		+ "FROM league_fixture WHERE status = 'played' AND result_kind <> 'void' "
		+ "AND kickoff <= ? AND (home_club_id IN (" + list_marks + ") OR away_club_id IN ("
		+ list_marks + ")) AND stage = '' ORDER BY kickoff DESC, kickoff_time DESC, id DESC;",
		bindings)
	for raw in rows:
		var row: Dictionary = raw
		if CompetitionRules.kind(str(row.get("competition_id", ""))) != "league":
			continue
		var date := str(row.get("kickoff", "")).substr(0, 10)
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		var hg := int(row.get("home_goals", 0))
		var ag := int(row.get("away_goals", 0))
		_push_form(out, home, date, "W" if hg > ag else ("D" if hg == ag else "L"))
		_push_form(out, away, date, "W" if ag > hg else ("D" if ag == hg else "L"))
	return out


static func _push_form(out: Dictionary, club: String, date: String, mark: String) -> void:
	if club == "":
		return
	if not out.has(club):
		out[club] = []
	(out[club] as Array).append({"date": date, "mark": mark})


static func marks_before(forms: Dictionary, club: String, date: String) -> Array:
	var out: Array = []
	for raw in forms.get(club, []):
		var row: Dictionary = raw
		if date != "" and str(row.get("date", "")) >= date:
			continue
		out.append(str(row.get("mark", "")))
	return out


static func prefix_run(marks: Array, stop_mark: String) -> int:
	var count := 0
	for mark in marks:
		if str(mark) == stop_mark:
			break
		count += 1
	return count


static func best_streak(forms: Dictionary, home: String, away: String,
		date: String) -> Dictionary:
	var best := {"run": 0}
	for club in [home, away]:
		if str(club) == "":
			continue
		var marks := marks_before(forms, str(club), date)
		var unbeaten := prefix_run(marks, "L")
		if unbeaten >= STREAK_MIN and unbeaten > int(best.get("run", 0)):
			best = {"run": unbeaten, "streak_kind": "unbeaten", "run_club_name": str(club)}
		var winless := prefix_run(marks, "W")
		if winless >= STREAK_MIN and winless > int(best.get("run", 0)):
			best = {"run": winless, "streak_kind": "winless", "run_club_name": str(club)}
	if int(best.get("run", 0)) < STREAK_MIN:
		return {}
	return best
