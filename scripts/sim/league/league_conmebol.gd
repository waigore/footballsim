class_name LeagueConmebol
extends RefCounted


const IDS := ["LIB", "SUD", "REC"]
const GROUP_STAGE := "GS"
const QUALIFYING := ["F1", "F2", "F3"]
const KNOCKOUT := ["KOPO", "R16", "QF", "SF", "F"]


static func active_ids(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("conmebol", "off")) != "on":
		return []
	if not LeagueContinental.has_full_region(save, "south_america"):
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
	return CompetitionRules.rounds(competition_id)


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	return CompetitionRules.round_rule(competition_id, round_id)


static func round_ids(competition_id: String) -> Array:
	return CompetitionRules.round_ids(competition_id)


static func first_round(competition_id: String) -> String:
	var ids := round_ids(competition_id)
	return str(ids[0]) if not ids.is_empty() else ""


static func table_stage(competition_id: String) -> String:
	return GROUP_STAGE if IDS.has(competition_id) and competition_id != "REC" else ""


static func is_table_fixture(fixture: Dictionary) -> bool:
	var cid := str(fixture.get("competition_id", ""))
	return table_stage(cid) != "" and str(fixture.get("stage", "")) == table_stage(cid)


static func group_stage(competition_id: String) -> Dictionary:
	var data: Variant = LeagueCup.rules(competition_id).get("group_stage", {})
	return data if data is Dictionary else {}


static func group_count(competition_id: String) -> int:
	return int(group_stage(competition_id).get("groups", 8))


static func group_size(competition_id: String) -> int:
	return int(group_stage(competition_id).get("size", 4))


static func entrants(competition_id: String, round_id: String) -> Array:
	return LeagueCup.entrants(competition_id, round_id)


static func drops(competition_id: String, round_id: String) -> Array:
	return CompetitionRules.drops(competition_id, round_id)


static func has_stage(competition_id: String, round_id: String) -> bool:
	var key := "stage|" + competition_id + "|" + round_id
	var cached: Variant = LeagueTieQuietCache.lookup(key)
	if cached != null:
		return bool(cached)
	if LeagueCup.has_round(competition_id, round_id):
		LeagueTieQuietCache.put(key, true)
		return true
	if round_id != GROUP_STAGE:
		LeagueTieQuietCache.put(key, false)
		return false
	var found := not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? AND stage = ? LIMIT 1;",
		[competition_id, GROUP_STAGE]).is_empty()
	LeagueTieQuietCache.put(key, found)
	return found


static func stage_complete(competition_id: String, round_id: String) -> bool:
	if round_id == GROUP_STAGE:
		var key := "stage_done|" + competition_id + "|" + round_id
		var cached: Variant = LeagueTieQuietCache.lookup(key)
		if cached != null:
			return bool(cached)
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS total, "
			+ "SUM(CASE WHEN status <> 'played' THEN 1 ELSE 0 END) AS open "
			+ "FROM league_fixture WHERE competition_id = ? AND stage = ?;",
			[competition_id, GROUP_STAGE])
		var total := int(row.get("total", 0))
		var open := int(row.get("open", 0)) if row.get("open", null) != null else 0
		var complete := total > 0 and open == 0
		LeagueTieQuietCache.put(key, complete)
		return complete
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
	return CompetitionRules.badge(round_id)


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
	if stage == table_stage(competition_id):
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM (SELECT home_club_id AS c FROM league_fixture "
			+ "WHERE competition_id = ? AND stage = ? UNION SELECT away_club_id "
			+ "FROM league_fixture WHERE competition_id = ? AND stage = ?);",
			[competition_id, stage, competition_id, stage])
		return int(row.get("n", 0))
	return LeagueContinental.alive_from_ties(competition_id, stage)


static func next_night(save: LeagueSave, competition_id: String = "") -> String:
	return LeagueContinental.next_night(save, competition_id)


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
	return LeagueContinental.tonight_for(save, active_ids(save))


static func honours(save: LeagueSave) -> Array:
	return LeagueContinental.honours_for(save, active_ids(save), false)
