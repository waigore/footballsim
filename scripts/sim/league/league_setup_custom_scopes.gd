class_name LeagueSetupCustomScopes
extends RefCounted


static func custom_clubs(files: Array) -> Array:
	return _documents(files, LeagueSetupConstraints.ID_CUSTOM, "club",
		func(doc, stem): return CustomClubSchema.validate(doc, stem))


static func custom_competitions(files: Array, clubs: Variant) -> Array:
	var library := {}
	for raw in files:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var doc: Variant = entry.get("doc")
		var stem := str(entry.get("file", "")).get_basename()
		if doc is Dictionary and str((doc as Dictionary).get("id", "")) == stem:
			library[stem] = doc
	var ctx := {"library": library, "custom_clubs": clubs if clubs is Dictionary else {}}
	return _documents(files, LeagueSetupConstraints.ID_COMPETITION, "competition",
		func(doc, stem): return CustomCompetitionSchema.validate(doc, stem, ctx))


static func _documents(files: Array, id: String, key: String, check: Callable) -> Array:
	var found: Array = []
	var ids := {}
	for raw in files:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var stem := str(entry.get("file", "")).get_basename()
		var checked: Dictionary = check.call(entry.get("doc"), stem)
		for error in checked["errors"]:
			found.append(LeagueSetupConstraints.breach(id, "%s: %s" % [stem, str(error)]))
		var own := str((checked[key] as Dictionary).get("id", ""))
		if own != "" and ids.has(own):
			found.append(LeagueSetupConstraints.breach(id, "%s: id %s is used by two files" % [stem, own]))
		ids[own] = true
	return found


static func single_player_gen(cases: Array) -> Array:
	return LeagueSetupPlayerGenScopes.cases(cases)


static func placements(cases: Array) -> Array:
	var found: Array = []
	for raw in cases:
		var case: Dictionary = raw if raw is Dictionary else {}
		for problem in CustomClubPlacement.problems(case.get("placements", []),
				case.get("clubs", []), case.get("actives", []), case.get("customs", []),
				case.get("fast", [])):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_PLACEMENT, str(problem)))
		if case.has("before") and case.get("before") != case.get("after"):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_PLACEMENT, "placement changed a competition's club count"))
	return found


static func excision(state: Dictionary) -> Array:
	var found: Array = []
	var present := {}
	for id in state.get("present", []):
		present[str(id)] = true
	for id in state.get("removed", []):
		if present.has(str(id)):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_EXCISION, "replaced player %s is still in the save" % str(id)))
	var slots: Dictionary = state.get("slots", {})
	var seats: Dictionary = state.get("seats", {})
	for slot in slots:
		if str(seats.get(slot, "")) != str(slots[slot]):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_EXCISION, "%s is not seated by its custom manager" % str(slot)))
	for tie in state.get("ties", []):
		var slot := str((tie as Array)[0])
		if slots.has(slot) and str((tie as Array)[1]) != str(slots[slot]):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_EXCISION, "%s still ties manager %s" % [slot,
				str((tie as Array)[1])]))
	return found


static func statures(ctx: Dictionary) -> Array:
	var found: Array = []
	if not ctx.has("stature_cases"):
		return found
	var span: Array = ctx.get("capacity_range", _seeded_capacity())
	if CustomClubStature.doc().has("preview"):
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE,
			"custom_club_statures.json carries a hardcoded preview block"))
	var last_grade := 0
	var last_strength := 0
	for level in CustomClubStature.ids():
		var grade := int(CustomClubStature.academy_defaults(str(level))["facilities"])
		if grade < last_grade:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE, "%s academy default drops below the level before it"
				% str(level)))
		last_grade = grade
		var target := CustomClubStature.strength(str(level))
		if target < CustomClubStature.MIN_STRENGTH or target > CustomClubStature.MAX_STRENGTH:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE, "%s squad strength default %d is outside %d..%d"
				% [str(level), target, CustomClubStature.MIN_STRENGTH,
					CustomClubStature.MAX_STRENGTH]))
		elif target < last_strength:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE, "%s squad strength default drops below the level before it"
				% str(level)))
		last_strength = target
	for raw in ctx["stature_cases"]:
		found.append_array(_stature_case(raw if raw is Dictionary else {}, span))
	return found


static func _stature_case(case: Dictionary, span: Array) -> Array:
	var found: Array = []
	var club: Dictionary = case.get("club", {})
	var stature := str(club.get("stature", ""))
	var cid := str(case.get("competition_id", "PL"))
	var clubs := int(case.get("clubs", 20))
	var defaults := CustomClubStature.computed(stature,
		CustomClubStature.capacity(stature), cid, clubs)
	var env := CustomClubStature.envelope(cid, clubs, int(span[0]), int(span[1]))
	var overrides: Variant = case.get("overrides")
	if not overrides is Dictionary:
		overrides = null
	var expected := CustomClubStature.finances(club, cid, clubs, overrides)
	var overrides_map: Dictionary = overrides if overrides is Dictionary else {}
	var result: Dictionary = case.get("result", {})
	for key in CustomClubSchema.FINANCE_KEYS:
		var bounds: Array = env[key]
		if int(defaults[key]) < int(bounds[0]) or int(defaults[key]) > int(bounds[1]):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE, "%s default %s %d sits outside %s for %s"
				% [stature, key, int(defaults[key]), str(bounds), cid]))
		if overrides_map.get(key) != null and int(result.get(key, -1)) != int(overrides_map[key]):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE, "%s override %s was not honoured" % [stature, key]))
		elif int(result.get(key, -1)) != int(expected[key]):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE, "%s %s %d should be %d" % [stature, key,
				int(result.get(key, -1)), int(expected[key])]))
	var grades: Dictionary = case.get("academy", {})
	var want := CustomClubStature.academy(club)
	for key in want:
		if int(grades.get(key, 0)) != int(want[key]):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_STATURE, "%s academy %s %d should be %d" % [stature, key,
				int(grades.get(key, 0)), int(want[key])]))
	return found


static func _seeded_capacity() -> Array:
	var row := PLDatabase.row("SELECT MIN(capacity) AS lo, MAX(capacity) AS hi FROM club "
		+ "WHERE stub = 0;")
	return [int(row.get("lo", 400)), int(row.get("hi", 100000))]
