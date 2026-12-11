class_name GeometryEuropeScopes
extends RefCounted


static func europe_breaches() -> Array:
	var found: Array = []
	var ids := "'" + "', '".join(PackedStringArray(LeagueUefa.IDS)) + "'"
	for row in PLDatabase.rows(
			"SELECT member_id, COUNT(*) AS n FROM competition_member "
			+ "WHERE member_kind = 'club' AND competition_id IN (" + ids + ") "
			+ "AND role NOT LIKE 'drop:%' GROUP BY member_id HAVING n > 1;"):
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_EUROPE,
			"%s holds %d live European entries" % [str(row.get("member_id", "")),
			int(row.get("n", 0))]))
	found.append_array(access_breaches())
	return found


static func access_breaches() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null:
		return found
	var rows := LeagueEuropeEntries.reading(save, "UECL")
	for club_id in rows.keys():
		var note: Dictionary = rows[club_id]
		var kind := str(note.get("kind", ""))
		if kind == "playoff" and str(note.get("source", "")) != "ECL PLAY-OFF WINNER":
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ACCESS,
				"%s holds the UECL play-off slot but is not the play-off winner" % str(club_id)))
	var entries := LeagueEuropeEntries.reading(save, "UEL")
	var by_association := {}
	for club_id in entries.keys():
		if str((entries[club_id] as Dictionary).get("kind", "")) != "cup":
			continue
		var iso := LeagueUefa.association_of(str(club_id))
		by_association[iso] = int(by_association.get(iso, 0)) + 1
	for iso in by_association.keys():
		if int(by_association[iso]) > 1:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ACCESS,
				"%d clubs hold %s's cup slot in the Europa League"
				% [int(by_association[iso]), str(iso)]))
	return found
