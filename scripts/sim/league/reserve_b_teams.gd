class_name ReserveBTeams
extends RefCounted


static func is_filial(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) != ""


static func senior_of(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("reserve_of", ""))


static func tier_of(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("competition_id", ""))


static func dropped(save: LeagueSave, club_id: String, meta_key: String) -> bool:
	if save == null or not is_filial(club_id):
		return false
	return str(save.meta.get(meta_key, "")).split(",", false).has(club_id)


static func reason(save: LeagueSave, club_id: String, meta_key: String,
		label: String) -> String:
	return label if dropped(save, club_id, meta_key) else ""


static func clashes(actives: Array, second: String, label: String) -> Array:
	var out: Array = []
	if not (actives as Array).has(second):
		return out
	for row in PLDatabase.rows(
			"SELECT id, competition_id, reserve_of FROM club WHERE reserve_of <> '';", []):
		var filial := str(row["id"])
		if str(row["competition_id"]) != second:
			continue
		var senior := str(row["reserve_of"])
		if senior == "":
			continue
		if tier_of(senior) == second:
			out.append({"filial": filial, "senior": senior, "tier": second,
				"reason": label})
	return out


static func resolve(season: LeagueSeason, second: String, meta_key: String,
		label: String) -> Array:
	if season == null or season.save == null or not season.save.ensure_open():
		return []
	var actives: Array = season.save.actives
	if not actives.has(second):
		return []
	var found := clashes(actives, second, label)
	if found.is_empty():
		return []
	var existing := str(season.save.meta.get(meta_key, ""))
	var names: Array = existing.split(",", false) if existing != "" else []
	for clash in found:
		var filial := str((clash as Dictionary)["filial"])
		if not names.has(filial):
			names.append(filial)
		PLDatabase.execute("UPDATE club SET stub = 1 WHERE id = ?;", [filial])
	season.save.put_meta(meta_key, ",".join(PackedStringArray(names)))
	PLRepository.shared().invalidate()
	return found
