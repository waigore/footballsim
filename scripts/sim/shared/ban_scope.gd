class_name BanScope
extends RefCounted


const KIND_LEAGUE := "league"
const KIND_CUP := "cup"
const KIND_UEFA := "uefa"
const KIND_NONE := ""


static func available() -> bool:
	if PLDatabase.get_db() == null:
		return false
	return not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'league_absence';"
	).is_empty()


static func kind_of(competition_id: String) -> String:
	if competition_id == "" or PLDatabase.get_db() == null:
		return KIND_NONE
	if PLRepository.shared().competition(competition_id).is_empty():
		return KIND_NONE
	var kind := str(PLRepository.shared().competition_kind(competition_id))
	if kind == "continental":
		return KIND_UEFA
	if kind == "cup" or kind == "supercup":
		return KIND_CUP
	return KIND_LEAGUE


static func country_of(competition_id: String) -> String:
	if competition_id == "":
		return ""
	return str(PLRepository.shared().competition(competition_id).get("country", ""))


static func club_league(club_id: String) -> String:
	if club_id == "" or PLDatabase.get_db() == null:
		return ""
	var row := PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club_id])
	var competition_id := str(row.get("competition_id", ""))
	if competition_id == "" or kind_of(competition_id) != KIND_LEAGUE:
		return ""
	return competition_id


static func country_of_club(club_id: String) -> String:
	if club_id == "" or PLDatabase.get_db() == null:
		return ""
	var league := club_league(club_id)
	if league != "":
		return country_of(league)
	var row := PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id])
	return str(row.get("country", ""))


static func entered(club_id: String, competition_id: String) -> bool:
	if club_id == "" or competition_id == "" or PLDatabase.get_db() == null:
		return false
	var kind := kind_of(competition_id)
	if kind == KIND_NONE:
		return false
	if kind == KIND_LEAGUE:
		return club_league(club_id) == competition_id
	if not PLDatabase.row(
			"SELECT 1 AS n FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND member_id = ?;",
			[competition_id, club_id]).is_empty():
		return true
	return not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND (home_club_id = ? OR away_club_id = ?);",
		[competition_id, club_id, club_id]).is_empty()


static func remaining(club_id: String, competition_id: String) -> int:
	if club_id == "" or competition_id == "" or PLDatabase.get_db() == null:
		return 0
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?);",
		[competition_id, club_id, club_id])
	return int(row.get("n", 0))


static func next_kickoff(club_id: String, competition_id: String) -> String:
	if club_id == "" or competition_id == "" or PLDatabase.get_db() == null:
		return ""
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = ? "
		+ "AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?);",
		[competition_id, club_id, club_id])
	var value: Variant = row.get("d", null)
	return "" if value == null else str(value)


static func entered_of_kind(club_id: String, kind: String) -> Array:
	var out: Array = []
	if club_id == "" or PLDatabase.get_db() == null:
		return out
	var seen := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM competition_member "
			+ "WHERE member_kind = 'club' AND member_id = ? ORDER BY competition_id;",
			[club_id]):
		var competition_id := str(row.get("competition_id", ""))
		if kind_of(competition_id) == kind and not seen.has(competition_id):
			seen[competition_id] = true
			out.append(competition_id)
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM league_fixture "
			+ "WHERE home_club_id = ? OR away_club_id = ? ORDER BY competition_id;",
			[club_id, club_id]):
		var competition_id := str(row.get("competition_id", ""))
		if kind_of(competition_id) == kind and not seen.has(competition_id):
			seen[competition_id] = true
			out.append(competition_id)
	return out


static func replacement(club_id: String, kind: String) -> String:
	if kind == KIND_LEAGUE:
		return club_league(club_id)
	if kind == KIND_NONE:
		return ""
	var country := country_of_club(club_id)
	var best := ""
	var best_date := ""
	var fallback := ""
	for competition_id in entered_of_kind(club_id, kind):
		if kind == KIND_CUP and country != "" and country_of(competition_id) != country:
			continue
		if fallback == "":
			fallback = competition_id
		if remaining(club_id, competition_id) <= 0:
			continue
		var date := next_kickoff(club_id, competition_id)
		if best == "" or (date != "" and (best_date == "" or date < best_date)):
			best = competition_id
			best_date = date
	if best != "":
		return best
	return fallback


static func kind_available(club_id: String, kind: String) -> bool:
	return replacement(club_id, kind) != ""


static func rehome_player(player_id: String, club_id: String) -> int:
	if player_id == "" or club_id == "" or not available():
		return 0
	var moved := 0
	for table in ["league_absence", "league_discipline"]:
		moved += PLDatabase.rows(
			"SELECT player_id FROM %s WHERE player_id = ?;" % table, [player_id]).size()
		PLDatabase.execute(
			"UPDATE %s SET club_id = ? WHERE player_id = ?;" % table, [club_id, player_id])
	_rescope_player(player_id, club_id, false)
	return moved


