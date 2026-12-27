class_name DevelopmentArchetypeScopes
extends RefCounted


static func archetypes(ctx: Dictionary = {}) -> Array:
	var found: Array = []
	var cached := DevelopmentArchetypes.curves()
	var fresh := DevelopmentArchetypes.fresh()
	if JSON.stringify(cached) != JSON.stringify(fresh):
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
			"the archetype examples are not deterministic"))
	if cached.size() != DevelopmentArchetypes.KEYS.size():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
			"the archetype examples are incomplete"))
	var only := str(ctx.get("archetype", ""))
	for raw_curve in cached:
		var item: Dictionary = (raw_curve as Dictionary).duplicate(true)
		var key := str(item.get("key", ""))
		if only != "" and key != only:
			continue
		if not DevelopmentArchetypes.KEYS.has(key):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
				"unknown archetype %s" % key))
		var points: Array = item.get("points", [])
		if ctx.has("peak_age"):
			item["peak_age"] = float(ctx["peak_age"])
			item["peak"] = float(ctx["peak_age"])
		if bool(ctx.get("over_ceiling", false)) and not points.is_empty():
			((points[0] as Dictionary).get("subs", {}) as Dictionary)["acceleration"] = 99
		if ctx.has("move_glove") and not points.is_empty():
			((points[0] as Dictionary).get("subs", {}) as Dictionary)["gk_diving"] = int(
				ctx["move_glove"])
		if ctx.has("ovr_offset") and not points.is_empty():
			var first: Dictionary = points[0]
			first["ovr"] = int(first.get("ovr", 0)) + int(ctx["ovr_offset"])
		found.append_array(check_archetype(item))
	return found


static func check_archetype(item: Dictionary) -> Array:
	var found: Array = []
	var key := str(item.get("key", "?"))
	var peak := float(item.get("peak_age", 0.0))
	if peak < DevelopmentArchetypes.MIN_PEAK or peak > DevelopmentArchetypes.MAX_PEAK:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
			"%s has peak age %f" % [key, peak]))
	var grades: Dictionary = item.get("grades", {})
	for axis in ["facilities", "coaching", "mentoring"]:
		var grade := int(grades.get(axis, 0))
		if grade < DevelopmentArchetypes.MIN_GRADE or grade > DevelopmentArchetypes.MAX_GRADE:
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
				"%s has %s %d" % [key, axis, grade]))
	var start_subs: Dictionary = item.get("subs", {})
	var ceiling: Dictionary = item.get("ceiling", {})
	var points: Array = item.get("points", [])
	if points.is_empty():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
			"%s has no points" % key))
		return found
	for stat in DevelopmentConstraints.SUB_KEYS:
		if not start_subs.has(stat) or not ceiling.has(stat):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
				"%s misses %s" % [key, stat]))
			continue
		if int(ceiling[stat]) < int(start_subs[stat]):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
				"%s has %s ceiling below start" % [key, stat]))
	for raw_point in points:
		var point: Dictionary = raw_point
		var point_subs: Dictionary = point.get("subs", {})
		if point_subs.size() != DevelopmentConstraints.SUB_KEYS.size():
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
				"%s has %d sub-stats" % [key, point_subs.size()]))
		for stat in DevelopmentConstraints.SUB_KEYS:
			if not point_subs.has(stat):
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
					"%s point misses %s" % [key, stat]))
				continue
			var raw_value: Variant = point_subs[stat]
			if typeof(raw_value) != TYPE_INT:
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
					"%s has non-integer %s" % [key, stat]))
			var value := int(raw_value)
			if value < 1 or value > 99:
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
					"%s has %s at %d" % [key, stat, value]))
			if value > int(ceiling.get(stat, 99)):
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
					"%s has %s over its ceiling" % [key, stat]))
			if DevelopmentFamilies.frozen(stat, DevelopmentArchetypes.ROLE) \
					and value != int(start_subs.get(stat, value)):
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
					"%s moved a frozen glove" % key))
		var card := FCRatings.card(point_subs, str(item.get("role", DevelopmentArchetypes.ROLE)), 1)
		if int(card["ovr"]) != int(point.get("ovr", -1)):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
				"%s OVR disagrees with the card" % key))
	var current: Array = item.get("current", [])
	if current.size() != 2 or absf(float(current[0]) - float(item.get("now_age", 0.0))) > 0.0001:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ARCHETYPES,
			"%s has the wrong NOW point" % key))
	return found
