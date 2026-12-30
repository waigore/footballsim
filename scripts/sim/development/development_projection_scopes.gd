class_name DevelopmentProjectionScopes
extends RefCounted


const EPS := 0.0001
const SUBS_TOL := 0.000001

const CASES := [
	{
		"player_id": "PROJ-CM", "role": "CM", "level": 60, "room": 20,
		"peak_age": 27.0, "from_age": 22.0, "to_age": 29.0,
		"grades": {"facilities": 4, "coaching": 4, "mentoring": 3},
		"has_mentor": true, "free_agent": false, "intl_rep": 1,
		"curve_seed": 901, "save_seed": 3001,
	},
	{
		"player_id": "PROJ-GK", "role": "GK", "level": 62, "room": 18,
		"peak_age": 29.5, "from_age": 24.0, "to_age": 33.0,
		"grades": {"facilities": 3, "coaching": 5, "mentoring": 4},
		"has_mentor": true, "free_agent": false, "intl_rep": 4,
		"curve_seed": 902, "save_seed": 3002,
	},
	{
		"player_id": "PROJ-FA", "role": "ST", "level": 58, "room": 16,
		"peak_age": 26.0, "from_age": 20.0, "to_age": 31.0,
		"grades": {"facilities": 5, "coaching": 5, "mentoring": 5},
		"has_mentor": true, "free_agent": true, "intl_rep": 1,
		"curve_seed": 903, "save_seed": 3003,
	},
	{
		"player_id": "PROJ-ZERO", "role": "CM", "level": 60, "room": 20,
		"peak_age": 27.0, "from_age": 24.0, "to_age": 24.0,
		"grades": {"facilities": 3, "coaching": 3, "mentoring": 3},
		"has_mentor": false, "free_agent": false, "intl_rep": 1,
		"curve_seed": 904, "save_seed": 3004,
	},
]


static var _clean: Array = []
static var _clean_ready := false


static func projection(ctx: Dictionary = {}) -> Array:
	if ctx.is_empty():
		if not _clean_ready:
			_clean = _projection({})
			_clean_ready = true
		return _clean.duplicate(true)
	return _projection(ctx)


static func clear_cache() -> void:
	_clean = []
	_clean_ready = false


static func _projection(ctx: Dictionary) -> Array:
	var found: Array = []
	for raw_case in CASES:
		var item: Dictionary = raw_case
		var role := str(item.get("role", "CM"))
		var subs := _subs(role, int(item.get("level", 60)))
		var ceiling := _ceiling(subs, role, int(item.get("room", 20)))
		var floor_map := _floor(subs)
		var grades: Dictionary = item.get("grades", {})
		var has_mentor := bool(item.get("has_mentor", false))
		var free_agent := bool(item.get("free_agent", false))
		var from_age := float(item.get("from_age", 18.0))
		var to_age := float(item.get("to_age", 30.0))
		var peak := float(item.get("peak_age", 27.0))
		var seed := int(item.get("curve_seed", 0))
		var player_id := str(item.get("player_id", ""))
		var save_seed := int(item.get("save_seed", 0))
		var actual := DevelopmentCurve.project(subs, ceiling, floor_map, peak, role, grades,
			has_mentor, from_age, to_age, seed, player_id, save_seed, free_agent)
		var mentor_ok := true
		if free_agent and has_mentor:
			var no_mentor := DevelopmentCurve.project(subs, ceiling, floor_map, peak, role,
				grades, false, from_age, to_age, seed, player_id, save_seed, true)
			mentor_ok = _same_curve(actual, no_mentor)
			if bool(ctx.get("free_agent_mentored", false)):
				mentor_ok = false
		if bool(ctx.get("point_zero_stepped", false)):
			actual = _stepped_zero(actual, subs, role)
		if bool(ctx.get("free_agent_grows", false)) and free_agent:
			actual = _grown_free(actual, subs, role)
		var oracle := _oracle(subs, ceiling, floor_map, peak, role, grades, has_mentor,
			from_age, to_age, free_agent)
		found.append_array(_check_curve(actual, oracle, subs, role, from_age, peak,
			player_id, free_agent, mentor_ok))
		var intl_rep := int(item.get("intl_rep", 1))
		var cards := DevelopmentCurve.project_cards(subs, ceiling, floor_map, peak, role,
			grades, has_mentor, from_age, to_age, intl_rep, seed, player_id, save_seed,
			free_agent)
		if ctx.has("card_offset"):
			cards = _offset_cards(cards, int(ctx["card_offset"]))
		var expected_rep := 1 if bool(ctx.get("ignore_intl_rep", false)) else intl_rep
		found.append_array(_check_cards(cards, subs, role, expected_rep, player_id))
	return found


