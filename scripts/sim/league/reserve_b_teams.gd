class_name ReserveBTeams
extends RefCounted


const POR_META := "por_dropped"
const POR_LABEL := "SENIOR ENTERED THE TIER"
const BEL_META := "bel_dropped"
const BEL_LABEL := "SENIOR ARRIVES"
const GRE_META := "gre_dropped"
const GRE_LABEL := "SENIOR ENTERED THE TIER"
const CZE_META := "cze_dropped"
const CZE_LABEL := "SENIOR ENTERED THE TIER"
const AUT_META := "aut_dropped"
const AUT_LABEL := "SENIOR ENTERED THE TIER"
const DROP_PROBES := [
	{"meta": POR_META, "label": POR_LABEL},
	{"meta": BEL_META, "label": BEL_LABEL},
	{"meta": GRE_META, "label": GRE_LABEL},
	{"meta": CZE_META, "label": CZE_LABEL},
	{"meta": AUT_META, "label": AUT_LABEL},
]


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


static func reason_any(save: LeagueSave, club_id: String) -> String:
	for probe in DROP_PROBES:
		var found := reason(save, club_id, str(probe["meta"]), str(probe["label"]))
		if found != "":
			return found
	return ""


static func clashes(actives: Array, second: String, label: String) -> Array:
	var out: Array = []
	if not (actives as Array).has(second):
		return out
	for row in PLDatabase.rows(
			"SELECT id, competition_id, reserve_of FROM club WHERE reserve_of <> '' "
			+ "AND stub = 0;", []):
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
		label: String, lower_cup: String = "", lower_tier: int = 0,
		senior_league: String = "") -> Array:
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
		_to_lower_tier(filial, second, lower_cup, lower_tier)
	var refilled: Array = []
	if lower_cup != "":
		refilled = _refill(season, second, lower_cup, senior_league)
	for entry in found:
		(entry as Dictionary)["refilled"] = refilled.duplicate()
	season.save.put_meta(meta_key, ",".join(PackedStringArray(names)))
	PLRepository.shared().invalidate()
	return found


static func _to_lower_tier(club_id: String, second: String, lower_cup: String,
		lower_tier: int) -> void:
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
		[club_id])
	if lower_cup == "":
		PLDatabase.execute("UPDATE club SET stub = 1 WHERE id = ?;", [club_id])
		return
	PLDatabase.execute(
		"UPDATE club SET competition_id = ?, stub = 1, tier = ? WHERE id = ?;",
		[lower_cup, lower_tier, club_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "VALUES (?, 'club', ?, 'R1');", [lower_cup, club_id])


static func _refill(season: LeagueSeason, second: String, lower_cup: String,
		senior_league: String) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	var actives: Array = season.save.actives
	if not actives.has(second):
		return out
	var want := int(season.save.rules_for(second).get("clubs", 18))
	if want <= 0:
		return out
	var have := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[second]).get("n", 0))
	var need := want - have
	if need <= 0:
		return out
	var candidates: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 1 AND reserve_of = '' "
			+ "ORDER BY tier ASC, name ASC;", [lower_cup]):
		candidates.append(str(row["id"]))
	var picks: Array = []
	for club_id in candidates:
		if picks.size() >= need:
			break
		if _reserve_senior(str(club_id), senior_league) != "":
			picks.append(str(club_id))
	for club_id in candidates:
		if picks.size() >= need:
			break
		if not picks.has(str(club_id)):
			picks.append(str(club_id))
	for club_id in picks:
		var senior := _reserve_senior(str(club_id), senior_league)
		_promote(str(club_id), senior, second)
		out.append(str(club_id))
	return out


static func _reserve_senior(club_id: String, senior_league: String) -> String:
	if senior_league == "":
		return ""
	var name := str(PLRepository.shared().club(club_id).get("name", ""))
	if not name.ends_with(" B"):
		return ""
	var base := _fold(name.substr(0, name.length() - 2).strip_edges())
	if base == "":
		return ""
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = ? ORDER BY id;",
			[senior_league]):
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


static func _promote(club_id: String, senior: String, second: String) -> void:
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
		[club_id])
	if senior != "":
		PLDatabase.execute(
			"UPDATE club SET competition_id = ?, stub = 0, tier = 0, reserve_of = ? WHERE id = ?;",
			[second, senior, club_id])
		return
	PLDatabase.execute(
		"UPDATE club SET competition_id = ?, stub = 0, tier = 0 WHERE id = ?;",
		[second, club_id])
