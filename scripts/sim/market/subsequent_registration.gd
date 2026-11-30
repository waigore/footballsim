class_name SubsequentRegistration
extends RefCounted


const CAP := 3
const CAP_CODE := "subsequent_cap"
const TABLE := "subsequent_submission"
const LEAGUE_STAGE := "LP"

static var _ready_path := ""
static var _ready := false


static func available() -> bool:
	var path := PLDatabase.current_path()
	if path == _ready_path:
		return _ready
	_ready_path = path
	_ready = not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;",
		[TABLE]).is_empty()
	return _ready


static func cap() -> int:
	return CAP


static func current_date() -> String:
	return LeagueSave.current.current_date() if LeagueSave.current != null else ""


static func season_index() -> int:
	return LeagueSave.current.season_index() if LeagueSave.current != null else 0


static func season_year(competition_id: String) -> int:
	if LeagueSave.current != null:
		var label := LeagueSave.current.season_label()
		var parts := label.split("-")
		if not parts.is_empty() and parts[0].length() >= 4 and parts[0].is_valid_int():
			return int(parts[0]) + 1
	if competition_id != "":
		var rules: Variant = PLRepository.shared().competition(competition_id).get("rules", {})
		if rules is Dictionary:
			var end := str((rules as Dictionary).get("season_end", ""))
			if end.length() >= 4 and end.substr(0, 4).is_valid_int():
				return int(end.substr(0, 4))
	var day := current_date()
	if day.length() >= 4 and day.substr(0, 4).is_valid_int():
		return int(day.substr(0, 4)) + 1
	return 0


static func close_date(competition_id: String) -> String:
	var year := season_year(competition_id)
	if year <= 0:
		return ""
	return "%04d-02-04" % year


static func last_phase_fixture(club_id: String, competition_id: String) -> String:
	if club_id == "" or competition_id == "":
		return ""
	return str(PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = ? AND stage = ? "
		+ "AND (home_club_id = ? OR away_club_id = ?);",
		[competition_id, LEAGUE_STAGE, club_id, club_id]).get("d", ""))


static func phase_settled(club_id: String, competition_id: String) -> bool:
	if club_id == "" or competition_id == "":
		return false
	var pending := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = ? "
		+ "AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?);",
		[competition_id, LEAGUE_STAGE, club_id, club_id])
	return int(pending.get("n", 0)) == 0


static func opens_on(club_id: String, competition_id: String) -> String:
	return last_phase_fixture(club_id, competition_id)


static func open(club_id: String, competition_id: String, date: String = "") -> bool:
	if club_id == "" or competition_id == "":
		return false
	var day := date if date != "" else current_date()
	if day == "":
		return false
	var first := last_phase_fixture(club_id, competition_id)
	if first == "" or not phase_settled(club_id, competition_id):
		return false
	var last := close_date(competition_id)
	if last == "":
		return false
	return day >= first and day <= last


static func used(club_id: String, competition_id: String) -> int:
	if club_id == "" or competition_id == "" or not available():
		return 0
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM " + TABLE + " WHERE club_id = ? AND competition_id = ? "
		+ "AND season_index = ?;",
		[club_id, competition_id, season_index()]).get("n", 0))


static func remaining(club_id: String, competition_id: String) -> int:
	return maxi(CAP - used(club_id, competition_id), 0)


static func listed(club_id: String, competition_id: String, player_id: String) -> bool:
	if club_id == "" or competition_id == "" or player_id == "":
		return false
	var row := PLDatabase.row(
		"SELECT state, club_id FROM player_registration "
		+ "WHERE player_id = ? AND competition_id = ?;", [player_id, competition_id])
	if row.is_empty() or str(row.get("club_id", "")) != club_id:
		return false
	return ["registered", "provisional"].has(str(row.get("state", "")))


static func blocked(club_id: String, competition_id: String, player_id: String,
		date: String = "") -> bool:
	if not open(club_id, competition_id, date):
		return false
	if listed(club_id, competition_id, player_id):
		return false
	return used(club_id, competition_id) >= CAP


static func record(club_id: String, competition_id: String, player_id: String,
		date: String = "") -> bool:
	if club_id == "" or competition_id == "" or player_id == "" or not available():
		return false
	var day := date if date != "" else current_date()
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO " + TABLE + " (player_id, competition_id, club_id, "
		+ "season_index, date) VALUES (?, ?, ?, ?, ?);",
		[player_id, competition_id, club_id, season_index(), day])


static func record_if_open(club_id: String, competition_id: String, player_id: String,
		date: String = "") -> bool:
	if not open(club_id, competition_id, date):
		return false
	if listed(club_id, competition_id, player_id):
		return false
	if used(club_id, competition_id) >= CAP:
		return false
	return record(club_id, competition_id, player_id, date)


static func on_list(player_id: String, competition_id: String, club_id: String) -> bool:
	if player_id == "" or competition_id == "" or club_id == "" or not available():
		return false
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM " + TABLE + " WHERE player_id = ? AND competition_id = ? "
		+ "AND club_id = ? AND season_index = ?;",
		[player_id, competition_id, club_id, season_index()])
	if row.is_empty():
		return false
	return listed(club_id, competition_id, player_id)


static func window(club_id: String, competition_id: String, date: String = "") -> Dictionary:
	var day := date if date != "" else current_date()
	return {
		"open": open(club_id, competition_id, day),
		"opens_on": last_phase_fixture(club_id, competition_id),
		"closes_on": close_date(competition_id),
		"used": used(club_id, competition_id),
		"cap": CAP,
		"date": day,
	}


static func line(club_id: String, competition_id: String, date: String = "") -> String:
	var state := window(club_id, competition_id, date)
	var closes := str(state.get("closes_on", ""))
	if bool(state.get("open", false)):
		return "SUBSEQUENT · OPENS %s · %d / %d USED" % [
			_short_label(closes), int(state.get("used", 0)), CAP]
	return "LIST FROZEN · CLOSED %s" % FixtureCalendar.day_label(closes)


static func _short_label(date: String) -> String:
	var label := FixtureCalendar.day_label(date)
	if label == "":
		return label
	var parts := label.split("/")
	if parts.size() >= 2:
		return "%s/%s" % [parts[0], parts[1]]
	return label
