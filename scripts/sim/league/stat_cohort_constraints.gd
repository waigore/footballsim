class_name StatCohortConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["writes", "cache", "profile", "average"]
const DOMAIN := "stat-cohorts"

const ID_WRITES := "C-STAT-01"
const ID_CACHE := "C-STAT-05"
const ID_PROFILE := "C-STAT-06"
const ID_AVERAGE := "C-STAT-07"

const TOL := 0.000001
const MAX := 99.0

static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"writes":
			found = _writes(record)
		"cache":
			found = _cache(record)
		"profile":
			found = _profile(record)
		"average":
			found = _average(record)
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func audit_record(record: Dictionary) -> Dictionary:
	return audit(str(record.get("scope", "")), record)


static func sample(scope: String) -> Dictionary:
	match scope:
		"writes":
			return {"scope": "writes", "epoch_before": 3, "epoch_after": 3,
				"stamp_before": 7, "stamp_after": 7, "executes": 0,
				"sqlite_bytes_same": true, "save_bytes_same": true,
				"save_meta_same": true, "archive_same": true}
		"cache":
			return {"scope": "cache", "repeat_queries": 0, "queries_per_cohort": 1,
				"repeat_identical": true, "cleared_on_epoch": true,
				"cleared_on_stamp": true}
		"profile":
			return {"scope": "profile", "role": "CM", "mode": "FACE", "is_keeper": false,
				"face": [70, 65, 60, 68, 55, 75], "gk": [60, 58, 55, 62, 70],
				"subs": _sample_subs(), "labels": AttrDefs.FACE_HEADS.duplicate(),
				"values": [70.0, 65.0, 60.0, 68.0, 55.0, 75.0], "repeat_identical": true}
		"average":
			return _sample_average()
	return {}


static func from_overrides(scope: String, overrides: Dictionary) -> Dictionary:
	var record := sample(scope)
	record["scope"] = scope
	for key in overrides:
		record[key] = overrides[key]
	return record


static func checked_ids() -> Array:
	return [ID_WRITES, ID_CACHE, ID_PROFILE, ID_AVERAGE]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("stat_cohorts")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)


static func profile_record(player_id: String, mode: String = "FACE",
		role: String = "") -> Dictionary:
	var found := StatRadar.shared().profile(player_id, mode, role)
	if found.is_empty():
		return {}
	var row := PLDatabase.row("SELECT role, pac, sho, pas, dri, def, phy, gk_div, gk_han, "
		+ "gk_kic, gk_ref, gk_spd, subs FROM player WHERE id = ?;", [player_id])
	var again := StatRadar.shared().profile(player_id, mode, role)
	var face: Array = []
	for key in AttrDefs.FACE_KEYS:
		face.append(row.get(str(key), null))
	var gk: Array = []
	for key in AttrDefs.GLOVE_COLUMNS:
		gk.append(row.get(str(key), null))
	var owner_role := str(row.get("role", "")) if role == "" else role
	return {
		"scope": "profile", "player_id": player_id, "role": owner_role,
		"mode": str(found.get("mode", "FACE")),
		"is_keeper": bool(found.get("is_keeper", false)),
		"face": face, "gk": gk, "subs": _parse_subs(row.get("subs")),
		"labels": found.get("labels", []), "values": found.get("values", []),
		"repeat_identical": str(found.get("values", [])) == str(again.get("values", [])),
	}