static func _check_curve(actual: Array, oracle: Array, subs: Dictionary, role: String,
		from_age: float, peak: float, player_id: String, free_agent: bool,
		mentor_ok: bool) -> Array:
	var found: Array = []
	if actual.is_empty():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
			"%s projection emitted no points" % player_id))
		return found
	var first: Dictionary = actual[0]
	if absf(float(first.get("age", -1.0)) - from_age) > EPS:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
			"%s projection did not start at %f" % [player_id, from_age]))
	var first_subs: Dictionary = first.get("subs", {})
	for key in subs:
		if absf(float(first_subs.get(key, 0.0)) - float(subs[key])) > SUBS_TOL:
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
				"%s point zero was stepped" % player_id))
			break
	if actual.size() != oracle.size():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
			"%s emitted %d yearly points instead of %d" % [player_id, actual.size(), oracle.size()]))
	else:
		var mismatch := _first_mismatch(actual, oracle, subs)
		if mismatch != "":
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
				mismatch))
	if free_agent:
		if not mentor_ok:
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
				"%s free agent received mentoring" % player_id))
		var rise := _first_rise(actual, subs, role)
		if rise != "":
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
				"%s free agent grew at %s" % [player_id, rise]))
		if not _free_declined(actual, subs, role, peak, from_age):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
				"%s free agent did not decline after the peak" % player_id))
	return found


static func _check_cards(cards: Array, subs: Dictionary, role: String, intl_rep: int,
		player_id: String) -> Array:
	var found: Array = []
	if cards.is_empty():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
			"%s cards emitted no points" % player_id))
		return found
	for raw in cards:
		var point: Dictionary = raw
		var point_subs: Dictionary = point.get("subs", {})
		for key in subs:
			var value: Variant = point_subs.get(key)
			if not point_subs.has(key) or typeof(value) != TYPE_INT:
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
					"%s card has a non-integer sub-stat" % player_id))
				return found
			if int(value) < 1 or int(value) > 99:
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
					"%s card sub-stat left one to ninety-nine" % player_id))
				return found
			if DevelopmentFamilies.frozen(str(key), role) \
					and int(value) != int(subs[key]):
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
					"%s card moved a frozen glove" % player_id))
				return found
		var card := FCRatings.card(point_subs, role, intl_rep)
		if int(point.get("ovr", -1)) != int(card["ovr"]):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_PROJECTION,
				"%s card overall disagrees at age %s" % [player_id, str(point.get("age", ""))]))
			return found
	return found


static func _oracle(subs: Dictionary, ceiling: Dictionary, floor_map: Dictionary,
		peak_age: float, role: String, grades: Dictionary, has_mentor: bool,
		from_age: float, to_age: float, free_agent: bool) -> Array:
	if from_age > to_age + EPS:
		return []
	var facilities := int(grades.get("facilities", 3))
	var coaching := int(grades.get("coaching", 3))
	var mentoring := int(grades.get("mentoring", 3))
	var up := DevelopmentCurve.env_up(facilities, coaching)
	var down := DevelopmentCurve.env_down(facilities, coaching)
	var mentor_value := DevelopmentCurve.MENTOR_BASE \
		if free_agent else DevelopmentCurve.mentor(mentoring, has_mentor)
	var current := {}
	for raw_key in subs:
		current[str(raw_key)] = float(subs[raw_key])
	var out: Array = [{"age": from_age, "subs": current.duplicate()}]
	var years := int(floor(to_age - from_age + EPS))
	for year in range(years):
		for month in range(1, 13):
			var step_age := from_age + float(year * 12 + month) / 12.0
			for raw_key in current:
				var key := str(raw_key)
				if DevelopmentFamilies.frozen(key, role):
					continue
				var family := DevelopmentFamilies.family_of(key)
				var f_peak := DevelopmentCurve.family_peak(peak_age, family)
				var value := DevelopmentCurve.phase(step_age, f_peak)
				if free_agent and value > 0.0:
					continue
				var env := up if value > 0.0 \
					else (DevelopmentCurve.FREE_AGENT_DOWN if free_agent else down)
				current[key] = DevelopmentCurve.step_sub(float(current[key]),
					float(ceiling.get(key, DevelopmentCurve.MAX_SUB)),
					float(floor_map.get(key, DevelopmentCurve.MIN_SUB)), value, env,
					mentor_value, 1.0)
		out.append({"age": from_age + float(year + 1), "subs": current.duplicate()})
	return out


