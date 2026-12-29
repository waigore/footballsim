class_name StatRadar
extends RefCounted


const FACE := "FACE"
const GROUPS := "GROUPS"
const MAX := 99.0

const COLUMNS := ("SELECT id, club_id, role, pac, sho, pas, dri, def, phy, "
	+ "gk_div, gk_han, gk_kic, gk_ref, gk_spd, subs FROM player ")

static var _shared: StatRadar = null

var _epoch := -1
var _stamp := -1
var _cache: Dictionary = {}


static func shared() -> StatRadar:
	if _shared == null:
		_shared = StatRadar.new()
	return _shared


func invalidate() -> void:
	_cache.clear()
	_epoch = -1
	_stamp = -1


func profile(player_id: String, mode: String = FACE, role: String = "") -> Dictionary:
	_fresh()
	if player_id == "":
		return {}
	var read_mode := _mode(mode)
	var key := "profile|%s|%s|%s" % [player_id, read_mode, role]
	if _cache.has(key):
		return (_cache[key] as Dictionary).duplicate(true)
	var row := PLDatabase.row(COLUMNS + "WHERE id = ?;", [player_id])
	var out := {}
	if not row.is_empty():
		var keeper: bool = str(row.get("role", "")) == "GK" if role == "" else role == "GK"
		out = _profile_row(player_id, row, keeper, read_mode)
	_cache[key] = out.duplicate(true)
	return out


func squad_average(club_id: String, role: String, mode: String = FACE) -> Dictionary:
	_fresh()
	if club_id == "":
		return {}
	return _average("club", club_id, role, _mode(mode), "club")


func league_average(competition_id: String, role: String, mode: String = FACE) -> Dictionary:
	_fresh()
	if competition_id == "":
		return {}
	var info := PLRepositoryCatalogue.shared().competition(competition_id)
	if info.is_empty():
		return {}
	var rules: Variant = info.get("rules", {})
	if rules is Dictionary and str((rules as Dictionary).get("kind", "league")) != "league":
		return {}
	return _average("league", competition_id, role, _mode(mode), "league")


func _fresh() -> void:
	if _epoch != PLDatabase.db_epoch or _stamp != PLDatabase.write_stamp:
		_cache.clear()
		_epoch = PLDatabase.db_epoch
		_stamp = PLDatabase.write_stamp


static func _mode(mode: String) -> String:
	return GROUPS if mode == GROUPS else FACE


static func _number(raw: Variant) -> float:
	if raw == null:
		return 0.0
	return clampf(float(int(raw)), 0.0, MAX)


static func _axis(value: Variant) -> Variant:
	if value == null:
		return null
	return clampf(float(value), 0.0, MAX)


static func _subs(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var text := str(raw) if raw != null else ""
	if text == "":
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


static func _labels(keeper: bool, mode: String) -> Array:
	if mode == GROUPS:
		if keeper:
			return AttrDefs.KEEPER_GROUP_LABELS.duplicate()
		var out: Array = []
		for group in AttrDefs.GROUPS:
			out.append(str((group as Array)[0]))
		return out
	return AttrDefs.GLOVE_LABELS.duplicate() if keeper else AttrDefs.FACE_HEADS.duplicate()


static func _face_values(row: Dictionary, keeper: bool) -> Array:
	var out: Array = []
	if keeper:
		for key in AttrDefs.GLOVE_COLUMNS:
			out.append(_number(row.get(str(key), null)))
		return out
	for key in AttrDefs.FACE_KEYS:
		out.append(_number(row.get(str(key), null)))
	return out


static func _group_values(subs: Dictionary, keeper: bool) -> Array:
	var out: Array = []
	if keeper:
		for key in AttrDefs.KEEPER_GROUP[1]:
			out.append(clampf(float(int(subs.get(str(key), 0))), 0.0, MAX))
		return out
	for group in AttrDefs.GROUPS:
		var members: Array = (group as Array)[1]
		var total := 0.0
		for key in members:
			total += float(int(subs.get(str(key), 0)))
		out.append(clampf(total / float(members.size()), 0.0, MAX))
	return out


func _profile_row(player_id: String, row: Dictionary, keeper: bool, mode: String) -> Dictionary:
	var subs := _subs(row.get("subs"))
	if mode == GROUPS:
		return {"id": player_id, "is_keeper": keeper, "mode": GROUPS,
			"labels": _labels(keeper, GROUPS), "values": _group_values(subs, keeper),
			"source": "subs"}
	return {"id": player_id, "is_keeper": keeper, "mode": FACE,
		"labels": _labels(keeper, FACE), "values": _face_values(row, keeper),
		"source": "player"}


func _average(kind: String, scope_id: String, role: String, mode: String,
		scope: String) -> Dictionary:
	var rows := _cohort(kind, scope_id)
	if rows.is_empty():
		return {}
	var keeper := role == "GK"
	var count := 0
	var labels := _labels(keeper, mode)
	var totals: Array = []
	var seen: Array = []
	for _label in labels:
		totals.append(0.0)
		seen.append(0)
	for raw in rows:
		var entry: Dictionary = raw
		if keeper and str(entry.get("role", "")) != "GK":
			continue
		var values := _axis_values(entry, keeper, mode)
		if values.size() != totals.size():
			continue
		count += 1
		for i in range(values.size()):
			var value: Variant = values[i]
			if value == null:
				continue
			totals[i] = float(totals[i]) + float(value)
			seen[i] = int(seen[i]) + 1
	if count <= 0:
		return {}
	var out: Array = []
	for i in range(totals.size()):
		if int(seen[i]) <= 0:
			return {}
		out.append(float(totals[i]) / float(seen[i]))
	return {"available": true, "count": count, "scope": scope, "scope_id": scope_id,
		"labels": labels, "values": out}


static func _axis_values(entry: Dictionary, keeper: bool, mode: String) -> Array:
	if mode == GROUPS:
		return entry.get("keeper_group") if keeper else entry.get("group")
	return entry.get("gk") if keeper else entry.get("face")


func _cohort(kind: String, scope_id: String) -> Array:
	var key := "%s|%s" % [kind, scope_id]
	if _cache.has(key):
		return _cache[key]
	var sql := COLUMNS
	if kind == "club":
		sql += "WHERE club_id = ? ORDER BY id;"
	else:
		sql += "WHERE club_id IN (SELECT id FROM club WHERE competition_id = ?) ORDER BY id;"
	var parsed := _parse(PLDatabase.rows(sql, [scope_id]))
	_cache[key] = parsed
	return parsed


static func _parse(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var subs := _subs(row.get("subs"))
		var face: Array = []
		for key in AttrDefs.FACE_KEYS:
			face.append(_axis(row.get(str(key), null)))
		var gk: Array = []
		for key in AttrDefs.GLOVE_COLUMNS:
			gk.append(_axis(row.get(str(key), null)))
		var group: Array = []
		for info in AttrDefs.GROUPS:
			var members: Array = (info as Array)[1]
			var total := 0.0
			for key in members:
				total += float(int(subs.get(str(key), 0)))
			group.append(clampf(total / float(members.size()), 0.0, MAX))
		var keeper_group: Array = []
		for key in AttrDefs.KEEPER_GROUP[1]:
			keeper_group.append(clampf(float(int(subs.get(str(key), 0))), 0.0, MAX))
		out.append({"id": str(row.get("id", "")), "role": str(row.get("role", "")),
			"face": face, "gk": gk, "group": group, "keeper_group": keeper_group})
	return out
