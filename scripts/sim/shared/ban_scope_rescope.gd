class_name BanScopeRescope
extends RefCounted


static func rehome_player(player_id: String, club_id: String) -> int:
	if player_id == "" or club_id == "" or not BanScope.available():
		return 0
	var moved := 0
	moved += PLDatabase.rows(
		"SELECT player_id FROM league_absence WHERE player_id = ?;", [player_id]).size()
	moved += PLDatabase.rows(
		"SELECT player_id FROM league_discipline WHERE player_id = ?;", [player_id]).size()
	PLDatabase.execute(
		"UPDATE league_absence SET club_id = ? WHERE player_id = ?;", [club_id, player_id])
	PLDatabase.execute(
		"UPDATE league_discipline SET club_id = ? WHERE player_id = ?;", [club_id, player_id])
	rescope_player_at(player_id, club_id, false)
	return moved


static func rescope_league(club_id: String) -> int:
	if club_id == "" or not BanScope.available():
		return 0
	var target := BanScopeQuery.club_league(club_id)
	var moved := 0
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE club_id = ? AND kind = 'suspension';",
			[club_id]):
		var competition_id := str(row.get("competition_id", ""))
		if BanScopeQuery.kind_of(competition_id) != BanScope.KIND_LEAGUE:
			continue
		if target == "" or target == competition_id:
			continue
		move(str(row.get("player_id", "")), competition_id, target)
		moved += 1
	return moved


static func rescope_leagues_all() -> int:
	if not BanScope.available():
		return 0
	var moved := 0
	for row in PLDatabase.rows("SELECT * FROM league_absence WHERE kind = 'suspension';"):
		var competition_id := str(row.get("competition_id", ""))
		if BanScopeQuery.kind_of(competition_id) != BanScope.KIND_LEAGUE:
			continue
		var target := BanScopeQuery.club_league(str(row.get("club_id", "")))
		if target == "" or target == competition_id:
			continue
		move(str(row.get("player_id", "")), competition_id, target)
		moved += 1
	return moved


static func boundary() -> Dictionary:
	var out := {"rescoped": 0, "lapsed": 0}
	if not BanScope.available():
		return out
	var rows := PLDatabase.rows(
		"SELECT * FROM league_absence WHERE kind = 'suspension';")
	for row in rows:
		var player_id := str(row.get("player_id", ""))
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		var kind := BanScopeQuery.kind_of(competition_id)
		if kind == BanScope.KIND_NONE:
			delete(player_id, competition_id)
			out["lapsed"] = int(out["lapsed"]) + 1
			continue
		if continental(kind):
			var next := BanScopeQuery.replacement(club_id, kind)
			if next == "":
				delete(player_id, competition_id)
				out["lapsed"] = int(out["lapsed"]) + 1
			elif next != competition_id:
				move(player_id, competition_id, next)
				out["rescoped"] = int(out["rescoped"]) + 1
			continue
		if BanScopeQuery.entered(club_id, competition_id):
			continue
		if voided(row, club_id):
			delete(player_id, competition_id)
			out["lapsed"] = int(out["lapsed"]) + 1
			continue
		var target := BanScopeQuery.replacement(club_id, kind)
		if target == "":
			delete(player_id, competition_id)
			out["lapsed"] = int(out["lapsed"]) + 1
		elif target != competition_id:
			move(player_id, competition_id, target)
			out["rescoped"] = int(out["rescoped"]) + 1
	return out


static func rescope_player(player_id: String) -> void:
	if player_id == "" or not BanScope.available():
		return
	var row := PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id])
	rescope_player_at(player_id, str(row.get("club_id", "")), false)


static func rescope_player_at(player_id: String, club_id: String, at_boundary: bool) -> void:
	var rows := PLDatabase.rows(
		"SELECT * FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player_id])
	for row in rows:
		rescope_row(row, club_id, at_boundary)


static func rescope_row(row: Dictionary, club_id: String, at_boundary: bool) -> void:
	var player_id := str(row.get("player_id", ""))
	var competition_id := str(row.get("competition_id", ""))
	var kind := BanScopeQuery.kind_of(competition_id)
	if kind == BanScope.KIND_NONE:
		if at_boundary:
			delete(player_id, competition_id)
		return
	if continental(kind):
		var next := BanScopeQuery.replacement(club_id, kind)
		if next == "":
			if at_boundary:
				delete(player_id, competition_id)
		elif next != competition_id:
			move(player_id, competition_id, next)
		return
	if BanScopeQuery.entered(club_id, competition_id):
		return
	if voided(row, club_id):
		delete(player_id, competition_id)
		return
	var target := BanScopeQuery.replacement(club_id, kind)
	if target == "":
		if at_boundary:
			delete(player_id, competition_id)
		return
	if target != competition_id:
		move(player_id, competition_id, target)


static func continental(kind: String) -> bool:
	return kind == BanScope.KIND_UEFA or kind == BanScope.KIND_AFC


static func voided(row: Dictionary, club_id: String) -> bool:
	if str(row.get("grade", "")) != "yellow":
		return false
	var booked := BanScopeQuery.country_of(str(row.get("competition_id", "")))
	var club_country := BanScopeQuery.country_of_club(club_id)
	return booked != "" and club_country != "" and booked != club_country


static func move(player_id: String, from_competition: String, to_competition: String) -> void:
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


static func delete(player_id: String, competition_id: String) -> void:
	if player_id == "" and competition_id == "":
		return
	PLDatabase.execute(
		"DELETE FROM league_absence WHERE player_id = ? AND competition_id = ?;",
		[player_id, competition_id])
