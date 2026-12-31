class_name SquadList
extends RefCounted


const TABLE := "player_registration"
const UEFA_IDS := ["UCL", "UEL", "UECL"]

const REGISTERED := "registered"
const PROVISIONAL := "provisional"
const INELIGIBLE := "ineligible"
const PENDING := "pending"
const CLOSED := "closed"
const UNLISTED := "unlisted"

const FULL := "list_full"

static func available() -> bool:
	return PLDatabase.table_exists(TABLE)


static func rule() -> Dictionary:
	var list := MarketRules.section("list")
	var uefa: Variant = list.get("uefa", {})
	return uefa if uefa is Dictionary else {}


static func slots() -> int:
	return int(rule().get("slots", 25))


static func trained_min() -> int:
	return int(rule().get("trained_min", 4))


static func u21_free() -> bool:
	return int(rule().get("u21_free", 1)) == 1


static func is_uefa(competition_id: String) -> bool:
	return PLRepository.shared().competition_kind(competition_id) == "continental"


static func entries(club_id: String) -> Array:
	var out: Array = []
	if club_id == "":
		return out
	var rows := PLDatabase.rows(
		"SELECT competition_id FROM competition_member WHERE member_kind = 'club' "
		+ "AND member_id = ?;", [club_id])
	var present := {}
	for row in rows:
		present[str(row["competition_id"])] = true
	for cid in UEFA_IDS:
		if present.has(str(cid)) and is_uefa(str(cid)):
			out.append(str(cid))
	return out


static func entries_map() -> Dictionary:
	var out := {}
	var continental := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, member_id FROM competition_member "
			+ "WHERE member_kind = 'club';"):
		var cid := str(row.get("competition_id", ""))
		if not UEFA_IDS.has(cid):
			continue
		if not continental.has(cid):
			continental[cid] = is_uefa(cid)
		if not bool(continental[cid]):
			continue
		var club_id := str(row.get("member_id", ""))
		if club_id == "":
			continue
		if not out.has(club_id):
			out[club_id] = []
		(out[club_id] as Array).append(cid)
	for club_id in out.keys():
		var list: Array = out[club_id]
		var ordered: Array = []
		for cid in UEFA_IDS:
			if list.has(str(cid)):
				ordered.append(str(cid))
		out[club_id] = ordered
	return out


static func association(club_id: String) -> String:
	return PLRepository.shared().club_country(club_id)


static func register(club_id: String, competition_id: String, player_id: String,
		state: String, reason: String = "", deal_id: String = "",
		season_index: int = 0, kind: String = "permanent") -> bool:
	if not available() or player_id == "" or competition_id == "":
		return false
	var exempt := 1 if MarketLists.under_21(player_id) else 0
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, kind, "
		+ "state, reason, deal_id, season_index, u21_exempt) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[player_id, competition_id, club_id, kind, state, reason, deal_id, season_index, exempt])


static func rows(club_id: String, competition_id: String) -> Array:
	if not available() or club_id == "" or competition_id == "":
		return []
	return PLDatabase.rows(
		"SELECT * FROM player_registration WHERE club_id = ? AND competition_id = ? "
		+ "ORDER BY player_id;", [club_id, competition_id])


static func state_of(player_id: String, competition_id: String) -> String:
	if not available() or player_id == "" or competition_id == "":
		return ""
	return str(PLDatabase.row(
		"SELECT state FROM player_registration WHERE player_id = ? AND competition_id = ?;",
		[player_id, competition_id]).get("state", ""))


static func ineligible_ids(club_id: String, competition_id: String) -> Array:
	var out: Array = []
	if not is_uefa(competition_id):
		return out
	for row in rows(club_id, competition_id):
		if [INELIGIBLE, PENDING, UNLISTED].has(str(row.get("state", ""))):
			out.append(str(row["player_id"]))
	return out


static func reading(club_id: String, competition_id: String) -> Dictionary:
	return SquadListBootstrap.reading(club_id, competition_id)
