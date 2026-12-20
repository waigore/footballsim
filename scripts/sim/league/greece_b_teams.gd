class_name GreeceBTeams
extends RefCounted


const FIRST := "GSL"
const SECOND := "GSL2"
const CUP := "GFC"
const META := "gre_dropped"
const DROP_REASON := "SENIOR ENTERED THE TIER"
const CUP_TIER := 3


static func dropped(save: LeagueSave, club_id: String) -> bool:
	return ReserveBTeams.dropped(save, club_id, META)


static func reason(save: LeagueSave, club_id: String) -> String:
	return ReserveBTeams.reason(save, club_id, META, DROP_REASON)


static func is_filial(club_id: String) -> bool:
	return ReserveBTeams.is_filial(club_id)


static func resolve(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	if not season.save.ensure_open():
		return {}
	if not season.save.actives.has(SECOND):
		return {}
	if season.record.fixtures.unplayed() > 0:
		return {}
	var out := {"floor": [], "dropped": [], "refilled": []}
	var clashes := ReserveBTeams.clashes(season.save.actives, SECOND, DROP_REASON)
	var floor_clubs := _floor_clubs(season)
	for club_id in floor_clubs:
		_to_cup_stub(club_id)
		(out["floor"] as Array).append(club_id)
	var names: Array = str(season.save.meta.get(META, "")).split(",", false)
	for clash in clashes:
		var filial := str((clash as Dictionary)["filial"])
		if not names.has(filial):
			names.append(filial)
		if not floor_clubs.has(filial):
			_to_cup_stub(filial)
		(out["dropped"] as Array).append(filial)
	if not clashes.is_empty():
		season.save.put_meta(META, ",".join(PackedStringArray(names)))
	var refilled := _refill(season, floor_clubs + (out["dropped"] as Array))
	out["refilled"] = refilled
	PLRepository.shared().invalidate()
	if (out["floor"] as Array).is_empty() and (out["dropped"] as Array).is_empty() \
			and refilled.is_empty():
		return {}
	return out


static func _floor_clubs(season: LeagueSeason) -> Array:
	var rules := season.save.rules_for(SECOND)
	var floor_places := int(rules.get("floor_places", 0))
	if floor_places <= 0:
		return []
	var table: Array = season.record.standings.table(SECOND)
	if table.size() < floor_places:
		return []
	var out: Array = []
	for i in range(table.size() - floor_places, table.size()):
		out.append(str((table[i] as Dictionary)["club_id"]))
	return out


static func _refill(season: LeagueSeason, exclude: Array) -> Array:
	var want := int(season.save.rules_for(SECOND).get("clubs", 16))
	if want <= 0:
		return []
	var have := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[SECOND]).get("n", 0))
	var need := want - have
	if need <= 0:
		return []
	var picks: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE country = 'GRE' AND competition_id = ? "
			+ "AND stub = 1 AND reserve_of = '' ORDER BY tier ASC, name ASC;", [CUP]):
		var club_id := str(row["id"])
		if picks.size() >= need:
			break
		if exclude.has(club_id):
			continue
		picks.append(club_id)
	for club_id in picks:
		LeaguePyramid.move_club(str(club_id), SECOND)
	if not picks.is_empty():
		var marks: Array = []
		for i in range(picks.size()):
			marks.append("?")
		PLDatabase.execute(
			"UPDATE club SET stub = 0, tier = 0 WHERE id IN (%s);" % ",".join(PackedStringArray(marks)),
			picks)
	return picks


static func _to_cup_stub(club_id: String) -> void:
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
		[club_id])
	PLDatabase.execute(
		"UPDATE club SET competition_id = ?, stub = 1, tier = ? WHERE id = ?;",
		[CUP, CUP_TIER, club_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "VALUES (?, 'club', ?, 'R1');", [CUP, club_id])
