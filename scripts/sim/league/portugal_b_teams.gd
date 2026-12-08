class_name PortugalBTeams
extends RefCounted


const DROP_REASON := "SENIOR ENTERED THE TIER"
const SECOND := "LP2"


static func is_filial(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) != ""


static func senior_of(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("reserve_of", ""))


static func tier_of(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("competition_id", ""))


static func dropped(save: LeagueSave, club_id: String) -> bool:
	if save == null or not is_filial(club_id):
		return false
	return str(save.meta.get("por_dropped", "")).split(",", false).has(club_id)


static func reason(save: LeagueSave, club_id: String) -> String:
	return DROP_REASON if dropped(save, club_id) else ""


static func clashes(actives: Array) -> Array:
	var out: Array = []
	if not (actives as Array).has(SECOND):
		return out
	for row in PLDatabase.rows(
			"SELECT id, competition_id, reserve_of FROM club WHERE reserve_of <> '';", []):
		var filial := str(row["id"])
		if str(row["competition_id"]) != SECOND:
			continue
		var senior := str(row["reserve_of"])
		if senior == "":
			continue
		if tier_of(senior) == SECOND:
			out.append({"filial": filial, "senior": senior, "tier": SECOND,
				"reason": DROP_REASON})
	return out


static func resolve(season: LeagueSeason) -> Array:
	if season == null or season.save == null:
		return []
	var actives: Array = season.save.actives
	if not actives.has(SECOND):
		return []
	var found := clashes(actives)
	if found.is_empty():
		return []
	var existing := str(season.save.meta.get("por_dropped", ""))
	var names: Array = existing.split(",", false) if existing != "" else []
	for clash in found:
		var filial := str((clash as Dictionary)["filial"])
		if not names.has(filial):
			names.append(filial)
	season.save.put_meta("por_dropped", ",".join(PackedStringArray(names)))
	return found