static func average_record(kind: String, scope_id: String, role: String,
		mode: String = "FACE") -> Dictionary:
	var avg := _average_call(kind, scope_id, role, mode)
	var again := _average_call(kind, scope_id, role, mode)
	var competition_kind := "league"
	if kind == "league":
		competition_kind = ""
		if scope_id != "":
			var info := PLRepositoryCatalogue.shared().competition(scope_id)
			if not info.is_empty():
				var rules: Variant = info.get("rules", {})
				if rules is Dictionary:
					competition_kind = str((rules as Dictionary).get("kind", "league"))
				else:
					competition_kind = "league"
	return {
		"scope": "average", "role": role, "mode": "GROUPS" if mode == "GROUPS" else "FACE",
		"scope_kind": kind, "scope_id": scope_id,
		"competition_kind": competition_kind,
		"available": bool(avg.get("available", false)),
		"count": int(avg.get("count", 0)),
		"labels": avg.get("labels", []), "values": avg.get("values", []),
		"rows": _raw_rows(kind, scope_id),
		"repeat_identical": str(avg.get("values", [])) == str(again.get("values", [])),
	}


static func _average_call(kind: String, scope_id: String, role: String,
		mode: String) -> Dictionary:
	if kind == "club":
		return StatRadar.shared().squad_average(scope_id, role, mode)
	return StatRadar.shared().league_average(scope_id, role, mode)


static func _writes(record: Dictionary) -> Array:
	var found: Array = []
	if int(record.get("epoch_before", 0)) != int(record.get("epoch_after", 0)):
		found.append(breach(ID_WRITES, "db_epoch moved across a radar read"))
	if int(record.get("stamp_before", 0)) != int(record.get("stamp_after", 0)):
		found.append(breach(ID_WRITES, "write_stamp moved across a radar read"))
	if int(record.get("executes", 0)) > 0:
		found.append(breach(ID_WRITES,
			"%d PLDatabase.execute call(s) ran on radar reads" % int(record.get("executes", 0))))
	if not bool(record.get("sqlite_bytes_same", true)):
		found.append(breach(ID_WRITES, "the SQLite database bytes changed"))
	if not bool(record.get("save_bytes_same", true)):
		found.append(breach(ID_WRITES, "the save file bytes changed"))
	if not bool(record.get("save_meta_same", true)):
		found.append(breach(ID_WRITES, "save_meta changed"))
	if not bool(record.get("archive_same", true)):
		found.append(breach(ID_WRITES, "SeasonArchive changed"))
	return found


static func _cache(record: Dictionary) -> Array:
	var found: Array = []
	if int(record.get("repeat_queries", 0)) > 0:
		found.append(breach(ID_CACHE,
			"%d new SQL queries ran on repeated radar reads" % int(record.get("repeat_queries", 0))))
	if not bool(record.get("repeat_identical", true)):
		found.append(breach(ID_CACHE, "repeated reads returned different results"))
	if int(record.get("queries_per_cohort", 1)) > 1:
		found.append(breach(ID_CACHE,
			"a cohort read issued %d queries instead of one batch" % int(
				record.get("queries_per_cohort", 0))))
	if not bool(record.get("cleared_on_epoch", true)):
		found.append(breach(ID_CACHE, "a db_epoch change kept the cached cohort"))
	if not bool(record.get("cleared_on_stamp", true)):
		found.append(breach(ID_CACHE, "a write_stamp change kept the cached cohort"))
	return found


static func _profile(record: Dictionary) -> Array:
	var found: Array = []
	var role := str(record.get("role", "CM"))
	var keeper := role == "GK"
	var mode := str(record.get("mode", "FACE"))
	if bool(record.get("is_keeper", keeper)) != keeper:
		found.append(breach(ID_PROFILE, "is_keeper disagrees with the role %s" % role))
	var labels: Array = record.get("labels", [])
	_check_labels(found, ID_PROFILE, labels, _expected_labels(keeper, mode))
	if not bool(record.get("repeat_identical", true)):
		found.append(breach(ID_PROFILE, "repeated profile calls returned different values"))
	_check_values(found, ID_PROFILE, record.get("values", []),
		_expected_profile(record, keeper, mode))
	return found


