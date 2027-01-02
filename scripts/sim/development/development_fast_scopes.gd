class_name DevelopmentFastScopes
extends RefCounted


const DEFAULT_CASES := [
	{"player_id": "FAST-ST", "role": "ST", "cycle": "", "played_index": 1, "intl_rep": 1,
		"level": 58, "step": 3, "room": 14, "with_ceiling": false},
	{"player_id": "FAST-GK", "role": "GK", "cycle": "europe", "played_index": 2,
		"intl_rep": 2, "level": 60, "step": 3, "room": 12, "with_ceiling": true},
]

static var _clean: Array = []
static var _clean_ready := false


static func fast(ctx: Dictionary = {}) -> Array:
	if ctx.is_empty():
		if not _clean_ready:
			_clean = _run(_build_cases(), {})
			_clean_ready = true
		return _clean.duplicate(true)
	var cases: Array = ctx.get("cases", _build_cases())
	return _run(cases, ctx)


static func _run(cases: Array, flags: Dictionary) -> Array:
	var found: Array = []
	for raw in cases:
		if raw is Dictionary:
			found.append_array(_check_case(_prepare(raw, flags)))
	return found


static func _build_cases() -> Array:
	var out: Array = []
	for raw in DEFAULT_CASES:
		out.append(_case(raw))
	return out


static func _case(spec: Dictionary) -> Dictionary:
	var role := str(spec.get("role", "ST"))
	var level := int(spec.get("level", 58))
	var step := int(spec.get("step", 3))
	var room := int(spec.get("room", 14))
	var with_ceiling := bool(spec.get("with_ceiling", false))
	var cycle := str(spec.get("cycle", ""))
	var played := int(spec.get("played_index", 0))
	var intl := int(spec.get("intl_rep", 1))
	var before := _subs(level, role)
	var after := _step_subs(before, step, role)
	var before_ovr := int(FCRatings.card(before, role, intl)["ovr"])
	var after_ovr := int(FCRatings.card(after, role, intl)["ovr"])
	var exact := {}
	for key in DevelopmentConstraints.SUB_KEYS:
		exact[key] = float(int(after[key])) - 0.3
	var item := {
		"player_id": str(spec.get("player_id", "")), "role": role, "cycle": cycle,
		"played_index": played, "intl_rep": intl,
		"before": {"subs": before, "ovr": before_ovr},
		"after": {"subs": after, "ovr": after_ovr, "exact": exact},
		"guard_key": FastDevelopment.GUARD_KEY % (cycle if cycle != "" else "single"),
		"guard_stored": str(played),
		"repeat": {"skipped": true, "subs": after.duplicate(), "ovr": after_ovr},
		"twin": {"subs": after.duplicate(), "ovr": after_ovr},
	}
	if with_ceiling:
		var ceiling := {}
		for key in DevelopmentConstraints.SUB_KEYS:
			var value := int(before[key])
			ceiling[key] = value if DevelopmentFamilies.frozen(key, role) \
				else mini(99, value + room)
		item["ceiling"] = ceiling
	else:
		item["potential"] = before_ovr + room
	return item


static func _subs(level: int, role: String) -> Dictionary:
	var out := {}
	for key in DevelopmentConstraints.SUB_KEYS:
		out[key] = 6 if DevelopmentFamilies.frozen(key, role) else level
	return out


static func _step_subs(before: Dictionary, step: int, role: String) -> Dictionary:
	var out := {}
	for key in before.keys():
		var value := int(before[key])
		out[key] = value if DevelopmentFamilies.frozen(str(key), role) \
			else clampi(value + step, 1, 99)
	return out


