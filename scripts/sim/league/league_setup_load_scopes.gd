class_name LeagueSetupLoadScopes
extends RefCounted


static func load_cases(cases: Array) -> Array:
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
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_LOAD, "%s loaded as %s, should be %s" % [name,
				str(case.get("verdict", "")), want]))
		if bool(case.get("mutated", false)):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_LOAD, "loading %s changed the save" % name))
		if want == CustomClubLoadCheck.BLOCKED and not str(case.get("message", "")).contains(name):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_LOAD, "the blocked load does not name %s" % name))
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
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_COMPETITION_LOAD, "%s loaded as %s, should be %s" % [name,
			str(case.get("verdict", "")), want]))
	if bool(case.get("mutated", false)):
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_COMPETITION_LOAD, "loading %s changed the save" % name))
	if want == CustomCompetitionLoadCheck.BLOCKED \
			and not str(case.get("message", "")).contains(name):
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_COMPETITION_LOAD, "the blocked load does not name %s" % name))
	return found


static func dynamic_cases(ctx: Dictionary) -> Array:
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
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_DYNAMIC, str(problem)))
	return found


static func save_isolation(ctx: Dictionary) -> Array:
	var found: Array = []
	var state: Dictionary = ctx.get("save_isolation", {}) \
		if ctx.get("save_isolation") is Dictionary else {}
	for raw in state.get("tables", []):
		var table := str(raw)
		if LeagueSaveIsolation.BANNED_TABLES.has(table):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_ISOLATION, "the save still holds %s" % table))
	for raw in state.get("meta", []):
		var key := str(raw)
		if LeagueSaveIsolation.BANNED_META.has(key):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_ISOLATION, "the save still keeps metadata key %s" % key))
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
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_ISOLATION,
				"valuation form reads %d matches for %d simulated appearances"
				% [matches, int(case["sim_apps"])]))
		if matches <= 0 and absf(mult - 1.0) > 0.0001:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_ISOLATION, "valuation form moved without simulated appearances"))
		if case.has("expected_mult") \
				and absf(mult - float(case["expected_mult"])) > 0.0001:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_ISOLATION, "valuation form %.3f should be %.3f"
				% [mult, float(case["expected_mult"])]))
	return found
