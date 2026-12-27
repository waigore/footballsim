class_name CupTied
extends RefCounted


const POOL := "UEFA"
const EFL := "EFLC"
const APPEARANCE := LeagueReport.APPEARANCE
const QUALIFYING := [
	"Q1", "Q2", "Q2CH", "Q2LP", "Q2MP", "Q3", "Q3CH", "Q3LP", "Q3MP",
	"PO", "POCH", "POLP", "POMP",
]
const KNOCKOUT := ["KOPO", "R16", "QF", "SF", "F"]
const LEAGUE_STAGE := "LP"
const REASON := "cup_tied"


static func family_of(competition_id: String) -> String:
	if competition_id == "":
		return ""
	var kind := PLRepository.shared().competition_kind(competition_id)
	if kind == "continental":
		return POOL
	if kind == "cup":
		return competition_id
	return ""


static func available() -> bool:
	return PLDatabase.table_exists("match_event")


static func label_of(competition_id: String) -> String:
	if family_of(competition_id) == POOL:
		return POOL
	var name := PLRepository.shared().competition_name(competition_id)
	return name if name != "" else competition_id


static func label_for(competition_id: String) -> String:
	return "CUP-TIED · " + label_of(competition_id)


static func ids(club_id: String, competition_id: String, stage: String = "") -> Dictionary:
	var out := {}
	var family := family_of(competition_id)
	if club_id == "" or family == "" or not available():
		return out
	var grouped := {}
	for raw in _appearances_of_club(club_id, family):
		var row: Dictionary = raw
		var player_id := str(row.get("player_id", ""))
		if player_id == "":
			continue
		if not grouped.has(player_id):
			grouped[player_id] = []
		(grouped[player_id] as Array).append(row)
	for player_id in grouped:
		if _barred_rows(grouped[player_id], club_id, stage, competition_id):
			out[str(player_id)] = true
	return out


static func barred(player_id: String, competition_id: String, club_id: String = "",
		stage: String = "") -> bool:
	var family := family_of(competition_id)
	if player_id == "" or family == "" or not available():
		return false
	var target := club_id
	if target == "":
		target = str(MarketRegistration.player_of(player_id).get("club_id", ""))
	if target == "":
		return false
	return _barred_rows(_appearances_of_player(player_id, family), target, stage,
		competition_id)


static func reason(player_id: String, competition_id: String, club_id: String = "",
		stage: String = "") -> String:
	return REASON if barred(player_id, competition_id, club_id, stage) else ""


static func verdict(rows: Array, competition_id: String, target: String,
		stage: String) -> bool:
	if family_of(competition_id) == "":
		return false
	return _barred_rows(rows, target, stage, competition_id)


static func labels_at(club_id: String, player_id: String) -> Array:
	var out: Array = []
	if club_id == "" or player_id == "":
		return out
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM competition_member "
			+ "WHERE member_kind = 'club' AND member_id = ?;", [club_id]):
		var competition_id := str(row.get("competition_id", ""))
		if family_of(competition_id) == "":
			continue
		if barred(player_id, competition_id, club_id):
			var label := label_for(competition_id)
			if not out.has(label):
				out.append(label)
	return out


static func club_labels(club_id: String) -> Dictionary:
	var out := {}
	if club_id == "" or not available():
		return out
	for raw in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM competition_member "
			+ "WHERE member_kind = 'club' AND member_id = ?;", [club_id]):
		var competition_id := str((raw as Dictionary).get("competition_id", ""))
		if family_of(competition_id) == "":
			continue
		var label := label_for(competition_id)
		for player_id in ids(club_id, competition_id):
			var key := str(player_id)
			if not out.has(key):
				out[key] = []
			if not (out[key] as Array).has(label):
				(out[key] as Array).append(label)
	return out


static func out_rows(club_id: String, competition_id: String, stage: String = "") -> Array:
	var out: Array = []
	var family := family_of(competition_id)
	if club_id == "" or family == "":
		return out
	var flagged := ids(club_id, competition_id, stage)
	var by_id := _players_by_id(flagged.keys())
	for player_id in flagged:
		var player: Dictionary = by_id.get(str(player_id), {})
		if player.is_empty():
			continue
		out.append({
			"player_id": str(player_id),
			"name": str(player.get("name", "")),
			"number": int(player.get("number", 0)),
			"kind": REASON,
			"competition_id": competition_id,
			"label": label_for(competition_id),
		})
	return out


static func _players_by_id(ids_in: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.select_in("SELECT id, name, number, pos FROM player WHERE", "id",
			ids_in):
		out[str(row.get("id", ""))] = row
	return out


static func _appearances_of_player(player_id: String, family: String) -> Array:
	return _query(
		"e.player_id = ? AND " + _family_clause(family), [player_id])


static func _appearances_of_club(club_id: String, family: String) -> Array:
	return _query(
		"e.player_id IN (SELECT id FROM player WHERE club_id = ?) AND "
		+ _family_clause(family), [club_id])


static func _family_clause(family: String) -> String:
	if family == POOL:
		return "f.competition_id IN ('UCL', 'UEL', 'UECL')"
	return "f.competition_id = '" + family.replace("'", "''") + "'"


static func _query(condition: String, bindings: Array) -> Array:
	if not available():
		return []
	return PLDatabase.rows(
		"SELECT e.player_id AS player_id, e.club_id AS club_id, "
		+ "f.competition_id AS competition_id, f.stage AS stage "
		+ "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
		+ "WHERE e.kind = ? AND " + condition + ";",
		[APPEARANCE] + bindings)


static func _barred_rows(rows: Array, target: String, stage: String,
		competition_id: String = "") -> bool:
	if rows.is_empty() or target == "":
		return false
	var clubs := {}
	for row in rows:
		clubs[str((row as Dictionary).get("club_id", ""))] = true
	var family := family_of(str((rows[0] as Dictionary).get("competition_id", "")))
	if family == POOL:
		return _uefa_barred(rows, clubs, target, stage, competition_id)
	return _domestic_barred(rows, clubs, target, stage)


static func _domestic_barred(rows: Array, clubs: Dictionary, target: String,
		stage: String) -> bool:
	if stage != "":
		for raw in rows:
			var row: Dictionary = raw
			if str(row.get("club_id", "")) != target and str(row.get("stage", "")) == stage:
				return true
	if not clubs.has(target) and clubs.size() >= 2:
		return true
	return false


static func _uefa_barred(rows: Array, clubs: Dictionary, target: String,
		stage: String, competition_id: String = "") -> bool:
	if clubs.has(target):
		return false
	if _qualifying_only(rows) and stage != "" and not _is_qualifying(stage):
		return false
	if KNOCKOUT.has(stage) \
			and _subsequent_list_a(str((rows[0] as Dictionary).get("player_id", "")),
				target, competition_id):
		return false
	return true


static func _subsequent_list_a(player_id: String, target: String,
		competition_id: String) -> bool:
	if player_id == "" or target == "" or competition_id == "":
		return false
	if not SubsequentRegistration.available():
		return false
	return SubsequentRegistration.on_list(player_id, competition_id, target)


static func _qualifying_only(rows: Array) -> bool:
	for raw in rows:
		if not _is_qualifying(str((raw as Dictionary).get("stage", ""))):
			return false
	return not rows.is_empty()


static func _is_qualifying(stage: String) -> bool:
	return QUALIFYING.has(stage)