static func _subs(role: String, level: int) -> Dictionary:
	var out := {}
	for raw_key in DevelopmentFamilies.keys():
		var key := str(raw_key)
		out[key] = DevelopmentArchetypes.GLOVE_VALUE \
			if DevelopmentFamilies.frozen(key, role) else level
	return out


static func _ceiling(subs: Dictionary, role: String, room: int) -> Dictionary:
	var out := {}
	for raw_key in subs:
		var key := str(raw_key)
		var start := int(subs[key])
		out[key] = start if DevelopmentFamilies.frozen(key, role) \
			else mini(FCRatings.MAX, start + room)
	return out


static func _floor(subs: Dictionary) -> Dictionary:
	var out := {}
	for raw_key in subs:
		var key := str(raw_key)
		out[key] = clampf(0.55 * float(subs[key]), 20.0, 55.0)
	return out


static func _same_curve(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index in range(left.size()):
		var a: Dictionary = left[index]
		var b: Dictionary = right[index]
		if absf(float(a.get("age", 0.0)) - float(b.get("age", 0.0))) > EPS:
			return false
		var a_subs: Dictionary = a.get("subs", {})
		var b_subs: Dictionary = b.get("subs", {})
		if a_subs.size() != b_subs.size():
			return false
		for key in a_subs:
			if absf(float(a_subs[key]) - float(b_subs.get(key, 0.0))) > SUBS_TOL:
				return false
	return true


static func _first_mismatch(actual: Array, oracle: Array, subs: Dictionary) -> String:
	for index in range(actual.size()):
		var a: Dictionary = actual[index]
		var o: Dictionary = oracle[index]
		if absf(float(a.get("age", 0.0)) - float(o.get("age", 0.0))) > EPS:
			return "yearly age %s disagrees with the monthly ticks" % str(a.get("age", ""))
		var a_subs: Dictionary = a.get("subs", {})
		var o_subs: Dictionary = o.get("subs", {})
		for key in subs:
			if absf(float(a_subs.get(key, 0.0)) - float(o_subs.get(key, 0.0))) > SUBS_TOL:
				return "monthly-step parity drifted at %s on age %s" % [
					str(key), str(a.get("age", ""))]
	return ""


static func _first_rise(actual: Array, subs: Dictionary, role: String) -> String:
	for index in range(1, actual.size()):
		var prev: Dictionary = (actual[index - 1] as Dictionary).get("subs", {})
		var cur: Dictionary = (actual[index] as Dictionary).get("subs", {})
		for key in subs:
			if DevelopmentFamilies.frozen(str(key), role):
				continue
			if float(cur.get(key, 0.0)) > float(prev.get(key, 0.0)) + SUBS_TOL:
				return str(key)
	return ""


static func _free_declined(actual: Array, subs: Dictionary, role: String, peak: float,
		from_age: float) -> bool:
	if actual.size() <= 1:
		return true
	var peak_index := clampi(int(round(peak - from_age)), 0, actual.size() - 1)
	var high: Dictionary = (actual[peak_index] as Dictionary).get("subs", {})
	var tail: Dictionary = (actual[actual.size() - 1] as Dictionary).get("subs", {})
	for key in subs:
		if DevelopmentFamilies.frozen(str(key), role):
			continue
		if float(tail.get(key, 0.0)) < float(high.get(key, 0.0)) - SUBS_TOL:
			return true
	return false


static func _stepped_zero(actual: Array, subs: Dictionary, role: String) -> Array:
	var copy: Array = actual.duplicate(true)
	if copy.is_empty():
		return copy
	var first_subs: Dictionary = (copy[0] as Dictionary).get("subs", {})
	for key in subs:
		if not DevelopmentFamilies.frozen(str(key), role):
			first_subs[str(key)] = float(first_subs.get(str(key), 0.0)) + 0.25
			break
	return copy


static func _grown_free(actual: Array, subs: Dictionary, role: String) -> Array:
	var copy: Array = actual.duplicate(true)
	if copy.size() < 2:
		return copy
	var prev: Dictionary = (copy[0] as Dictionary).get("subs", {})
	var next: Dictionary = (copy[1] as Dictionary).get("subs", {})
	for key in subs:
		if not DevelopmentFamilies.frozen(str(key), role):
			next[str(key)] = float(prev.get(str(key), 0.0)) + 0.25
			break
	return copy


static func _offset_cards(cards: Array, offset: int) -> Array:
	var copy: Array = cards.duplicate(true)
	for raw in copy:
		var point: Dictionary = raw
		point["ovr"] = int(point.get("ovr", 0)) + offset
	return copy
