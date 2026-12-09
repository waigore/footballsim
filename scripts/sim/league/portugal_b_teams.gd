class_name PortugalBTeams
extends RefCounted


const DROP_REASON := "SENIOR ENTERED THE TIER"
const SECOND := "LP2"
const LOWER := "TDP"
const LOWER_TIER := 3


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
		_to_lower_tier(filial)
	var refilled := _refill(season)
	for entry in found:
		(entry as Dictionary)["refilled"] = refilled.duplicate()
	season.save.put_meta("por_dropped", ",".join(PackedStringArray(names)))
	PLRepository.shared().invalidate()
	return found


static func _to_lower_tier(club_id: String) -> void:
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
		[club_id])
	PLDatabase.execute(
		"UPDATE club SET competition_id = ?, stub = 1, tier = ? WHERE id = ?;",
		[LOWER, LOWER_TIER, club_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "VALUES (?, 'club', ?, 'R1');", [LOWER, club_id])


static func _refill(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	var actives: Array = season.save.actives
	if not actives.has(SECOND):
		return out
	var want := int(season.save.rules_for(SECOND).get("clubs", 18))
	if want <= 0:
		return out
	var have := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[SECOND]).get("n", 0))
	var need := want - have
	if need <= 0:
		return out
	var candidates: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 1 AND reserve_of = '' "
			+ "ORDER BY tier ASC, name ASC;", [LOWER]):
		candidates.append(str(row["id"]))
	var picks: Array = []
	for club_id in candidates:
		if picks.size() >= need:
			break
		if _reserve_senior(str(club_id)) != "":
			picks.append(str(club_id))
	for club_id in candidates:
		if picks.size() >= need:
			break
		if not picks.has(str(club_id)):
			picks.append(str(club_id))
	for club_id in picks:
		var senior := _reserve_senior(str(club_id))
		_promote(str(club_id), senior)
		out.append(str(club_id))
	return out


static func _reserve_senior(club_id: String) -> String:
	var name := str(PLRepository.shared().club(club_id).get("name", ""))
	if not name.ends_with(" B"):
		return ""
	var base := _fold(name.substr(0, name.length() - 2).strip_edges())
	if base == "":
		return ""
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'LP1' ORDER BY id;", []):
		var senior := _fold(str(row.get("name", "")))
		if senior == base or senior.begins_with(base + " "):
			return str(row["id"])
	return ""


static func _fold(text: String) -> String:
	var out := text.to_lower()
	for pair in [["á", "a"], ["à", "a"], ["â", "a"], ["ã", "a"], ["é", "e"],
			["ê", "e"], ["í", "i"], ["ó", "o"], ["ô", "o"], ["õ", "o"], ["ú", "u"],
			["ç", "c"]]:
		out = out.replace(str(pair[0]), str(pair[1]))
	return out


static func _promote(club_id: String, senior: String) -> void:
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
		[club_id])
	if senior != "":
		PLDatabase.execute(
			"UPDATE club SET competition_id = ?, stub = 0, tier = 0, reserve_of = ? WHERE id = ?;",
			[SECOND, senior, club_id])
		return
	PLDatabase.execute(
		"UPDATE club SET competition_id = ?, stub = 0, tier = 0 WHERE id = ?;",
		[SECOND, club_id])
