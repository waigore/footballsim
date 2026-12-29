class_name LeagueUefa
extends RefCounted


const IDS := ["UCL", "UEL", "UECL"]
const QUALIFYING := ["Q1", "Q2", "Q2CH", "Q2LP", "Q3", "Q3CH", "Q3LP", "PO", "POCH", "POLP"]
const KNOCKOUT := ["KOPO", "R16", "QF", "SF", "F"]
const LEAGUE_STAGE := "LP"


static func is_continental(competition_id: String) -> bool:
	return kind(competition_id) == "continental"


static func kind(competition_id: String) -> String:
	return CompetitionRules.kind(competition_id)


static func rules(competition_id: String) -> Dictionary:
	return CompetitionRules.rules(competition_id)


static func active_ids(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("uefa", "off")) != "on":
		return []
	if not LeagueContinental.has_full_region(save, "europe"):
		return []
	var out: Array = []
	for cid in IDS:
		if PLRepository.shared().competition_kind(cid) == "continental":
			out.append(cid)
	return out


static func rounds(competition_id: String) -> Array:
	return CompetitionRules.rounds(competition_id)


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	return CompetitionRules.round_rule(competition_id, round_id)


static func round_ids(competition_id: String) -> Array:
	return CompetitionRules.round_ids(competition_id)


static func first_round(competition_id: String) -> String:
	var ids := round_ids(competition_id)
	return str(ids[0]) if not ids.is_empty() else ""


static func after(competition_id: String, round_id: String) -> String:
	return CompetitionRules.next_round(competition_id, round_id)


static func league_phase(competition_id: String) -> Dictionary:
	return CompetitionRules.league_phase(competition_id)


static func league_clubs(competition_id: String) -> int:
	return CompetitionRules.league_clubs(competition_id)


static func league_matches(competition_id: String) -> int:
	return CompetitionRules.league_matches(competition_id)


static func pots(competition_id: String) -> int:
	return CompetitionRules.pots(competition_id)


static func drops(competition_id: String, round_id: String) -> Array:
	return CompetitionRules.drops(competition_id, round_id)


static func tier(competition_id: String) -> String:
	return CompetitionRules.tier(competition_id)


static func name_of(competition_id: String) -> String:
	return str(PLRepository.shared().competition_name(competition_id))


static func club_name(club_id: String) -> String:
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id


static func entrants(competition_id: String, round_id: String) -> Array:
	return LeagueCup.entrants(competition_id, round_id)


static func has_stage(competition_id: String, round_id: String) -> bool:
	var key := "stage|" + competition_id + "|" + round_id
	var cached: Variant = LeagueTieQuietCache.lookup(key)
	if cached != null:
		return bool(cached)
	if LeagueCup.has_round(competition_id, round_id):
		LeagueTieQuietCache.put(key, true)
		return true
	if round_id != LEAGUE_STAGE:
		LeagueTieQuietCache.put(key, false)
		return false
	var phase := PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? AND stage = ? LIMIT 1;",
		[competition_id, LEAGUE_STAGE])
	var found := not phase.is_empty()
	LeagueTieQuietCache.put(key, found)
	return found


static func stage_complete(competition_id: String, round_id: String) -> bool:
	if round_id != LEAGUE_STAGE:
		return LeagueCup.round_complete(competition_id, round_id)
	var key := "stage_done|" + competition_id + "|" + round_id
	var cached: Variant = LeagueTieQuietCache.lookup(key)
	if cached != null:
		return bool(cached)
	var pending := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND stage = ? AND status <> 'played';", [competition_id, LEAGUE_STAGE])
	var total := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, LEAGUE_STAGE])
	var complete := int(total.get("n", 0)) > 0 and int(pending.get("n", 0)) == 0
	LeagueTieQuietCache.put(key, complete)
	return complete


static func stage_states(competition_id: String) -> Dictionary:
	var states := {}
	for row in PLDatabase.rows(
			"SELECT round_id FROM cup_round WHERE competition_id = ?;", [competition_id]):
		states[str(row["round_id"])] = {"has": true, "complete": false}
	for row in PLDatabase.rows(
			"SELECT round_id, COUNT(*) AS n, "
			+ "SUM(CASE WHEN winner_club_id <> '' THEN 1 ELSE 0 END) AS done "
			+ "FROM cup_tie WHERE competition_id = ? GROUP BY round_id;", [competition_id]):
		var round_id := str(row["round_id"])
		if round_id == LEAGUE_STAGE:
			continue
		var total := int(row.get("n", 0))
		var done := int(row["done"]) if row.get("done", null) != null else 0
		var state: Dictionary = states.get(round_id, {"has": false, "complete": false})
		state["complete"] = total > 0 and done == total
		states[round_id] = state
	var league := PLDatabase.row(
		"SELECT COUNT(*) AS n, "
		+ "SUM(CASE WHEN status <> 'played' THEN 1 ELSE 0 END) AS pending "
		+ "FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, LEAGUE_STAGE])
	var league_total := int(league.get("n", 0))
	if league_total > 0:
		var pending := int(league["pending"]) if league.get("pending", null) != null else 0
		states[LEAGUE_STAGE] = {"has": true, "complete": pending == 0}
	return states


static func association_of(club_id: String) -> String:
	return PLRepository.shared().club_country(club_id)