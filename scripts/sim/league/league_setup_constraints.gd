class_name LeagueSetupConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["league_setup", "season_start", "continental", "custom_club",
	"custom_competition", "save_isolation"]
const DOMAIN := "league_setup"

const ID_REGION := "C-SETUP-01"
const ID_FLOOR := "C-SETUP-02"
const ID_CUPS := "C-SETUP-03"
const ID_START := "C-SETUP-04"
const ID_CONTINENTAL := "C-SETUP-05"
const ID_CUSTOM := "C-SETUP-06"
const ID_STATURE := "C-SETUP-07"
const ID_PLACEMENT := "C-SETUP-08"
const ID_EXCISION := "C-SETUP-09"
const ID_LOAD := "C-SETUP-10"
const ID_COMPETITION := "C-SETUP-11"
const ID_ISOLATION := "C-SETUP-12"
const ID_DYNAMIC := "C-SETUP-13"
const ID_COMPETITION_LOAD := "C-SETUP-14"

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_regions(LeagueRegions.regions()))
	found.append_array(_payload(ctx.get("floors", {}), ctx.get("competitions", []),
		ctx.get("cups", [])))
	found.append_array(_season_start(ctx))
	found.append_array(_continental(ctx))
	found.append_array(_custom_clubs(ctx.get("custom_clubs", [])))
	found.append_array(_statures(ctx))
	found.append_array(_placements(ctx.get("placement_cases", [])))
	found.append_array(_excision(ctx.get("excision", {})))
	var loads: Array = (ctx.get("load_cases", []) as Array).duplicate()
	if ctx.get("competition_load_cases") is Array:
		loads.append_array(ctx["competition_load_cases"])
	found.append_array(_load_cases(loads))
	found.append_array(_custom_competitions(ctx.get("custom_competitions", []),
		ctx.get("custom_club_ids", {})))
	found.append_array(_dynamic_cases(ctx))
	found.append_array(_save_isolation(ctx))
	return _finish(scope, found)


static func _dynamic_cases(ctx: Dictionary) -> Array:
	var found: Array = []
	var cases: Array = []
	for key in ["custom_install_cases", "install_cases", "pyramid_cases",
			"dynamic_pyramid_cases", "custom_competition_cases"]:
		if ctx.get(key) is Array:
			cases.append_array(ctx[key])
	for raw in cases:
		if not raw is Dictionary:
			continue
		for problem in CustomCompetitionAudit.dynamic_problems(raw):
			found.append(breach(ID_DYNAMIC, str(problem)))
	return found


static func _competition_load_case(case: Dictionary) -> Array:
	var found: Array = []
	var entry: Dictionary = case.get("entry", {})
	var read: Dictionary = case.get("read", {})
	var comp: Dictionary = read.get("competition", {}) if read.get("competition") is Dictionary \
		else {}
	var want := CustomCompetitionLoadCheck.CLEAN
	var same := str(comp.get("id", "")) == str(entry.get("custom_competition_id", ""))
	if not bool(read.get("ok", false)) or not same:
		want = CustomCompetitionLoadCheck.BLOCKED
	elif str(read.get("fingerprint", "")) != str(entry.get("fingerprint", "")):
		want = CustomCompetitionLoadCheck.DRIFT
	var name := str(entry.get("competition_name", ""))
	if str(case.get("verdict", "")) != want:
		found.append(breach(ID_COMPETITION_LOAD, "%s loaded as %s, should be %s" % [name,
			str(case.get("verdict", "")), want]))
	if bool(case.get("mutated", false)):
		found.append(breach(ID_COMPETITION_LOAD, "loading %s changed the save" % name))
	if want == CustomCompetitionLoadCheck.BLOCKED \
			and not str(case.get("message", "")).contains(name):
		found.append(breach(ID_COMPETITION_LOAD, "the blocked load does not name %s" % name))
	return found