static func rescope_league(club_id: String) -> int:
	if club_id == "" or not available():
		return 0
	var target := club_league(club_id)
	var moved := 0
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE club_id = ? AND kind = 'suspension';",
			[club_id]):
		var competition_id := str(row.get("competition_id", ""))
		if kind_of(competition_id) != KIND_LEAGUE:
			continue
		if target == "" or target == competition_id:
			continue
		_move(str(row.get("player_id", "")), competition_id, target)
		moved += 1
	return moved


static func rescope_leagues_all() -> int:
	if not available():
		return 0
	var moved := 0
	for row in PLDatabase.rows("SELECT * FROM league_absence WHERE kind = 'suspension';"):
		var competition_id := str(row.get("competition_id", ""))
		if kind_of(competition_id) != KIND_LEAGUE:
			continue
		var target := club_league(str(row.get("club_id", "")))
		if target == "" or target == competition_id:
			continue
		_move(str(row.get("player_id", "")), competition_id, target)
		moved += 1
	return moved


static func boundary() -> Dictionary:
	var out := {"rescoped": 0, "lapsed": 0}
	if not available():
		return out
	var rows := PLDatabase.rows(
		"SELECT * FROM league_absence WHERE kind = 'suspension';")
	for row in rows:
		var player_id := str(row.get("player_id", ""))
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		var kind := kind_of(competition_id)
		if kind == KIND_NONE:
			_delete(player_id, competition_id)
			out["lapsed"] = int(out["lapsed"]) + 1
			continue
		if kind == KIND_UEFA:
			var next := replacement(club_id, KIND_UEFA)
			if next == "":
				_delete(player_id, competition_id)
				out["lapsed"] = int(out["lapsed"]) + 1
			elif next != competition_id:
				_move(player_id, competition_id, next)
				out["rescoped"] = int(out["rescoped"]) + 1
			continue
		if entered(club_id, competition_id):
			continue
		if _voided(row, club_id):
			_delete(player_id, competition_id)
			out["lapsed"] = int(out["lapsed"]) + 1
			continue
		var target := replacement(club_id, kind)
		if target == "":
			_delete(player_id, competition_id)
			out["lapsed"] = int(out["lapsed"]) + 1
		elif target != competition_id:
			_move(player_id, competition_id, target)
			out["rescoped"] = int(out["rescoped"]) + 1
	return out


static func rescope_player(player_id: String) -> void:
	if player_id == "" or not available():
		return
	var row := PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id])
	_rescope_player(player_id, str(row.get("club_id", "")), false)


static func _rescope_player(player_id: String, club_id: String, at_boundary: bool) -> void:
	var rows := PLDatabase.rows(
		"SELECT * FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player_id])
	for row in rows:
		_rescope_row(row, club_id, at_boundary)


static func _rescope_row(row: Dictionary, club_id: String, at_boundary: bool) -> void:
	var player_id := str(row.get("player_id", ""))
	var competition_id := str(row.get("competition_id", ""))
	var kind := kind_of(competition_id)
	if kind == KIND_NONE:
		if at_boundary:
			_delete(player_id, competition_id)
		return
	if kind == KIND_UEFA:
		var next := replacement(club_id, KIND_UEFA)
		if next == "":
			if at_boundary:
				_delete(player_id, competition_id)
		elif next != competition_id:
			_move(player_id, competition_id, next)
		return
	if entered(club_id, competition_id):
		return
	if _voided(row, club_id):
		_delete(player_id, competition_id)
		return
	var target := replacement(club_id, kind)
	if target == "":
		if at_boundary:
			_delete(player_id, competition_id)
		return
	if target != competition_id:
		_move(player_id, competition_id, target)


static func _voided(row: Dictionary, club_id: String) -> bool:
	if str(row.get("grade", "")) != "yellow":
		return false
	var booked := country_of(str(row.get("competition_id", "")))
	var club_country := country_of_club(club_id)
	return booked != "" and club_country != "" and booked != club_country


static func _move(player_id: String, from_competition: String, to_competition: String) -> void:
	if player_id == "" or from_competition == "" or to_competition == "":
		return
	if from_competition == to_competition:
		return
	var source := PLDatabase.row(
		"SELECT matches_left FROM league_absence WHERE player_id = ? AND competition_id = ?;",
		[player_id, from_competition])
	if source.is_empty():
		return
	var left := int(source.get("matches_left", 0))
	var target := PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ? AND competition_id = ?;",
		[player_id, to_competition])
	if target.is_empty():
		PLDatabase.execute(
			"UPDATE league_absence SET competition_id = ? WHERE player_id = ? "
			+ "AND competition_id = ?;", [to_competition, player_id, from_competition])
		return
	PLDatabase.execute(
		"UPDATE league_absence SET matches_left = MAX(matches_left, ?) "
		+ "WHERE player_id = ? AND competition_id = ?;",
		[left, player_id, to_competition])
	PLDatabase.execute(
		"DELETE FROM league_absence WHERE player_id = ? AND competition_id = ?;",
		[player_id, from_competition])


static func _delete(player_id: String, competition_id: String) -> void:
	if player_id == "" and competition_id == "":
		return
	PLDatabase.execute(
		"DELETE FROM league_absence WHERE player_id = ? AND competition_id = ?;",
		[player_id, competition_id])
