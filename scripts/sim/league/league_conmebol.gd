class_name LeagueConmebol
extends RefCounted


const IDS := ["LIB", "SUD", "REC"]
const GROUP_STAGE := "GS"
const QUALIFYING := ["F1", "F2", "F3"]
const KNOCKOUT := ["KOPO", "R16", "QF", "SF", "F"]


static func active_ids(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("conmebol", "off")) != "on":
		return []
	var out: Array = []
	for cid in IDS:
		if PLRepository.shared().competition_kind(cid) == "continental":
			out.append(cid)
	return out


static func runs(save: LeagueSave) -> bool:
	return not active_ids(save).is_empty()


static func available() -> bool:
	return not PLRepository.shared().competition("LIB").is_empty()


static func rounds(competition_id: String) -> Array:
	return LeagueCup.rounds(competition_id)


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	return LeagueCup.round_rule(competition_id, round_id)


static func round_ids(competition_id: String) -> Array:
	var out: Array = []
	for row in rounds(competition_id):
		out.append(str((row as Dictionary).get("id", "")))
	return out


static func first_round(competition_id: String) -> String:
	var ids := round_ids(competition_id)
	return str(ids[0]) if not ids.is_empty() else ""


static func group_stage(competition_id: String) -> Dictionary:
	var data: Variant = LeagueCup.rules(competition_id).get("group_stage", {})
	return data if data is Dictionary else {}


static func group_count(competition_id: String) -> int:
	return int(group_stage(competition_id).get("groups", 8))


static func group_size(competition_id: String) -> int:
	return int(group_stage(competition_id).get("size", 4))


static func entrants(competition_id: String, round_id: String) -> Array:
	return LeagueCup.entrants(competition_id, round_id)


static func has_stage(competition_id: String, round_id: String) -> bool:
	if LeagueCup.has_round(competition_id, round_id):
		return true
	if round_id != GROUP_STAGE:
		return false
	return not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? AND stage = ? LIMIT 1;",
		[competition_id, GROUP_STAGE]).is_empty()


static func stage_complete(competition_id: String, round_id: String) -> bool:
	return LeagueCup.round_complete(competition_id, round_id)


static func stage_of(competition_id: String) -> String:
	var last := ""
	for rid in round_ids(competition_id):
		var round_id := str(rid)
		if not has_stage(competition_id, round_id):
			continue
		if not stage_complete(competition_id, round_id):
			return round_id
		last = round_id
	return last


static func badge(round_id: String) -> String:
	return str(LeagueEurope.BADGE.get(round_id, round_id))


static func stage_label(competition_id: String) -> String:
	var stage := stage_of(competition_id)
	if stage == "":
		return "NOT DRAWN"
	if stage_complete(competition_id, stage):
		return badge(stage) + " · COMPLETE"
	return badge(stage)


static func alive(competition_id: String) -> int:
	var stage := stage_of(competition_id)
	if stage == "":
		return 0
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM (SELECT home_club_id AS c FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = ? UNION SELECT away_club_id FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = ?);",
		[competition_id, stage, competition_id, stage])
	return int(row.get("n", 0))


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


static func card(save: LeagueSave, competition_id: String) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	return {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"stage": stage_label(competition_id),
		"alive": alive(competition_id),
		"next": next_night(save, competition_id),
	}


static func tonight(save: LeagueSave) -> Array:
	if save == null:
		return []
	var out: Array = []
	for cid in active_ids(save):
		for fx in PLDatabase.rows(
				"SELECT f.*, h.name AS home_name, h.abbr AS home_abbr, a.name AS away_name, "
				+ "a.abbr AS away_abbr FROM league_fixture f JOIN club h ON h.id = f.home_club_id "
				+ "JOIN club a ON a.id = f.away_club_id WHERE f.competition_id = ? AND f.kickoff = ? "
				+ "ORDER BY f.kickoff_time, f.id;", [str(cid), save.current_date()]):
			out.append(fx)
	return out


static func honours(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in active_ids(save):
		var competition_id := str(cid)
		var tie := LeagueCupState.final(competition_id)
		if tie.is_empty() or str(tie.get("winner_club_id", "")) == "":
			continue
		var winner := str(tie["winner_club_id"])
		var home := str(tie.get("home_club_id", ""))
		var runner := str(tie.get("away_club_id", "")) if winner == home \
			else str(tie.get("home_club_id", ""))
		var comp := PLRepository.shared().competition(competition_id)
		out.append({"id": competition_id,
			"name": str(comp.get("name", competition_id)),
			"short": str(comp.get("short_name", competition_id)),
			"winner": winner, "winner_name": LeagueUefa.club_name(winner),
			"runner_up": runner, "runner_up_name": LeagueUefa.club_name(runner),
			"home_goals": int(tie.get("home_goals", 0)), "away_goals": int(tie.get("away_goals", 0)),
			"pens_home": int(tie.get("pens_home", -1)), "pens_away": int(tie.get("pens_away", -1)),
			"extra_time": int(tie.get("extra_time", 0)) == 1,
			"winner_home": winner == home})
	return out