static func _save_isolation(ctx: Dictionary) -> Array:
	var found: Array = []
	var state: Dictionary = ctx.get("save_isolation", {}) \
		if ctx.get("save_isolation") is Dictionary else {}
	for raw in state.get("tables", []):
		var table := str(raw)
		if LeagueSaveIsolation.BANNED_TABLES.has(table):
			found.append(breach(ID_ISOLATION, "the save still holds %s" % table))
	for raw in state.get("meta", []):
		var key := str(raw)
		if LeagueSaveIsolation.BANNED_META.has(key):
			found.append(breach(ID_ISOLATION, "the save still keeps metadata key %s" % key))
	for raw in ctx.get("valuation_cases", []):
		var case: Dictionary = raw if raw is Dictionary else {}
		found.append_array(_valuation_case(case))
	return found


static func _valuation_case(case: Dictionary) -> Array:
	var found: Array = []
	var stats: Dictionary = case.get("stats", {}) if case.get("stats") is Dictionary else {}
	var pos := str(case.get("pos", ""))
	var mult := MarketValuation.form_mult(stats, pos)
	var matches := int(stats.get("matches", stats.get("apps", 0)))
	if bool(case.get("bound", true)):
		if case.has("sim_apps") and matches != int(case["sim_apps"]):
			found.append(breach(ID_ISOLATION,
				"valuation form reads %d matches for %d simulated appearances"
				% [matches, int(case["sim_apps"])]))
		if matches <= 0 and absf(mult - 1.0) > 0.0001:
			found.append(breach(ID_ISOLATION, "valuation form moved without simulated appearances"))
		if case.has("expected_mult") \
				and absf(mult - float(case["expected_mult"])) > 0.0001:
			found.append(breach(ID_ISOLATION, "valuation form %.3f should be %.3f"
				% [mult, float(case["expected_mult"])]))
	return found


static func _placements(cases: Array) -> Array:
	var found: Array = []
	for raw in cases:
		var case: Dictionary = raw if raw is Dictionary else {}
		for problem in CustomClubPlacement.problems(case.get("placements", []),
				case.get("clubs", []), case.get("actives", []), case.get("customs", [])):
			found.append(breach(ID_PLACEMENT, str(problem)))
		if case.has("before") and case.get("before") != case.get("after"):
			found.append(breach(ID_PLACEMENT, "placement changed a competition's club count"))
	return found


static func _excision(state: Dictionary) -> Array:
	var found: Array = []
	var present := {}
	for id in state.get("present", []):
		present[str(id)] = true
	for id in state.get("removed", []):
		if present.has(str(id)):
			found.append(breach(ID_EXCISION, "replaced player %s is still in the save" % str(id)))
	var slots: Dictionary = state.get("slots", {})
	var seats: Dictionary = state.get("seats", {})
	for slot in slots:
		if str(seats.get(slot, "")) != str(slots[slot]):
			found.append(breach(ID_EXCISION, "%s is not seated by its custom manager" % str(slot)))
	for tie in state.get("ties", []):
		var slot := str((tie as Array)[0])
		if slots.has(slot) and str((tie as Array)[1]) != str(slots[slot]):
			found.append(breach(ID_EXCISION, "%s still ties manager %s" % [slot,
				str((tie as Array)[1])]))
	return found


static func _load_cases(cases: Array) -> Array:
	var found: Array = []
	for raw in cases:
		var case: Dictionary = raw if raw is Dictionary else {}
		var entry: Dictionary = case.get("entry", {})
		if entry.has("custom_competition_id") or case.get("kind") == "competition":
			found.append_array(_competition_load_case(case))
			continue
		var read: Dictionary = case.get("read", {})
		var club: Dictionary = read.get("club", {}) if read.get("club") is Dictionary else {}
		var want := CustomClubLoadCheck.CLEAN
		var same := str(club.get("id", "")) == str(entry.get("custom_club_id", ""))
		if not bool(read.get("ok", false)) or not same:
			want = CustomClubLoadCheck.BLOCKED
		elif str(read.get("fingerprint", "")) != str(entry.get("fingerprint", "")):
			want = CustomClubLoadCheck.DRIFT
		var name := str(entry.get("club_name", ""))
		if str(case.get("verdict", "")) != want:
			found.append(breach(ID_LOAD, "%s loaded as %s, should be %s" % [name,
				str(case.get("verdict", "")), want]))
		if bool(case.get("mutated", false)):
			found.append(breach(ID_LOAD, "loading %s changed the save" % name))
		if want == CustomClubLoadCheck.BLOCKED and not str(case.get("message", "")).contains(name):
			found.append(breach(ID_LOAD, "the blocked load does not name %s" % name))
	return found