static func _prepare(raw: Dictionary, flags: Dictionary) -> Dictionary:
	var item: Dictionary = raw.duplicate(true)
	if flags.is_empty():
		return item
	var after: Dictionary = item.get("after", {})
	var subs: Dictionary = after.get("subs", {})
	var before: Dictionary = item.get("before", {})
	var before_subs: Dictionary = before.get("subs", {})
	if bool(flags.get("drop_sub", false)):
		subs.erase("acceleration")
	if bool(flags.get("sub_range", false)):
		subs["acceleration"] = 100
	if bool(flags.get("move_glove", false)):
		subs["gk_diving"] = int(before_subs.get("gk_diving", 0)) + 1
	if bool(flags.get("over_ceiling", false)):
		var caps := _caps(item)
		var cap := int(caps.get("acceleration", 98))
		subs["acceleration"] = mini(99, cap + 1) if cap < 99 else 100
	if bool(flags.get("past_potential", false)):
		var room := maxi(0, int(item.get("potential", 0)) - int(before.get("ovr", 0)))
		subs["acceleration"] = mini(99, int(before_subs.get("acceleration", 0)) + room + 1)
	if flags.has("card_offset"):
		after["ovr"] = int(after.get("ovr", 0)) + int(flags["card_offset"])
	if bool(flags.get("exact_drift", false)):
		var exact: Dictionary = after.get("exact", {})
		exact["acceleration"] = float(exact.get("acceleration", 0.0)) + 0.9
	if bool(flags.get("repeat_moves", false)) and item.has("repeat"):
		var repeat: Dictionary = item["repeat"]
		repeat["subs"]["acceleration"] = int(repeat["subs"]["acceleration"]) + 1
	if bool(flags.get("repeat_not_skipped", false)) and item.has("repeat"):
		var repeat_skip: Dictionary = item["repeat"]
		repeat_skip["skipped"] = false
	if bool(flags.get("twin_differs", false)) and item.has("twin"):
		var twin: Dictionary = item["twin"]
		twin["subs"]["acceleration"] = int(twin["subs"]["acceleration"]) + 1
	if bool(flags.get("guard_wrong", false)):
		item["guard_stored"] = str(int(item.get("played_index", 0)) + 1)
	if bool(flags.get("guard_key_wrong", false)):
		item["guard_key"] = "fast_dev_season_other"
	return item


static func _caps(item: Dictionary) -> Dictionary:
	if item.has("ceiling") and item["ceiling"] is Dictionary:
		return item["ceiling"]
	if not item.has("potential"):
		return {}
	var before: Dictionary = item.get("before", {})
	var before_subs: Dictionary = before.get("subs", {})
	var room := maxi(0, int(item.get("potential", 0)) - int(before.get("ovr", 0)))
	var caps := {}
	for key in before_subs.keys():
		caps[str(key)] = mini(99, int(before_subs[key]) + room)
	return caps


static func _check_case(item: Dictionary) -> Array:
	var found: Array = []
	var id := str(item.get("player_id", ""))
	var role := str(item.get("role", ""))
	var before: Dictionary = item.get("before", {})
	var after: Dictionary = item.get("after", {})
	var before_subs: Dictionary = before.get("subs", {})
	var after_subs: Dictionary = after.get("subs", {})
	found.append_array(_shape(id, after_subs))
	found.append_array(_ceilings(id, item, after_subs))
	found.append_array(_frozen(id, role, before_subs, after_subs))
	found.append_array(_card(id, role, item, after, after_subs))
	found.append_array(_exact(id, after, after_subs))
	found.append_array(_guard(id, item))
	found.append_array(_repeat(id, item, after_subs))
	found.append_array(_twin(id, item, after_subs))
	return found


static func _shape(id: String, subs: Dictionary) -> Array:
	var found: Array = []
	for key in DevelopmentConstraints.SUB_KEYS:
		if not subs.has(key):
			found.append(_breach("%s lost sub-stat %s" % [id, key]))
			continue
		var raw: Variant = subs[key]
		var value := int(raw)
		if absf(float(raw) - float(value)) > 0.0001:
			found.append(_breach("%s has non-integer %s" % [id, key]))
		if value < 1 or value > 99:
			found.append(_breach("%s has %s at %d" % [id, key, value]))
	return found


