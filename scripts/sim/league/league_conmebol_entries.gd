class_name LeagueConmebolEntries
extends RefCounted


const META := "conmebol_entries"


static func regenerate(season: LeagueSeason, played_index: int) -> Dictionary:
	if season == null or season.save == null:
		return {"written": 0}
	if str(season.save.meta.get("conmebol", "off")) != "on":
		return {"written": 0}
	if PLRepository.shared().competition("LIB").is_empty():
		return {"written": 0}
	var written := 0
	for cid in LeagueConmebol.IDS:
		var competition_id := str(cid)
		if not _has_rounds(competition_id):
			continue
		written += _write(competition_id, _field(season, competition_id, played_index))
	season.save.put_meta(META, str(played_index + 1))
	return {"written": written}


static func _has_rounds(competition_id: String) -> bool:
	return not LeagueConmebol.round_ids(competition_id).is_empty()


static func _field(season: LeagueSeason, competition_id: String, played_index: int) -> Array:
	if competition_id == "REC":
		return _recopa(season)
	var first := LeagueConmebol.first_round(competition_id)
	if first == "":
		return []
	var need := LeagueCup.entrants(competition_id, first).size()
	if need == 0:
		return []
	var taken: Array = []
	var out: Array = []
	for row in SeasonArchive.table(played_index, "BSA") + SeasonArchive.table(played_index, "APD"):
		if out.size() >= need:
			break
		var club := str((row as Dictionary)["club_id"])
		if taken.has(club):
			continue
		taken.append(club)
		out.append(club)
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, first]):
		if out.size() >= need:
			break
		var club := str(row["member_id"])
		if taken.has(club):
			continue
		taken.append(club)
		out.append(club)
	return out


static func _recopa(season: LeagueSeason) -> Array:
	var lib := str(LeagueCupState.winner("LIB"))
	var sud := str(LeagueCupState.winner("SUD"))
	var out: Array = []
	if lib != "":
		out.append(lib)
	if sud != "" and sud != lib:
		out.append(sud)
	return out


static func _write(competition_id: String, clubs: Array) -> int:
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club' "
		+ "AND role = ?;", [competition_id, LeagueConmebol.first_round(competition_id)])
	var written := 0
	for club in clubs:
		var ok := PLDatabase.execute(
			"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, "
			+ "role) VALUES (?, 'club', ?, ?);",
			[competition_id, str(club), LeagueConmebol.first_round(competition_id)])
		written += 1 if ok else 0
	return written
