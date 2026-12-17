class_name MarketRegistration
extends RefCounted


const TABLE := "player_registration"
const REGISTERED := "registered"
const PROVISIONAL := "provisional"
const INELIGIBLE := "ineligible"
const PENDING := "pending"
const CLOSED := "closed"
const UNLISTED := "unlisted"
const SHORT := "short"

const OK := "ok"
const PERMIT := "permit"


static func available() -> bool:
	return PLDatabase.table_exists("player_registration")


static func row(player_id: String, competition_id: String) -> Dictionary:
	if player_id == "" or competition_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM player_registration WHERE player_id = ? AND competition_id = ?;",
		[player_id, competition_id])


static func rows_of(club_id: String, competition_id: String) -> Array:
	if club_id == "" or competition_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT r.*, p.name AS player_name, p.nationality AS nationality, p.age AS age, "
		+ "p.date_of_birth AS date_of_birth, p.ovr AS ovr, p.role AS role, p.pos AS pos "
		+ "FROM player_registration r "
		+ "JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state <> 'closed' "
		+ "ORDER BY p.ord, p.id;", [club_id, competition_id])


static func roster(club_id: String, competition_id: String) -> Array:
	if club_id == "" or competition_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT p.id, p.name, p.pos, r.state, r.reason, r.u21_exempt, r.permit_state, "
		+ "r.permit_reason FROM player p "
		+ "LEFT JOIN player_registration r ON r.player_id = p.id "
		+ "AND r.competition_id = ? WHERE p.club_id = ?" + PlayerRoster.senior()
		+ " ORDER BY p.ord;",
		[competition_id, club_id])


static func selectable(player_id: String, competition_id: String, stage: String = "") -> bool:
	if player_id == "":
		return true
	var found := row(player_id, competition_id)
	if not found.is_empty():
		var state := str(found.get("state", ""))
		if state == INELIGIBLE or state == PENDING or state == UNLISTED:
			return false
	return not CupTied.barred(player_id, competition_id, "", stage)


static func ineligible_ids(club_id: String, competition_id: String,
		stage: String = "") -> Dictionary:
	var out := {}
	if club_id == "" or competition_id == "" or not available():
		return out
	for found in PLDatabase.rows(
			"SELECT player_id FROM player_registration WHERE club_id = ? AND competition_id = ? "
			+ "AND state IN ('ineligible', 'pending', 'unlisted');",
			[club_id, competition_id]):
		out[str(found["player_id"])] = true
	for id in CupTied.ids(club_id, competition_id, stage):
		out[str(id)] = true
	return out


static func player_of(player_id: String) -> Dictionary:
	if player_id == "":
		return {}
	return PLDatabase.row(
		"SELECT id, club_id, nationality, age, date_of_birth, ovr, role, homegrown_club_id "
		+ "FROM player WHERE id = ?;", [player_id])


static func tally(club_id: String, competition_id: String) -> Dictionary:
	var club := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[club_id])
	var association := MarketEligibility.association_of_club(club)
	var listed := rows_of(club_id, competition_id)
	var blanks: Array = []
	for found in listed:
		if str(found.get("state", "")) == UNLISTED:
			continue
		if str(found.get("homegrown_club_id", "")) == "":
			var untrained := str(found.get("player_id", ""))
			if untrained != "" and not blanks.has(untrained):
				blanks.append(untrained)
	var homes := _homegrown_by_id(blanks)
	var players: Array = []
	for found in listed:
		if str(found.get("state", "")) == UNLISTED:
			continue
		var trained := str(found.get("homegrown_club_id", ""))
		if trained == "":
			trained = str(homes.get(str(found.get("player_id", "")), ""))
		players.append({
			"nationality": str(found.get("nationality", "")),
			"age": int(found.get("age", 0)),
			"date_of_birth": str(found.get("date_of_birth", "")),
			"homegrown_club_id": trained,
			"exempt": int(found.get("u21_exempt", 0)) == 1,
			"pos": str(found.get("pos", "")),
		})
	var out := MarketEligibility.tally(players, club_id, competition_id, association)
	out["association_code"] = association
	out["competition_id"] = competition_id
	return out


static func _homegrown_by_id(ids_in: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT id, homegrown_club_id FROM player WHERE", "id", ids_in):
		out[str(row.get("id", ""))] = str(row.get("homegrown_club_id", ""))
	return out


static func state_of(club_id: String, competition_id: String) -> String:
	if club_id == "" or competition_id == "" or not available():
		return REGISTERED
	if MarketLists.slots_used(club_id, competition_id) > MarketEligibility.slots():
		return PROVISIONAL
	if MarketRepairFloors.blocking_of(club_id, competition_id) != "":
		return SHORT
	return REGISTERED
