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
		if kind == "playoff" and str(note.get("source", "")) != EuropePlayoffs.SOURCE:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ACCESS,
				"%s holds the UECL play-off slot but is not the play-off winner" % str(club_id)))
		elif kind == "playoff" and not EuropePlayoffs.has(LeagueUefa.association_of(str(club_id))):
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ACCESS,
				"%s holds a UECL play-off slot its association does not run" % str(club_id)))
	for fault in austrian_faults(_settled(save), LeagueCupState.winner(AustrianEuropePlayoff.CUP)):
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ACCESS,
			str(fault)))
	for fault in danish_faults(_settled(save), LeagueCupState.winner(DanishEuropePlayoff.CUP)):
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ACCESS,
			str(fault)))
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


static func _settled(save: LeagueSave) -> Dictionary:
	var raw := str(save.meta.get(SeasonSettle.LINKED_KEY, ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func austrian_faults(settled: Dictionary, cup_winner: String) -> Array:
	var bracket: Variant = settled.get(AustrianEuropePlayoff.KEY, {})
	if not (bracket is Dictionary) or bool((bracket as Dictionary).get("skipped", true)):
		return []
	var field: Array = (bracket as Dictionary).get("field", [])
	var rounds: Array = (bracket as Dictionary).get("rounds", [])
	if field.size() != 3 or rounds.size() != 2:
		return ["the Austrian play-off is not a bye, a semi-final and a final"]
	var found: Array = []
	var bye := int((field[0] as Dictionary).get("position", 0))
	var away := int((field[1] as Dictionary).get("position", 0))
	var host := int((field[2] as Dictionary).get("position", 0))
	if bye < 4 or bye > 6 or away <= bye or away > 6 or host < 7:
		found.append("the Austrian play-off field reads %d, %d and %d" % [bye, away, host])
	for seed in field:
		if str((seed as Dictionary).get("club_id", "")) == cup_winner and cup_winner != "":
			found.append("the ÖFB-Cup winner %s plays the Austrian play-off" % cup_winner)
	var semi: Dictionary = ((rounds[0] as Dictionary).get("ties", [{}]) as Array)[0]
	var final: Dictionary = ((rounds[1] as Dictionary).get("ties", [{}]) as Array)[0]
	var semi_legs: Array = semi.get("legs", [])
	var final_legs: Array = final.get("legs", [])
	var host_id := str((field[2] as Dictionary).get("club_id", ""))
	var bye_id := str((field[0] as Dictionary).get("club_id", ""))
	if semi_legs.size() != 1 or str((semi_legs[0] as Dictionary).get("home", "")) != host_id:
		found.append("the Austrian semi-final is not one leg at the Qualification Group club")
	if final_legs.size() != 2 or str((final_legs[0] as Dictionary).get("home", "")) != bye_id:
		found.append("the bye club does not host the first leg of the Austrian final")
	return found


static func danish_faults(settled: Dictionary, cup_winner: String) -> Array:
	var bracket: Variant = settled.get(DanishEuropePlayoff.KEY, {})
	if not (bracket is Dictionary) or bool((bracket as Dictionary).get("skipped", true)):
		return []
	var row: Dictionary = bracket
	var field: Array = row.get("field", [])
	var rounds: Array = row.get("rounds", [])
	var walkover := bool(row.get("walkover", false))
	if walkover:
		if field.size() != 1 or not rounds.is_empty():
			return ["the Danish walkover is not one guest and no tie"]
		if str(row.get("winner_club_id", "")) != str((field[0] as Dictionary).get("club_id", "")):
			return ["the Danish walkover winner is not its guest"]
		return []
	if field.size() != 2 or rounds.size() != 1:
		return ["the Danish play-off is not a host, a guest and one tie"]
	var found: Array = []
	var host: Dictionary = field[0]
	var guest: Dictionary = field[1]
	var host_pos := int(host.get("position", 0))
	var guest_pos := int(guest.get("position", 0))
	if host_pos < 1 or host_pos > DanishEuropePlayoff.CHAMP_END \
			or guest_pos <= DanishEuropePlayoff.CHAMP_END \
			or guest_pos > DanishEuropePlayoff.CLUBS:
		found.append("the Danish play-off field reads %d and %d" % [host_pos, guest_pos])
	for seed in field:
		if cup_winner != "" and str((seed as Dictionary).get("club_id", "")) == cup_winner:
			found.append("the DBU Pokalen winner %s plays the Danish play-off" % cup_winner)
	var tie: Dictionary = (rounds[0] as Dictionary).get("ties", [{}])[0]
	var legs: Array = tie.get("legs", [])
	if legs.size() != 1 or str((legs[0] as Dictionary).get("home", "")) \
			!= str(host.get("club_id", "")):
		found.append("the Danish play-off is not one leg at the host")
	return found