static func _average(record: Dictionary) -> Array:
	var found: Array = []
	var role := str(record.get("role", "CM"))
	var keeper := role == "GK"
	var mode := str(record.get("mode", "FACE"))
	var scope_kind := str(record.get("scope_kind", "club"))
	var scope_id := str(record.get("scope_id", ""))
	var rows: Array = record.get("rows", [])
	var eligible := scope_id != "" and not rows.is_empty()
	if scope_kind == "league" and str(record.get("competition_kind", "league")) != "league":
		eligible = false
	var expected: Dictionary = _expected_average(rows, keeper, mode) if eligible else {}
	var available := bool(record.get("available", false))
	if not bool(record.get("repeat_identical", true)):
		found.append(breach(ID_AVERAGE, "repeated average calls returned different values"))
	if expected.is_empty():
		if available:
			found.append(breach(ID_AVERAGE,
				"an empty or ineligible cohort (%s %s) returned an average"
				% [scope_kind, scope_id]))
		if int(record.get("count", 0)) != 0 or not (record.get("values", []) as Array).is_empty():
			found.append(breach(ID_AVERAGE, "an unavailable cohort carried a count or values"))
		return found
	if not available:
		found.append(breach(ID_AVERAGE,
			"an eligible cohort (%s %s) returned no average" % [scope_kind, scope_id]))
		return found
	_check_labels(found, ID_AVERAGE, record.get("labels", []), _expected_labels(keeper, mode))
	if int(record.get("count", 0)) != int(expected["count"]):
		found.append(breach(ID_AVERAGE,
			"the cohort counted %d players, expected %d" % [
				int(record.get("count", 0)), int(expected["count"])]))
	_check_values(found, ID_AVERAGE, record.get("values", []), expected["values"])
	return found


static func _check_values(found: Array, raw_id: String, values: Array,
		expected: Array) -> void:
	if values.size() != expected.size():
		found.append(breach(raw_id, "the radar returned %d axes, expected %d"
			% [values.size(), expected.size()]))
		return
	for i in range(values.size()):
		var value: Variant = values[i]
		if not (value is float or value is int):
			found.append(breach(raw_id, "axis %d is not numeric" % i))
			continue
		var number := float(value)
		if number < 0.0 or number > MAX:
			found.append(breach(raw_id, "axis %d reads %.2f, outside 0..99" % [i, number]))
		var want := float(expected[i])
		if absf(number - want) > TOL:
			found.append(breach(raw_id, "axis %d reads %.4f, expected %.4f"
				% [i, number, want]))


static func _check_labels(found: Array, raw_id: String, labels: Array,
		expected: Array) -> void:
	if labels.size() != expected.size() or str(labels) != str(expected):
		found.append(breach(raw_id, "the axis labels %s drifted from %s"
			% [str(labels), str(expected)]))


static func _expected_labels(keeper: bool, mode: String) -> Array:
	if mode == "GROUPS":
		if keeper:
			return AttrDefs.KEEPER_GROUP_LABELS.duplicate()
		var out: Array = []
		for group in AttrDefs.GROUPS:
			out.append(str((group as Array)[0]))
		return out
	return AttrDefs.GLOVE_LABELS.duplicate() if keeper else AttrDefs.FACE_HEADS.duplicate()


static func _expected_profile(record: Dictionary, keeper: bool, mode: String) -> Array:
	var expected: Array = []
	if mode == "GROUPS":
		var subs: Dictionary = record.get("subs", {})
		if keeper:
			for key in AttrDefs.KEEPER_GROUP[1]:
				expected.append(clampf(float(int(subs.get(str(key), 0))), 0.0, MAX))
			return expected
		for group in AttrDefs.GROUPS:
			var members: Array = (group as Array)[1]
			var total := 0.0
			for key in members:
				total += float(int(subs.get(str(key), 0)))
			expected.append(clampf(total / float(members.size()), 0.0, MAX))
		return expected
	var raw: Array = record.get("gk", []) if keeper else record.get("face", [])
	for value in raw:
		expected.append(0.0 if value == null else clampf(float(value), 0.0, MAX))
	return expected


