class_name BanScopeQuery
extends RefCounted


static func kind_of(competition_id: String) -> String:
	if competition_id == "" or PLDatabase.get_db() == null:
		return BanScope.KIND_NONE
	if PLRepository.shared().competition(competition_id).is_empty():
		return BanScope.KIND_NONE
	var kind := str(PLRepository.shared().competition_kind(competition_id))
	if kind == "continental":
		var confederation := str(CompetitionRules.rules(competition_id).get("confederation", ""))
		return BanScope.KIND_AFC if confederation == "AFC" else BanScope.KIND_UEFA
	if kind == "cup" or kind == "supercup":
		return BanScope.KIND_CUP
	return BanScope.KIND_LEAGUE


static func country_of(competition_id: String) -> String:
	if competition_id == "":
		return ""
	return str(PLRepository.shared().competition(competition_id).get("country", ""))


static func club_league(club_id: String) -> String:
	if club_id == "" or PLDatabase.get_db() == null:
		return ""
	var competition_id := PLRepository.competition_of(club_id)
	if competition_id == "" or kind_of(competition_id) != BanScope.KIND_LEAGUE:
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
	if kind == BanScope.KIND_NONE:
		return false
	if kind == BanScope.KIND_LEAGUE:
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
	if kind == BanScope.KIND_LEAGUE:
		return club_league(club_id)
	if kind == BanScope.KIND_NONE:
		return ""
	var country := country_of_club(club_id)
	var best := ""
	var best_date := ""
	var fallback := ""
	for competition_id in entered_of_kind(club_id, kind):
		if kind == BanScope.KIND_CUP and country != "" and country_of(competition_id) != country:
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
