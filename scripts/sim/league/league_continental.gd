class_name LeagueContinental
extends RefCounted


const UEFA := "UEFA"
const CONMEBOL := "CONMEBOL"
const AFC := "AFC"

const EUROPE_IDS := ["UCL", "UEL", "UECL"]
const CONMEBOL_IDS := ["LIB", "SUD", "REC"]
const AFC_IDS := ["ACLE", "ACL2"]


static func confederation_of(competition_id: String) -> String:
	if EUROPE_IDS.has(competition_id):
		return UEFA
	if CONMEBOL_IDS.has(competition_id):
		return CONMEBOL
	if AFC_IDS.has(competition_id):
		return AFC
	var rules := LeagueCup.rules(competition_id)
	return str(rules.get("confederation", ""))


static func is_continental(competition_id: String) -> bool:
	return LeagueCup.kind(competition_id) == "continental"


static func night_label(competition_id: String) -> String:
	var confederation := confederation_of(competition_id)
	if confederation == CONMEBOL or confederation == AFC:
		return confederation + " NIGHT"
	return UEFA + " NIGHT"


static func ids_of(confederation: String) -> Array:
	if confederation == CONMEBOL:
		return CONMEBOL_IDS.duplicate()
	if confederation == AFC:
		return AFC_IDS.duplicate()
	return EUROPE_IDS.duplicate()