static func _statures(ctx: Dictionary) -> Array:
	var found: Array = []
	if not ctx.has("stature_cases"):
		return found
	var span: Array = ctx.get("capacity_range", _seeded_capacity())
	if CustomClubStature.doc().has("preview"):
		found.append(breach(ID_STATURE,
			"custom_club_statures.json carries a hardcoded preview block"))
	var last_grade := 0
	var last_strength := 0
	for level in CustomClubStature.ids():
		var grade := int(CustomClubStature.academy_defaults(str(level))["facilities"])
		if grade < last_grade:
			found.append(breach(ID_STATURE, "%s academy default drops below the level before it"
				% str(level)))
		last_grade = grade
		var target := CustomClubStature.strength(str(level))
		if target < CustomClubStature.MIN_STRENGTH or target > CustomClubStature.MAX_STRENGTH:
			found.append(breach(ID_STATURE, "%s squad strength default %d is outside %d..%d"
				% [str(level), target, CustomClubStature.MIN_STRENGTH,
					CustomClubStature.MAX_STRENGTH]))
		elif target < last_strength:
			found.append(breach(ID_STATURE, "%s squad strength default drops below the level before it"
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
			found.append(breach(ID_STATURE, "%s default %s %d sits outside %s for %s"
				% [stature, key, int(defaults[key]), str(bounds), cid]))
		if overrides_map.get(key) != null and int(result.get(key, -1)) != int(overrides_map[key]):
			found.append(breach(ID_STATURE, "%s override %s was not honoured" % [stature, key]))
		elif int(result.get(key, -1)) != int(expected[key]):
			found.append(breach(ID_STATURE, "%s %s %d should be %d" % [stature, key,
				int(result.get(key, -1)), int(expected[key])]))
	var grades: Dictionary = case.get("academy", {})
	var want := CustomClubStature.academy(club)
	for key in want:
		if int(grades.get(key, 0)) != int(want[key]):
			found.append(breach(ID_STATURE, "%s academy %s %d should be %d" % [stature, key,
				int(grades.get(key, 0)), int(want[key])]))
	return found


static func _seeded_capacity() -> Array:
	var row := PLDatabase.row("SELECT MIN(capacity) AS lo, MAX(capacity) AS hi FROM club "
		+ "WHERE stub = 0;")
	return [int(row.get("lo", 400)), int(row.get("hi", 100000))]


static func _custom_clubs(files: Array) -> Array:
	return _documents(files, ID_CUSTOM, "club",
		func(doc, stem): return CustomClubSchema.validate(doc, stem))


static func _custom_competitions(files: Array, clubs: Variant) -> Array:
	var library := {}
	for raw in files:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var doc: Variant = entry.get("doc")
		var stem := str(entry.get("file", "")).get_basename()
		if doc is Dictionary and str((doc as Dictionary).get("id", "")) == stem:
			library[stem] = doc
	var ctx := {"library": library, "custom_clubs": clubs if clubs is Dictionary else {}}
	return _documents(files, ID_COMPETITION, "competition",
		func(doc, stem): return CustomCompetitionSchema.validate(doc, stem, ctx))


static func _documents(files: Array, id: String, key: String, check: Callable) -> Array:
	var found: Array = []
	var ids := {}
	for raw in files:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var stem := str(entry.get("file", "")).get_basename()
		var checked: Dictionary = check.call(entry.get("doc"), stem)
		for error in checked["errors"]:
			found.append(breach(id, "%s: %s" % [stem, str(error)]))
		var own := str((checked[key] as Dictionary).get("id", ""))
		if own != "" and ids.has(own):
			found.append(breach(id, "%s: id %s is used by two files" % [stem, own]))
		ids[own] = true
	return found


static func _season_start(ctx: Dictionary) -> Array:
	var found: Array = []
	if not ctx.has("europe_tiers") and not ctx.has("south_tiers"):
		return found
	var europe := int(ctx.get("europe_tiers", 0))
	var south := int(ctx.get("south_tiers", 0))
	var expected := "south_america" if south > europe else "europe"
	if ctx.has("start") and not bool(ctx.get("override", false)):
		if str(ctx["start"]) != expected:
			found.append(breach(ID_START, "default start %s should be %s (EU %d, SA %d)"
				% [str(ctx["start"]), expected, europe, south]))
	return found


static func _continental(ctx: Dictionary) -> Array:
	var found: Array = []
	var floors: Dictionary = ctx.get("floors", {})
	if floors.is_empty():
		return found
	for region in LeagueRegions.regions():
		var region_id := str((region as Dictionary).get("id", ""))
		var continental: Dictionary = (region as Dictionary).get("continental", {})
		if continental.is_empty():
			continue
		var live := _region_live(floors, region_id)
		if ctx.has("toggles"):
			var toggles: Dictionary = ctx.get("toggles", {})
			if bool(toggles.get(region_id, false)) and not live:
				found.append(breach(ID_CONTINENTAL,
					"%s's continental toggle is live with no floor set" % region_id))
	return found


static func _region_live(floors: Dictionary, region_id: String) -> bool:
	for country in LeagueRegions.countries_in(region_id):
		if str(floors.get(str(country), LeagueFloors.OFF)) != LeagueFloors.OFF:
			return true
	return false


static func _regions(records: Array) -> Array:
	var found: Array = []
	var seen := {}
	for record in records:
		for country in ((record as Dictionary).get("countries", []) as Array):
			var name := str(country)
			if seen.has(name):
				found.append(breach(ID_REGION, "%s is listed in %s and %s" % [name,
					str(seen[name]), str((record as Dictionary).get("id", ""))]))
				continue
			seen[name] = str((record as Dictionary).get("id", ""))
	for country in LeagueTiers.countries():
		if not seen.has(str(country)):
			found.append(breach(ID_REGION, "%s sits in no region" % str(country)))
	return found


static func _payload(floors: Dictionary, competitions: Array, cups: Array) -> Array:
	var found: Array = []
	if floors.is_empty() and competitions.is_empty() and cups.is_empty():
		return found
	var derived := LeagueFloors.floor_set(floors)
	for cid in derived:
		if not (competitions as Array).has(cid):
			found.append(breach(ID_FLOOR, "%s is in the close-up but not the payload" % str(cid)))
	for cid in competitions:
		if not derived.has(cid):
			found.append(breach(ID_FLOOR, "%s is in the payload but not the close-up" % str(cid)))
	for country in cups:
		if str(floors.get(str(country), LeagueFloors.OFF)) == LeagueFloors.OFF:
			found.append(breach(ID_CUPS, "%s runs cups with no floor" % str(country)))
	if (competitions as Array).is_empty():
		found.append(breach(ID_CUPS, "the payload carries no competition"))
	return found


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("league_setup")


static func checked_ids() -> Array:
	return [ID_REGION, ID_FLOOR, ID_CUPS, ID_START, ID_CONTINENTAL, ID_CUSTOM,
		ID_STATURE, ID_PLACEMENT, ID_EXCISION, ID_LOAD, ID_COMPETITION, ID_ISOLATION, ID_DYNAMIC,
		ID_COMPETITION_LOAD]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish_unique(DOMAIN, scope, ConstraintBreaches.unique(found), assert_on_breach,
		registry_counts(), false)