static func _ceilings(id: String, item: Dictionary, subs: Dictionary) -> Array:
	var found: Array = []
	var caps := _caps(item)
	for key in caps.keys():
		if not subs.has(key):
			continue
		var value := int(subs[key])
		var cap := int(caps[key])
		if value > cap:
			found.append(_breach("%s stepped past the ceiling for %s (%d > %d)" % [
				id, str(key), value, cap]))
	return found


static func _frozen(id: String, role: String, before: Dictionary, after: Dictionary) -> Array:
	var found: Array = []
	for key in DevelopmentFamilies.MEMBERS[DevelopmentFamilies.GLOVES]:
		if not DevelopmentFamilies.frozen(str(key), role):
			continue
		if int(after.get(key, -1)) != int(before.get(key, -2)):
			found.append(_breach("%s moved a frozen glove" % id))
	return found


static func _card(id: String, role: String, item: Dictionary, after: Dictionary,
		subs: Dictionary) -> Array:
	var found: Array = []
	var ints := {}
	for key in DevelopmentConstraints.SUB_KEYS:
		if subs.has(key):
			ints[key] = int(subs[key])
	if ints.size() < DevelopmentConstraints.SUB_KEYS.size():
		return found
	var card := FCRatings.card(ints, role, int(item.get("intl_rep", 1)))
	if int(card["ovr"]) != int(after.get("ovr", 0)):
		found.append(_breach("%s overall disagrees with the card" % id))
	return found


static func _exact(id: String, after: Dictionary, subs: Dictionary) -> Array:
	var found: Array = []
	if not (after.get("exact") is Dictionary):
		return found
	var exact: Dictionary = after["exact"]
	for key in DevelopmentConstraints.SUB_KEYS:
		if not subs.has(key):
			continue
		if not exact.has(key):
			found.append(_breach("%s lost sub_exact for %s" % [id, key]))
			continue
		var rounded := clampi(FCRatings.half_up(float(exact[key])), 1, 99)
		if rounded != int(subs[key]):
			found.append(_breach("%s sub_exact for %s does not round half-up to its sub-stat" % [
				id, key]))
	return found


static func _guard(id: String, item: Dictionary) -> Array:
	var found: Array = []
	var cycle := str(item.get("cycle", ""))
	var played := str(item.get("played_index", ""))
	var key := FastDevelopment.GUARD_KEY % (cycle if cycle != "" else "single")
	if str(item.get("guard_key", "")) != key:
		found.append(_breach("%s recorded the wrong fast development guard key" % id))
	if str(item.get("guard_stored", "")) != played:
		found.append(_breach("%s did not record the played index in its fast guard" % id))
	return found


static func _repeat(id: String, item: Dictionary, after_subs: Dictionary) -> Array:
	var found: Array = []
	if not (item.get("repeat") is Dictionary):
		return found
	var repeat: Dictionary = item["repeat"]
	if not bool(repeat.get("skipped", false)):
		found.append(_breach("%s repeat fast development was not skipped" % id))
	var repeat_subs: Dictionary = repeat.get("subs", {})
	for key in after_subs.keys():
		if int(repeat_subs.get(key, -1)) != int(after_subs[key]):
			found.append(_breach("%s repeat fast development moved a sub-stat" % id))
			break
	return found


static func _twin(id: String, item: Dictionary, after_subs: Dictionary) -> Array:
	var found: Array = []
	if not (item.get("twin") is Dictionary):
		return found
	var twin: Dictionary = item["twin"]
	var twin_subs: Dictionary = twin.get("subs", {})
	for key in after_subs.keys():
		if int(twin_subs.get(key, -1)) != int(after_subs[key]):
			found.append(_breach("%s identical fast development runs diverged" % id))
			break
	return found


static func _breach(message: String) -> Dictionary:
	return DevelopmentConstraints.breach(DevelopmentConstraints.ID_FAST_DEV, message)