static func active_ids(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in LeagueUefa.active_ids(save):
		if confederation_of(str(cid)) == UEFA:
			out.append(str(cid))
	for cid in LeagueConmebol.active_ids(save):
		if confederation_of(str(cid)) == CONMEBOL:
			out.append(str(cid))
	out.append_array(LeagueAfc.active_ids(save))
	return out


static func active_ids_of(save: LeagueSave, confederation: String) -> Array:
	var out: Array = []
	for cid in active_ids(save):
		if confederation_of(str(cid)) == confederation:
			out.append(str(cid))
	return out


static func detail_of(save: LeagueSave, competition_id: String) -> String:
	if save == null or competition_id == "":
		return "full"
	var confederation := confederation_of(competition_id)
	var region := "europe"
	if confederation == CONMEBOL:
		region = "south_america"
	elif confederation == AFC:
		region = "asia_oceania"
	return "full" if has_full_region(save, region) else "fast"


static func has_full_region(save: LeagueSave, region_id: String) -> bool:
	if save == null:
		return false
	for raw in save.full_actives():
		var country := LeagueTiers.country_of(str(raw))
		if country != "" and LeagueRegions.region_id(country) == region_id:
			return true
	return false


static func honours(save: LeagueSave) -> Array:
	var out: Array = LeagueEurope.honours(save)
	out.append_array(LeagueConmebol.honours(save))
	out.append_array(LeagueAfc.honours(save))
	return out


static func tonight(save: LeagueSave) -> Array:
	var out: Array = LeagueEurope.tonight(save)
	out.append_array(LeagueConmebol.tonight(save))
	out.append_array(LeagueAfc.tonight(save))
	return out


static func stage_label(competition_id: String) -> String:
	if confederation_of(competition_id) == CONMEBOL:
		return LeagueConmebol.stage_label(competition_id)
	if confederation_of(competition_id) == AFC:
		return LeagueAfc.stage_label(competition_id)
	return LeagueEurope.stage_label(competition_id)


static func table_fixture(fixture: Dictionary) -> bool:
	return LeagueAfc.is_table_fixture(fixture) \
		or LeagueConmebol.is_table_fixture(fixture) \
		or (is_continental(str(fixture.get("competition_id", ""))) \
			and str(fixture.get("stage", "")) == CompetitionRules.LEAGUE_STAGE)


static func tie_fixture(fixture: Dictionary) -> bool:
	return is_continental(str(fixture.get("competition_id", ""))) and not table_fixture(fixture)


static func next_night(save: LeagueSave, competition_id: String = "") -> String:
	if save == null:
		return ""
	var sql := "SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played'"
	var bindings: Array = []
	if competition_id != "":
		sql += " AND competition_id = ?"
		bindings.append(competition_id)
	var row := PLDatabase.row(sql + ";", bindings)
	if row.get("d", null) == null:
		return ""
	return str(row["d"])


static func tonight_for(save: LeagueSave, ids: Array) -> Array:
	if save == null:
		return []
	var out: Array = []
	var wanted: Array = []
	for cid in ids:
		if not wanted.has(str(cid)):
			wanted.append(str(cid))
	if wanted.is_empty():
		return out
	var marks := ",".join(PackedStringArray(wanted.map(func(x): return "?")))
	var binds: Array = wanted.duplicate()
	binds.append(save.current_date())
	var by_comp: Dictionary = {}
	for fx in PLDatabase.rows(
			"SELECT f.*, h.name AS home_name, h.abbr AS home_abbr, a.name AS away_name, "
			+ "a.abbr AS away_abbr FROM league_fixture f JOIN club h ON h.id = f.home_club_id "
			+ "JOIN club a ON a.id = f.away_club_id WHERE f.competition_id IN (" + marks
			+ ") AND f.kickoff = ? ORDER BY f.kickoff_time, f.id;", binds):
		var key := str((fx as Dictionary).get("competition_id", ""))
		var bucket: Array = by_comp.get(key, [])
		bucket.append(fx)
		by_comp[key] = bucket
	for cid in ids:
		for fx in (by_comp.get(str(cid), []) as Array):
			out.append(fx)
	return out


static func honours_for(save: LeagueSave, ids: Array, include_prize: bool) -> Array:
	var by_comp := {}
	var last_of := {}
	var wanted: Array = []
	var rounds_seen: Array = []
	for raw in ids:
		var competition_id := str(raw)
		if competition_id == "" or last_of.has(competition_id):
			continue
		var rounds := LeagueCup.rounds(competition_id)
		if rounds.is_empty():
			continue
		var last := str((rounds[rounds.size() - 1] as Dictionary).get("id", ""))
		if last == "":
			continue
		last_of[competition_id] = last
		wanted.append(competition_id)
		if not rounds_seen.has(last):
			rounds_seen.append(last)
	if not wanted.is_empty():
		var marks := ",".join(PackedStringArray(wanted.map(func(_cid): return "?")))
		var round_marks := ",".join(
			PackedStringArray(rounds_seen.map(func(_rid): return "?")))
		var binds: Array = wanted.duplicate()
		binds.append_array(rounds_seen)
		var ties := PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE competition_id IN (" + marks + ") "
			+ "AND round_id IN (" + round_marks + ") ORDER BY competition_id, tie_index;",
			binds)
		for raw in ties:
			var row: Dictionary = raw
			var key := str(row.get("competition_id", ""))
			if str(row.get("round_id", "")) != str(last_of.get(key, "")):
				continue
			if not by_comp.has(key):
				by_comp[key] = row
	var out: Array = []
	for raw in ids:
		var competition_id := str(raw)
		var tie: Dictionary = by_comp.get(competition_id, {})
		if tie.is_empty() or str(tie.get("winner_club_id", "")) == "":
			continue
		var winner := str(tie["winner_club_id"])
		var home := str(tie.get("home_club_id", ""))
		var runner := str(tie.get("away_club_id", "")) if winner == home \
			else str(tie.get("home_club_id", ""))
		var comp := PLRepository.shared().competition(competition_id)
		var row := {"id": competition_id,
			"name": str(comp.get("name", competition_id)),
			"short": str(comp.get("short_name", competition_id)),
			"winner": winner, "winner_name": LeagueUefa.club_name(winner),
			"runner_up": runner, "runner_up_name": LeagueUefa.club_name(runner),
			"home_goals": int(tie.get("home_goals", 0)), "away_goals": int(tie.get("away_goals", 0)),
			"pens_home": int(tie.get("pens_home", -1)), "pens_away": int(tie.get("pens_away", -1)),
			"extra_time": int(tie.get("extra_time", 0)) == 1,
			"winner_home": winner == home}
		if include_prize:
			row["prize"] = prize(winner, competition_id)
		out.append(row)
	return out