static func _expected_average(rows: Array, keeper: bool, mode: String) -> Dictionary:
	var count := 0
	var axes := 5 if keeper else 6
	var totals: Array = []
	var seen: Array = []
	for _i in range(axes):
		totals.append(0.0)
		seen.append(0)
	for raw in rows:
		var row: Dictionary = raw
		if keeper and str(row.get("role", "")) != "GK":
			continue
		var values := _raw_axis_values(row, keeper, mode)
		if values.size() != axes:
			return {}
		count += 1
		for i in range(axes):
			var value: Variant = values[i]
			if value == null:
				continue
			totals[i] = float(totals[i]) + float(value)
			seen[i] = int(seen[i]) + 1
	if count <= 0:
		return {}
	var out: Array = []
	for i in range(axes):
		if int(seen[i]) <= 0:
			return {}
		out.append(float(totals[i]) / float(seen[i]))
	return {"count": count, "values": out}


static func _raw_axis_values(row: Dictionary, keeper: bool, mode: String) -> Array:
	if mode == "GROUPS":
		var subs: Dictionary = row.get("subs", {})
		var out: Array = []
		if keeper:
			for key in AttrDefs.KEEPER_GROUP[1]:
				out.append(float(int(subs.get(str(key), 0))))
			return out
		for group in AttrDefs.GROUPS:
			var members: Array = (group as Array)[1]
			var total := 0.0
			for key in members:
				total += float(int(subs.get(str(key), 0)))
			out.append(total / float(members.size()))
		return out
	var out_face: Array = []
	var raw: Array = row.get("gk", []) if keeper else row.get("face", [])
	for value in raw:
		out_face.append(null if value == null else float(value))
	return out_face


static func _raw_rows(kind: String, scope_id: String) -> Array:
	if scope_id == "":
		return []
	var sql := "SELECT id, club_id, role, pac, sho, pas, dri, def, phy, gk_div, gk_han, " \
		+ "gk_kic, gk_ref, gk_spd, subs FROM player "
	if kind == "club":
		sql += "WHERE club_id = ? ORDER BY id;"
	else:
		sql += "WHERE club_id IN (SELECT id FROM club WHERE competition_id = ?) ORDER BY id;"
	var out: Array = []
	for raw in PLDatabase.rows(sql, [scope_id]):
		var row: Dictionary = raw
		var face: Array = []
		for key in AttrDefs.FACE_KEYS:
			face.append(row.get(str(key), null))
		var gk: Array = []
		for key in AttrDefs.GLOVE_COLUMNS:
			gk.append(row.get(str(key), null))
		out.append({"id": str(row.get("id", "")), "role": str(row.get("role", "")),
			"face": face, "gk": gk, "subs": _parse_subs(row.get("subs"))})
	return out


static func _parse_subs(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var text := str(raw) if raw != null else ""
	if text == "":
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


static func _sample_subs() -> Dictionary:
	var out := {}
	for key in FCRatings.sub_stat_keys():
		out[str(key)] = 50
	return out


static func _sample_average() -> Dictionary:
	var subs := _sample_subs()
	var rows: Array = [
		{"role": "CM", "face": [70, 65, 60, 68, 55, 75], "gk": [60, 58, 55, 62, 70],
			"subs": subs},
		{"role": "CM", "face": [50, 55, 60, 62, 45, 65], "gk": [50, 48, 45, 52, 60],
			"subs": subs},
	]
	return {"scope": "average", "role": "CM", "mode": "FACE", "scope_kind": "club",
		"scope_id": "ENG-MUN1", "competition_kind": "league", "available": true,
		"count": 2, "labels": AttrDefs.FACE_HEADS.duplicate(),
		"values": [60.0, 60.0, 60.0, 65.0, 50.0, 70.0], "rows": rows,
		"repeat_identical": true}
