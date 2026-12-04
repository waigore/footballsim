class_name LeagueUefa
extends RefCounted


const IDS := ["UCL", "UEL", "UECL"]
const QUALIFYING := ["Q1", "Q2", "Q2CH", "Q2LP", "Q3", "Q3CH", "Q3LP", "PO", "POCH", "POLP"]
const KNOCKOUT := ["KOPO", "R16", "QF", "SF", "F"]
const LEAGUE_STAGE := "LP"


static func is_continental(competition_id: String) -> bool:
	return kind(competition_id) == "continental"


static func kind(competition_id: String) -> String:
	return LeagueCup.kind(competition_id)


static func rules(competition_id: String) -> Dictionary:
	return LeagueCup.rules(competition_id)


static func active_ids(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("uefa", "off")) != "on":
		return []
	var out: Array = []
	for cid in IDS:
		if PLRepository.shared().competition_kind(cid) == "continental":
			out.append(cid)
	return out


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


static func after(competition_id: String, round_id: String) -> String:
	return LeagueCup.next_round(competition_id, round_id)


static func league_phase(competition_id: String) -> Dictionary:
	var data: Variant = rules(competition_id).get("league_phase", {})
	return data if data is Dictionary else {}


static func league_clubs(competition_id: String) -> int:
	return int(league_phase(competition_id).get("clubs", 36))


static func league_matches(competition_id: String) -> int:
	return int(league_phase(competition_id).get("matches", 8))


static func pots(competition_id: String) -> int:
	return int(league_phase(competition_id).get("pots", 4))


static func drops(competition_id: String, round_id: String) -> Array:
	var table: Variant = rules(competition_id).get("drops", {})
	if not (table is Dictionary):
		return []
	var list: Variant = (table as Dictionary).get(round_id, [])
	return list if list is Array else []


static func tier(competition_id: String) -> String:
	var table: Variant = rules(competition_id).get("tier", "")
	return str(table) if table is String else ""


static func name_of(competition_id: String) -> String:
	return str(PLRepository.shared().competition_name(competition_id))


static func club_name(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("name", club_id))


static func entrants(competition_id: String, round_id: String) -> Array:
	return LeagueCup.entrants(competition_id, round_id)


static func has_stage(competition_id: String, round_id: String) -> bool:
	if LeagueCup.has_round(competition_id, round_id):
		return true
	if round_id != LEAGUE_STAGE:
		return false
	var phase := PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? AND stage = ? LIMIT 1;",
		[competition_id, LEAGUE_STAGE])
	return not phase.is_empty()


static func stage_complete(competition_id: String, round_id: String) -> bool:
	if round_id != LEAGUE_STAGE:
		return LeagueCup.round_complete(competition_id, round_id)
	var pending := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND stage = ? AND status <> 'played';", [competition_id, LEAGUE_STAGE])
	var total := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, LEAGUE_STAGE])
	return int(total.get("n", 0)) > 0 and int(pending.get("n", 0)) == 0


static func association_of(club_id: String) -> String:
	var club := PLRepository.shared().club(club_id)
	return str(club.get("country", ""))