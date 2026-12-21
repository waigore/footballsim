class_name ReserveFloor
extends RefCounted


const CZECH := {"second": "CZ2", "cup": "CZC", "meta": "cze_dropped",
	"label": "SENIOR ENTERED THE TIER", "country": "CZE", "cup_tier": 3,
	"payload": "cze_b_drop"}
const AUSTRIA := {"second": "AL2", "cup": "OFC", "meta": "aut_dropped",
	"label": "SENIOR ENTERED THE TIER", "country": "AUT", "cup_tier": 3,
	"payload": "aut_b_drop"}
const FLOORS := [CZECH, AUSTRIA]


static func reason(save: LeagueSave, club_id: String, spec: Dictionary) -> String:
	return ReserveBTeams.reason(save, club_id, str(spec["meta"]), str(spec["label"]))


static func reason_any(save: LeagueSave, club_id: String) -> String:
	for spec in FLOORS:
		var found := reason(save, club_id, spec)
		if found != "":
			return found
	return ""


static func resolve_all(season: LeagueSeason, payload: Dictionary) -> void:
	for spec in FLOORS:
		var drop := resolve(season, spec)
		if not drop.is_empty():
			payload[str(spec["payload"])] = drop


static func resolve(season: LeagueSeason, spec: Dictionary) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	var second := str(spec["second"])
	if not season.save.ensure_open() or not season.save.actives.has(second):
		return {}
	if season.record.fixtures.unplayed() > 0:
		return {}
	var meta := str(spec["meta"])
	var out := {"floor": [], "dropped": [], "refilled": []}
	var clashes := ReserveBTeams.clashes(season.save.actives, second, str(spec["label"]))
	var floor_ids := floor_clubs(season, second)
	for club_id in floor_ids:
		_to_cup_stub(club_id, spec)
		(out["floor"] as Array).append(club_id)
	var names: Array = str(season.save.meta.get(meta, "")).split(",", false)
	for clash in clashes:
		var filial := str((clash as Dictionary)["filial"])
		if not names.has(filial):
			names.append(filial)
		if not floor_ids.has(filial):
			_to_cup_stub(filial, spec)
		(out["dropped"] as Array).append(filial)
	if not clashes.is_empty():
		season.save.put_meta(meta, ",".join(PackedStringArray(names)))
	out["refilled"] = _refill(season, spec, floor_ids + (out["dropped"] as Array))
	PLRepository.shared().invalidate()
	if (out["floor"] as Array).is_empty() and (out["dropped"] as Array).is_empty() \
			and (out["refilled"] as Array).is_empty():
		return {}
	return out


static func floor_clubs(season: LeagueSeason, second: String) -> Array:
	var floor_places := int(season.save.rules_for(second).get("floor_places", 0))
	if floor_places <= 0:
		return []
	var table: Array = season.record.standings.table(second)
	if table.size() < floor_places:
		return []
	var out: Array = []
	for i in range(table.size() - floor_places, table.size()):
		out.append(str((table[i] as Dictionary)["club_id"]))
	return out


static func _refill(season: LeagueSeason, spec: Dictionary, exclude: Array) -> Array:
	var second := str(spec["second"])
	var want := int(season.save.rules_for(second).get("clubs", 16))
	var have := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[second]).get("n", 0))
	var need := want - have
	if want <= 0 or need <= 0:
		return []
	var picks: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE country = ? AND competition_id = ? "
			+ "AND stub = 1 AND reserve_of = '' ORDER BY tier ASC, name ASC;",
			[str(spec["country"]), str(spec["cup"])]):
		var club_id := str(row["id"])
		if picks.size() >= need:
			break
		if exclude.has(club_id) or str(row["name"]).ends_with(" B"):
			continue
		picks.append(club_id)
	for club_id in picks:
		LeaguePyramid.move_club(str(club_id), second)
	if not picks.is_empty():
		var marks: Array = []
		for i in range(picks.size()):
			marks.append("?")
		PLDatabase.execute(
			"UPDATE club SET stub = 0, tier = 0 WHERE id IN (%s);" % ",".join(PackedStringArray(marks)),
			picks)
	return picks


static func _to_cup_stub(club_id: String, spec: Dictionary) -> void:
	var cup := str(spec["cup"])
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
		[club_id])
	PLDatabase.execute(
		"UPDATE club SET competition_id = ?, stub = 1, tier = ? WHERE id = ?;",
		[cup, int(spec["cup_tier"]), club_id])
	if ReserveBTeams.is_filial(club_id):
		return
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "VALUES (?, 'club', ?, 'R1');", [cup, club_id])