static func prize(club_id: String, competition_id: String) -> int:
	var row := PLDatabase.row(
		"SELECT COALESCE(SUM(amount), 0) AS total FROM club_ledger WHERE club_id = ? "
		+ "AND kind = 'prize' AND counterparty LIKE ?;", [club_id, competition_id + ":%"])
	return int(row.get("total", 0))


static func first_round(competition_id: String) -> String:
	var ids := CompetitionRules.round_ids(competition_id)
	return str(ids[0]) if not ids.is_empty() else ""


static func has_stage(competition_id: String, round_id: String, table_stage: String) -> bool:
	var key := "stage|" + competition_id + "|" + round_id
	var cached: Variant = LeagueTieQuietCache.lookup(key)
	if cached != null:
		return bool(cached)
	if LeagueCup.has_round(competition_id, round_id):
		LeagueTieQuietCache.put(key, true)
		return true
	if table_stage == "" or round_id != table_stage:
		LeagueTieQuietCache.put(key, false)
		return false
	var found := not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? AND stage = ? LIMIT 1;",
		[competition_id, round_id]).is_empty()
	LeagueTieQuietCache.put(key, found)
	return found


static func stage_complete(competition_id: String, round_id: String, table_stage: String) -> bool:
	if table_stage == "" or round_id != table_stage:
		return LeagueCup.round_complete(competition_id, round_id)
	var key := "stage_done|" + competition_id + "|" + round_id
	var cached: Variant = LeagueTieQuietCache.lookup(key)
	if cached != null:
		return bool(cached)
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, "
		+ "SUM(CASE WHEN status <> 'played' THEN 1 ELSE 0 END) AS open "
		+ "FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, round_id])
	var total := int(row.get("total", 0))
	var open := int(row.get("open", 0)) if row.get("open", null) != null else 0
	var complete := total > 0 and open == 0
	LeagueTieQuietCache.put(key, complete)
	return complete


static func stage_of(competition_id: String, table_stage: String) -> String:
	var last := ""
	for rid in CompetitionRules.round_ids(competition_id):
		var round_id := str(rid)
		if not has_stage(competition_id, round_id, table_stage):
			continue
		if not stage_complete(competition_id, round_id, table_stage):
			return round_id
		last = round_id
	return last


static func table_stage_alive(competition_id: String, stage: String) -> int:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM (SELECT home_club_id AS c FROM league_fixture "
		+ "WHERE competition_id = ? AND stage = ? UNION SELECT away_club_id FROM league_fixture "
		+ "WHERE competition_id = ? AND stage = ?);",
		[competition_id, stage, competition_id, stage])
	return int(row.get("n", 0))


static func alive_from_ties(competition_id: String, stage: String) -> int:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM (SELECT home_club_id AS c FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = ? UNION SELECT away_club_id FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = ?);",
		[competition_id, stage, competition_id, stage])
	return int(row.get("n", 0))


static func score_line(honour: Dictionary) -> String:
	var home := int(honour.get("home_goals", 0))
	var away := int(honour.get("away_goals", 0))
	var winner_home := bool(honour.get("winner_home", true))
	var line := "%d–%d" % [home, away]
	if not winner_home:
		line = "%d–%d" % [away, home]
	if int(honour.get("pens_home", -1)) >= 0:
		var pens_home := int(honour.get("pens_home", 0))
		var pens_away := int(honour.get("pens_away", 0))
		var won: int = pens_home if winner_home else pens_away
		var lost: int = pens_away if winner_home else pens_home
		line += " · %d–%d PENS" % [won, lost]
	elif bool(honour.get("extra_time", false)):
		line += " · AET"
	return line
