extends GdToolsTest


const EXAMPLE := "res://data/custom_competition_example.json"
const CLUB := "res://data/custom_club_example.json"
const FUZZ_SEED := 2415
const FUZZ_ROUNDS := 40
const CHILD := "6e8a0c2d-4f6b-4d8e-9a1c-3e5a7c9e1b24"

var example: Dictionary = {}
var club_id := ""
var ctx: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	club_id = str((JSON.parse_string(FileAccess.get_file_as_string(CLUB)) as Dictionary)["id"])
	ctx = CustomCompetitionSchema.context({"custom_clubs": {club_id: true}})
	TestCustomCompetitionFixture.setup()


func after_all() -> void:
	TestCustomCompetitionFixture.teardown()


func _comp() -> Dictionary:
	return example.duplicate(true)


func _check(comp: Variant, with: Dictionary = {}) -> Dictionary:
	var full := ctx.duplicate()
	full.merge(with, true)
	return CustomCompetitionSchema.validate(comp, "", full)


func _errors(comp: Variant, with: Dictionary = {}) -> String:
	return " | ".join(_check(comp, with)["errors"])


const SCOTS := ["SCO-PAR1", "SCO-LIV1", "SCO-DFA1", "SCO-STE1", "SCO-RRFC1", "SCO-ICT1",
	"SCO-ARB1", "SCO-AYR1"]
const ROUNDS := [["R64", "2026-08-22"], ["R32", "2026-09-05"], ["R16", "2026-09-19"],
	["QF", "2026-10-03"], ["SF", "2027-02-06"], ["F", "2027-05-15"]]


func _cup_rules(clubs: int) -> Dictionary:
	var rounds: Array = []
	var ties := clubs / 2
	var depth := 0
	while (1 << depth) < clubs:
		depth += 1
	for row in ROUNDS.slice(ROUNDS.size() - depth):
		rounds.append({"id": row[0], "name": "Round %s" % row[0], "date": row[1], "legs": 1,
			"host": "neutral" if ties == 1 else "draw", "ties": ties})
		ties = maxi(ties / 2, 1)
	return {"season_start": "2026-08-08", "season_end": "2027-05-22", "europe": {},
		"rounds": rounds, "entrants": {str(rounds[0]["id"]): clubs}}


func _shell(kind: String, rules: Dictionary, sources: Array, slots: Array) -> Dictionary:
	var comp := _comp()
	comp["id"] = "0f0e0d0c-0b0a-4908-8706-050403020100"
	comp["kind"] = kind
	comp["link"] = {"mode": "standalone"}
	comp["rules"] = rules
	comp["entrant_sources"] = sources
	comp["participants"] = slots
	return comp


func _cup() -> Dictionary:
	return _shell("cup", _cup_rules(8), [{"round": "QF", "kind": "explicit_clubs",
		"clubs": SCOTS.duplicate()}], SCOTS.map(func(id): return {"kind": "existing_club",
		"club_id": id}))


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for row in report.get("breaches", []):
		if not out.has(str(row["id"])):
			out.append(str(row["id"]))
	return out


func test_the_shipped_example_is_valid_without_warnings() -> void:
	var checked := _check(_comp())
	assert_true(checked["ok"], str(checked["errors"]))
	assert_eq(checked["warnings"], [])


func test_the_header_is_checked_first() -> void:
	assert_true(_errors([1]).contains("not a JSON object"), "not an object")
	var comp := _comp()
	comp["format"] = "footballsim.custom_club"
	assert_true(_errors(comp).contains("format"), "format")
	comp = _comp()
	comp["version"] = 2
	assert_true(_errors(comp).contains("newer than this game"), "newer")
	comp["version"] = 0
	assert_true(_errors(comp).contains("not a valid version"), "zero")
	comp["version"] = "one"
	assert_true(_errors(comp).contains("whole number"), "text version")
	comp = _comp()
	comp["id"] = "ABC"
	assert_true(_errors(comp).contains("UUID"), "uuid")
	assert_true(" ".join(CustomCompetitionSchema.validate(_comp(), CHILD, ctx)["errors"]) \
		.contains("does not match the file name"), "file name")


func _league_breakers() -> Array:
	return [
		[func(c): c["identity"]["name"] = " ", "identity.name"],
		[func(c): c["identity"]["code"] = "b", "identity.code"],
		[func(c): c["identity"]["accent"] = "blue", "identity.accent"],
		[func(c): c["identity"]["region"] = "mars", "identity.region"],
		[func(c): c["identity"]["region"] = "south_america", "sits in"],
		[func(c): c["link"]["mode"] = "orbit", "link.mode"],
		[func(c): c["link"]["replaces"] = "NL", "link.replaces"],
		[func(c): c["link"]["parent"] = "L2", "not the bottom tier"],
		[func(c): c["link"]["parent"] = "SL2", "belongs to Scotland"],
		[func(c): c["link"] = {"mode": "replace_tier", "replaces": "XX"}, "not a shipped league"],
		[func(c): c["link"] = {"mode": "standalone", "parent": "NL"}, "only an attach_below"],
		[func(c): c["link"]["parent"] = "custom:" + str(c["id"]), "below itself"],
		[func(c): c["link"]["parent"] = "custom:" + CHILD, "not a saved custom league"],
		[func(c): c.erase("link"), "link: missing"],
		[func(c): c["rules"]["relegation_places"] = 1, "no league sits below"],
		[func(c): c["rules"]["uel_places"] = 1, "continental places"],
		[func(c): c["rules"]["clubs"] = 1, "rules.clubs"],
		[func(c): c["rules"]["matchdays"] = 0, "rules.matchdays"],
		[func(c): c["rules"]["matchdays"] = 50, "round-robins"],
		[func(c): c["rules"]["win_points"] = 9, "rules.win_points"],
		[func(c): c["rules"]["draw_points"] = 4, "rules.draw_points"],
		[func(c): c["rules"]["weekend_bias"] = 2, "rules.weekend_bias"],
		[func(c): c["rules"]["promotion_places"] = 7, "must be 0 to 6"],
		[func(c): c["rules"]["promedio_years"] = 9, "promedio_years"],
		[func(c): c["rules"]["annual_matchdays"] = -1, "annual_matchdays"],
		[func(c): c["rules"]["closed"] = "yes", "rules.closed"],
		[func(c): c["rules"]["playoff_format"] = "lottery", "playoff_format"],
		[func(c): c["rules"]["cycle"] = "lunar", "rules.cycle"],
		[func(c): c["rules"]["split_points"] = "thirds", "split_points"],
		[func(c): c["rules"]["groups"] = 9, "rules.groups"],
		[func(c): c["rules"]["zones"] = 5, "rules.zones"],
		[func(c): c["rules"]["split_after"] = 10, "split_after"],
		[func(c): _bands(c, [1, 5]), "split_bands"],
		[func(c): _bands(c, [3, 2]), "add up"],
		[func(c): _bands(c, []), "split_size"],
		[func(c): c["rules"]["finals"] = "yes", "rules.finals"],
		[func(c): c["rules"]["finals"] = {"qualifiers": 1}, "finals.qualifiers"],
		[func(c): c["rules"]["finals"] = {"qualifiers": 4, "extra_time": 1}, "finals.extra_time"],
		[func(c): c["rules"]["tiebreak_order"] = "gd", "tiebreak_order"],
		[func(c): c["rules"]["tiebreak_order"] = ["gd", "points"], "start with points"],
		[func(c): c["rules"]["tiebreak_order"] = ["points", "gd", "gd"], "unknown or repeated"],
		[func(c): c["rules"]["period_rounds"] = "1-4,6-10", "period_rounds"],
		[func(c): c["rules"]["period_rounds"] = "1-4,5-8", "end on matchday"],
		[func(c): c["rules"]["bench"] = 5, "rules.bench"],
		[func(c): c["rules"]["bench"]["named"] = 30, "bench.named"],
		[func(c): c["rules"]["bench"]["et_extra_sub"] = 1, "bench.et_extra_sub"],
		[func(c): c["rules"]["season_start"] = "2026-02-30", "season_start"],
		[func(c): c["rules"]["season_end"] = "May", "season_end"],
		[func(c): c["rules"]["season_end"] = "2028-12-01", "days after season_start"],
		[func(c): c["rules"]["winter_break"] = {"from": "2027-01-10", "to": "2027-01-01"},
			"winter_break"],
		[func(c): c["rules"]["midweek_matchdays"] = 11, "midweek_matchdays"],
		[func(c): c["rules"]["season_end"] = "2026-08-20", "do not fit"],
		[func(c): c["participants"].pop_back(), "needs 6 clubs"],
		[func(c): c["participants"] = "all", "must be a list"],
		[func(c): c["participants"][1] = 4, "must be an object"],
		[func(c): c["participants"][1]["kind"] = "ghost", ".kind"],
		[func(c): c["participants"][2]["club_id"] = "SCO-STE1", "is already"],
		[func(c): c["participants"][2]["club_id"] = "NOPE", "not a shipped club"],
		[func(c): c["participants"][2]["claim"] = "yes", "true or false"],
		[func(c): c["participants"][2]["club_id"] = "ENG-YEO1", "stays active"],
		[func(c): c["participants"][0]["claim"] = true, "only an existing club"],
		[func(c): c["participants"][0]["custom_club_id"] = CHILD, "no saved custom club"],
		[func(c): c["participants"][0] = {"kind": "inline_club", "club": {}}, ".club."],
		[func(c): c["kind"] = "tournament", "kind:"],
		[func(c): c["rules"] = [], "rules: missing"],
		[func(c): c.erase("identity"), "identity: missing"],
	]


func _bands(comp: Dictionary, bands: Array) -> void:
	comp["rules"]["split_after"] = 5
	comp["rules"]["split_bands"] = bands
	if bands.is_empty():
		comp["rules"]["split_size"] = 4


func test_each_league_rule_names_its_field() -> void:
	for row in _league_breakers():
		var comp := _comp()
		(row[0] as Callable).call(comp)
		var text := _errors(comp)
		assert_true(text.contains(str(row[1])), "%s not reported: %s" % [str(row[1]), text])


func test_unclaimed_and_mismatched_slots_only_warn() -> void:
	var comp := _comp()
	comp["participants"][1].erase("claim")
	comp["rules"]["promotion_places"] = 2
	var checked := _check(comp)
	assert_true(checked["ok"], str(checked["errors"]))
	var text := " ".join(checked["warnings"])
	assert_true(text.contains("pile up"), text)
	assert_true(text.contains("smaller count (2)"), text)


func test_a_standalone_league_cannot_claim_but_a_replacement_can() -> void:
	var comp := _comp()
	comp["link"] = {"mode": "standalone"}
	comp["rules"]["promotion_places"] = 0
	assert_true(_errors(comp).contains("standalone league includes them"))
	var swap := _comp()
	swap["identity"]["country"] = "Scotland"
	swap["link"] = {"mode": "replace_tier", "replaces": "SCH"}
	var source: Dictionary = ctx["catalogue"]["competitions"]["SCH"]
	swap["rules"] = (source["rules"] as Dictionary).duplicate(true)
	swap["participants"] = (source["clubs"] as Array).map(func(id): return {
		"kind": "existing_club", "club_id": id, "claim": true})
	var checked := _check(swap)
	assert_true(checked["ok"], str(checked["errors"]))
	assert_true(CustomCompetitionLinks.has_parent(swap, ctx))


func test_custom_parents_chain_and_loops_are_refused() -> void:
	var parent := _comp()
	var child := _comp()
	child["id"] = CHILD
	child["link"] = {"mode": "attach_below", "parent": "custom:" + str(parent["id"])}
	child["rules"]["promotion_places"] = 0
	var library := {str(parent["id"]): parent, CHILD: child}
	var checked := _check(child, {"library": library})
	assert_true(checked["ok"], str(checked["errors"]))
	assert_eq(CustomCompetitionLinks.anchor(child, {"library": library}), "NL")
	parent["rules"]["relegation_places"] = 2
	assert_true(_check(parent, {"library": library})["ok"], "a parent with a child may relegate")
	assert_eq(CustomCompetitionLinks.children(parent, {"library": library}).size(), 1)
	parent["link"] = {"mode": "attach_below", "parent": "custom:" + CHILD}
	assert_true(_errors(child, {"library": library}).contains("loops back"))


func test_cup_rules_report_each_field() -> void:
	var rows := [
		[func(c): c["link"] = {"mode": "attach_below", "parent": "NL"}, "stand alone"],
		[func(c): c["rules"]["europe"] = {"competition": "UEL"}, "rules.europe"],
		[func(c): c["rules"]["byes"] = 2, "rules.byes"],
		[func(c): c["rules"]["cycle"] = "lunar", "rules.cycle"],
		[func(c): c["rules"]["rounds"] = [], "rules.rounds"],
		[func(c): c["rules"].erase("entrants"), "rules.entrants"],
		[func(c): c["rules"]["rounds"][0] = 3, "must be an object"],
		[func(c): c["rules"]["rounds"][1]["id"] = "QF", "used twice"],
		[func(c): c["rules"]["rounds"][1]["id"] = " ", ".id"],
		[func(c): c["rules"]["rounds"][1]["name"] = "", ".name"],
		[func(c): c["rules"]["rounds"][1]["legs"] = 3, ".legs"],
		[func(c): c["rules"]["rounds"][1]["host"] = "moon", ".host"],
		[func(c): c["rules"]["rounds"][1]["extra_time"] = 1, ".extra_time"],
		[func(c): c["rules"]["rounds"][1]["venue"] = 3, ".venue"],
		[func(c): c["rules"]["rounds"][1]["ties"] = 0, ".ties"],
		[func(c): c["rules"]["rounds"][1]["ties"] = 3, "ties need"],
		[func(c): c["rules"]["rounds"][1]["date"] = "soon", ".date"],
		[func(c): c["rules"]["rounds"][1]["date"] = "2030-01-01", "outside the season"],
		[func(c): c["rules"]["rounds"][2]["date"] = "2026-12-01", "before the previous"],
		[func(c): c["rules"]["rounds"][1]["second_leg"] = "2026-01-01", "second_leg"],
		[func(c): c["rules"]["entrants"]["XX"] = 2, "is not a round"],
		[func(c): c["rules"]["entrants"]["QF"] = 0, "must be 1 to 1024"],
		[func(c): c["rules"]["entrants"]["QF"] = 7, "paired"],
		[func(c): c["rules"]["rounds"].pop_back(), "single final"],
		[func(c): c["rules"]["group_stage"] = {"groups": 2}, "group_stage"],
		[func(c): c.erase("entrant_sources"), "entrant_sources: missing"],
		[func(c): c["entrant_sources"].append(4), "must be an object"],
		[func(c): c["entrant_sources"][0]["round"] = "F", "takes entrants"],
		[func(c): c["entrant_sources"][0]["kind"] = "lottery", ".kind"],
		[func(c): c["entrant_sources"][0]["clubs"] = [], "at least one club"],
		[func(c): c["entrant_sources"][0]["clubs"][1] = "NOPE", "neither a shipped club"],
		[func(c): c["entrant_sources"][0]["clubs"][1] = c["entrant_sources"][0]["clubs"][0],
			"already entered"],
		[func(c): c["entrant_sources"][0]["clubs"].pop_back(), "no entrant source"],
	]
	for row in rows:
		var comp := _cup()
		(row[0] as Callable).call(comp)
		var text := _errors(comp)
		assert_true(text.contains(str(row[1])), "%s not reported: %s" % [str(row[1]), text])


func test_group_stage_cups_check_the_group_arithmetic() -> void:
	var comp := _cup()
	var rules: Dictionary = comp["rules"]
	rules["rounds"][0] = {"id": "GS", "name": "Groups", "legs": 0, "date": "2026-09-05"}
	rules["entrants"] = {"GS": 8}
	rules["group_stage"] = {"groups": 2, "size": 4, "advance": 2}
	comp["entrant_sources"][0]["round"] = "GS"
	rules["rounds"][1]["ties"] = 2
	assert_true(_check(comp)["ok"], _errors(comp))
	rules["group_stage"]["advance"] = 4
	assert_true(_errors(comp).contains("advance"))
	rules["group_stage"] = {"groups": 3, "size": 4, "advance": 2}
	assert_true(_errors(comp).contains("do not fill"))


func _sourced(sources: Array, entrants: Dictionary, clubs: int = 8) -> Dictionary:
	var comp := _cup()
	comp["participants"] = []
	comp["rules"] = _cup_rules(clubs)
	comp["rules"]["entrants"] = entrants
	comp["entrant_sources"] = sources
	for round in comp["rules"]["rounds"]:
		round.erase("ties")
	return comp


func test_every_entrant_source_kind_counts_its_clubs() -> void:
	var comp := _sourced([
		{"round": "R64", "kind": "all_of_league", "competitions": ["PL"]},
		{"round": "R64", "kind": "top_n_of_league", "competition": "CH", "n": 10},
		{"round": "R64", "kind": "tier_range", "country": "England", "from": 3, "to": 3},
		{"round": "R64", "kind": "explicit_clubs", "clubs": ["SCO-PAR1"]},
		{"round": "R64", "kind": "cup_winner", "competition": "FAC",
			"fallback": {"competition": "NL", "rank": 1}},
		{"round": "R64", "kind": "stub_pool", "nation": "ENG", "count": 8},
	], {"R64": 64}, 64)
	assert_true(_check(comp)["ok"], _errors(comp))


func test_entrant_sources_refuse_bad_or_double_entries() -> void:
	var rows := [
		[{"kind": "all_of_league", "competitions": []}, "at least one league"],
		[{"kind": "all_of_league", "competitions": ["FAC"]}, "not a league"],
		[{"kind": "all_of_league", "competitions": ["PL", "PL"]}, "already entered"],
		[{"kind": "top_n_of_league", "competition": "UCL", "n": 1}, "not a league"],
		[{"kind": "top_n_of_league", "competition": "PL", "n": 30}, ".n"],
		[{"kind": "tier_range", "country": "Mars", "from": 1, "to": 1}, "no shipped pyramid"],
		[{"kind": "tier_range", "country": "England", "from": 3, "to": 2}, "tiers must run"],
		[{"kind": "explicit_clubs", "clubs": "PL"}, "at least one club"],
		[{"kind": "cup_winner", "competition": "PL"}, "not another cup"],
		[{"kind": "cup_winner", "competition": "FAC"}, ".fallback"],
		[{"kind": "cup_winner", "competition": "FAC", "fallback": {"competition": "FAC"}},
			"fallback.competition"],
		[{"kind": "cup_winner", "competition": "FAC", "fallback": {"competition": "PL",
			"rank": 0}}, "fallback.rank"],
		[{"kind": "stub_pool", "nation": "XXX", "count": 1}, "no stub clubs"],
		[{"kind": "stub_pool", "nation": "ENG", "count": 99}, ".count"],
	]
	for row in rows:
		var source: Dictionary = (row[0] as Dictionary).duplicate(true)
		source["round"] = "QF"
		var text := _errors(_sourced([source], {"QF": 8}))
		assert_true(text.contains(str(row[1])), "%s not reported: %s" % [str(row[1]), text])
	var twice := _sourced([
		{"round": "QF", "kind": "top_n_of_league", "competition": "PL", "n": 2},
		{"round": "QF", "kind": "top_n_of_league", "competition": "PL", "n": 2},
		{"round": "QF", "kind": "stub_pool", "nation": "ENG", "count": 2},
		{"round": "QF", "kind": "stub_pool", "nation": "ENG", "count": 2},
		{"round": "QF", "kind": "cup_winner", "competition": "FAC",
			"fallback": {"competition": "PL", "rank": 1}},
		{"round": "QF", "kind": "cup_winner", "competition": "FAC",
			"fallback": {"competition": "PL", "rank": 1}},
	], {"QF": 8})
	var text := _errors(twice)
	for part in ["PL is already entered", "ENG stubs are already", "winner is already"]:
		assert_true(text.contains(part), "%s: %s" % [part, text])
	assert_true(_errors(_sourced([{"round": "QF", "kind": "top_n_of_league",
		"competition": "PL", "n": 2}], {"QF": 8})).contains("supply 2"))


func test_supercups_are_two_club_finals_or_four_club_minis() -> void:
	var final := _cup_rules(2)
	final["rounds"][0]["date"] = "2026-08-08"
	var comp := _shell("supercup", final, [
		{"round": "F", "kind": "top_n_of_league", "competition": "SPL", "n": 1},
		{"round": "F", "kind": "cup_winner", "competition": "SCUP",
			"fallback": {"competition": "SPL", "rank": 2}}], [])
	assert_true(_check(comp)["ok"], _errors(comp))
	var mini := _shell("supercup", _cup_rules(4), [
		{"round": "SF", "kind": "top_n_of_league", "competition": "SPL", "n": 4}], [])
	assert_true(_check(mini)["ok"], _errors(mini))
	var big := _cup()
	big["kind"] = "supercup"
	assert_true(_errors(big).contains("mini-tournament"))


func test_a_custom_league_can_feed_a_cup() -> void:
	var league := _comp()
	var cup := _sourced([{"round": "QF", "kind": "all_of_league",
		"competitions": ["custom:" + str(league["id"])]},
		{"round": "QF", "kind": "stub_pool", "nation": "ENG", "count": 2}], {"QF": 8})
	assert_true(_check(cup, {"library": {str(league["id"]): league}})["ok"],
		_errors(cup, {"library": {str(league["id"]): league}}))
	assert_eq(CustomCompetitionSchema.kind_of("custom:" + CHILD, ctx), "")
	assert_eq(CustomCompetitionSchema.club_count("custom:" + CHILD, ctx), 0)
	assert_eq(CustomCompetitionSchema.rules_of("custom:" + CHILD, ctx), {})
	assert_eq(CustomCompetitionSchema.custom_id("PL"), "")


func test_inline_clubs_need_distinct_player_ids() -> void:
	var club: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CLUB))
	var comp := _comp()
	comp["participants"][0] = {"kind": "inline_club", "club": club}
	assert_true(_check(comp)["ok"], _errors(comp))
	var twin := club.duplicate(true)
	twin["id"] = CHILD
	comp["participants"][1] = {"kind": "inline_club", "club": twin}
	assert_true(_errors(comp).contains("player id"))


func test_the_oracle_flags_bad_files_and_shared_ids() -> void:
	var stem := str(example["id"]) + ".json"
	var clean := LeagueSetupConstraints.scan("custom_competition", {"custom_competitions": [
		{"file": stem, "doc": _comp()}], "custom_club_ids": {club_id: true}})
	assert_false(_ids(clean).has("C-SETUP-11"), str(clean))
	var twice := LeagueSetupConstraints.scan("custom_competition", {"custom_competitions": [
		{"file": stem, "doc": _comp()}, {"file": stem, "doc": _comp()}],
		"custom_club_ids": {club_id: true}})
	assert_true(_ids(twice).has("C-SETUP-11"))


func _benign() -> Array:
	return [
		func(c): c["notes"] = "kept",
		func(c): c["identity"]["name"] = "Border Premier",
		func(c): c["rules"]["weekend_bias"] = 0.5,
		func(c): c["rules"]["bench"]["named"] = 7,
		func(c): c["participants"].reverse(),
	]


func test_seeded_file_mutations_break_or_keep_c_setup_11() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var breakers := _league_breakers()
	var benign := _benign()
	var stem := str(example["id"]) + ".json"
	for round_index in range(FUZZ_ROUNDS):
		var comp := _comp()
		var bad := rng.randi_range(0, 1) == 0
		var pick := rng.randi_range(0, (breakers if bad else benign).size() - 1)
		if bad:
			(breakers[pick][0] as Callable).call(comp)
		else:
			(benign[pick] as Callable).call(comp)
		var doc: Variant = JSON.parse_string(JSON.stringify(comp, " ", rng.randi() % 2 == 0))
		var report := LeagueSetupConstraints.scan("custom_competition", {"custom_competitions":
			[{"file": stem, "doc": doc}], "custom_club_ids": {club_id: true}})
		assert_eq(_ids(report).has("C-SETUP-11"), bad, "round %d (%s %d): %s" % [round_index,
			"breaking" if bad else "benign", pick, str(report.get("breaches", []))])


func test_the_default_context_reads_saved_custom_clubs() -> void:
	var folder := TestScratch.new_dir("custom_competition_clubs")
	CustomClubStore.dir = folder
	var club: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CLUB))
	assert_false(CustomCompetitionSchema.validate(_comp())["ok"],
		"the example passed with no saved custom club")
	assert_true(CustomClubStore.write(club)["ok"])
	var checked := CustomCompetitionSchema.validate(_comp())
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)
	assert_true(checked["ok"], str(checked["errors"]))


func test_the_catalogue_can_be_swapped_and_rebuilt() -> void:
	var shipped := CustomCompetitionCatalogue.shipped()
	assert_gt(CustomCompetitionCatalogue.playable().size(), 80)
	CustomCompetitionCatalogue.install({"competitions": {}, "clubs": {}, "stubs": {},
		"chains": {}})
	assert_eq(CustomCompetitionCatalogue.playable(), [])
	CustomCompetitionCatalogue.forget()
	assert_eq(CustomCompetitionCatalogue.shipped().size(), shipped.size())
	assert_eq(CustomCompetitionCatalogue.tier_index(shipped, "UCL"), -1)
	assert_false(CustomCompetitionCatalogue.is_bottom(shipped, "UCL"))
	assert_true(CustomCompetitionCatalogue.is_bottom(shipped, "NL"))


func test_an_attached_custom_league_installs_into_a_new_save() -> void:
	TestCustomCompetitionFixture.setup()
	assert_eq(CustomCompetitionCatalog.internal_id(str(TestCustomCompetitionFixture.example["id"])),
		TestCustomCompetitionFixture.custom_id, "the internal id rule drifted")
	assert_true(CustomCompetitionInstall.participant_custom_clubs(null).is_empty(),
		"a null save carries participant clubs")
	var r: Dictionary = TestCustomCompetitionFixture.attached_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("active", false)), "the custom league is not active")
	assert_eq(str(r.get("above", "")), "NL", "the custom league did not attach below NL")
	assert_eq(int(r.get("table_size", 0)), 6, "the custom league did not install six clubs")
	assert_eq(str(r.get("name", "")), "Border League", "the custom name is missing")
	assert_eq(str(r.get("short", "")), "BDL", "the custom code is missing")
	assert_eq(int(r.get("installed_count", 0)), 1,
		"the save did not record the custom competition")
	assert_eq(str(r.get("installed_id", "")), str(TestCustomCompetitionFixture.example["id"]),
		"the installed id drifted")
	assert_eq(int(r.get("club_entry_count", 0)), 1,
		"the referenced custom club was not recorded")
	assert_eq((r.get("missing_clubs", []) as Array).size(), 0,
		"an installed club row is missing")
	assert_true(bool(r.get("referenced_save", false)),
		"the save catalog does not list the referencing save")
	assert_true(bool(r.get("referenced_comp", false)),
		"the competition catalog does not list the referencing save")


func test_a_standalone_league_adds_dual_membership_without_claim() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.standalone_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_eq(int(r.get("members", 0)), 6, "the standalone league lost its members")
	assert_eq(int(r.get("table_size", 0)), 6, "the standalone table is not six clubs")
	assert_true(bool(r.get("shipped_ok", false)), "an existing club lost its shipped membership")
	assert_true(bool(r.get("listed_ok", false)), "an existing club is not in the standalone league")


func test_a_custom_cup_and_supercup_draw_their_rounds() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.cups_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("cup_active", false)), "the custom cup is not active")
	assert_true(bool(r.get("super_active", false)), "the custom supercup is not active")
	assert_true(bool(r.get("has_round", false)), "the custom cup drew no first round")
	assert_eq(int(r.get("tie_count", 0)), 4, "the custom cup is not four ties")
	assert_eq(int(r.get("entrants", 0)), 8, "the custom cup lost its entrants")
	assert_eq(int(r.get("super_ties", 0)), 1, "the custom supercup is not one final")
	assert_eq(int(r.get("installed_count", 0)), 2,
		"the cup save did not record both competitions")
	assert_eq((r.get("no_row", []) as Array).size(), 0, "a cup club lost its row")
	assert_eq((r.get("no_finance", []) as Array).size(), 0, "a cup club has no finance row")
	assert_eq((r.get("unseated", []) as Array).size(), 0, "a cup club has no seated manager")


func test_a_tier_replacement_excises_clubs_refills_cups_and_clamps() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.replacement_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("active", false)), "the replacement league is not active")
	assert_true(bool(r.get("old_inactive", false)), "the replaced tier stayed active")
	assert_eq(str(r.get("above", "")), "SA", "the replacement did not sit under Serie A")
	assert_eq(int(r.get("excised_count", 0)), 5, "the replacement did not excise five clubs")
	assert_true(bool(r.get("excised_gone", false)), "an excised club stayed in the save")
	assert_eq((r.get("missing_pool", []) as Array).size(), 0,
		"a replacement club missed the Coppa pool")
	assert_eq((r.get("stale_pool", []) as Array).size(), 0, "an excised club stayed in the pool")
	assert_eq(int(r.get("pr", 0)), 8, "the Coppa PR pool changed size")
	assert_eq(int(r.get("r1", 0)), 28, "the Coppa R1 pool changed size")
	assert_eq(int(r.get("r16", 0)), 8, "the Coppa R16 pool changed size")
	assert_gte(int(r.get("couplings", 0)), 1, "no coupling was recorded")
	assert_eq(int(r.get("sa_relegation", 0)), 2, "Serie A did not clamp to the smaller count")
	assert_eq(int(r.get("custom_promotion", 0)), 2,
		"the custom league did not clamp to the smaller count")


func test_a_custom_league_promotes_and_relegates_across_the_boundary() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.rollover_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("up_ok", false)),
		"a custom club did not move up into the National League")
	assert_true(bool(r.get("down_ok", false)),
		"a National League club did not drop into the custom league")
	assert_eq(int(r.get("bottom_after", 0)), int(r.get("bottom_before", -1)),
		"the custom league changed size")
	assert_eq(int(r.get("top_after", 0)), int(r.get("top_before", -1)),
		"the National League changed size")


func test_invalid_custom_configurations_are_rejected() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.invalid_cases()
	assert_true(bool(r.get("twin_failed", false)), "two attaches to NL were accepted")
	assert_true(str(r.get("twin_error", "")).contains("both attach below"),
		str(r.get("twin_error", "")))
	assert_true(bool(r.get("claim_failed", false)),
		"a claim on an active shipped league was accepted")
	assert_true(str(r.get("claim_error", "")).contains("still active"),
		str(r.get("claim_error", "")))


func test_a_custom_club_cannot_also_be_placed() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.exclusivity_case()
	assert_true(bool(r.get("failed", false)), "the double-used custom club was accepted")
	assert_true(str(r.get("error", "")).contains("already plays in a custom competition"),
		str(r.get("error", "")))


func test_load_check_blocks_missing_and_notices_edited_competitions() -> void:
	TestCustomCompetitionFixture.setup()
	assert_eq(CustomCompetitionLoadCheck.drift_notice([]), "", "an empty notice was not empty")
	assert_true(CustomCompetitionLoadCheck.drift_notice(["Border League"]).contains(
		"Border League"), "the drift notice dropped the name")
	var r: Dictionary = TestCustomCompetitionFixture.load_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_eq(r.get("drift", []), ["Border League"], "the drift notice lost the name")
	assert_eq(str(r.get("row_name", "")), "Border League", "the drifted file rewrote the save")
	assert_true(bool(r.get("dismissed", false)), "the notice did not dismiss")
	assert_true(bool(r.get("missing_rejected", false)), "a missing competition file still opened")
	assert_true(str(r.get("missing_error", "")).contains("Border League"),
		str(r.get("missing_error", "")))
	assert_true(str(r.get("missing_error", "")).contains("is missing"),
		str(r.get("missing_error", "")))


func test_seeded_dynamic_fuzz_keeps_c_setup_13() -> void:
	assert_true(CustomCompetitionAudit.dynamic_problems({"links": []}).is_empty(),
		"an empty dynamic case raised a breach")
	assert_true(bool(CustomCompetitionSelection.prepare([], []).get("ok", false)),
		"an empty selection was not accepted")
	var failures: Array = TestCustomCompetitionFixture.dynamic_fuzz()
	assert_eq(failures.size(), 0, str(failures))


func test_seeded_load_fuzz_keeps_c_setup_14() -> void:
	var failures: Array = TestCustomCompetitionFixture.load_fuzz()
	assert_eq(failures.size(), 0, str(failures))


func test_the_runtime_audit_keeps_c_setup_13_clean() -> void:
	TestCustomCompetitionFixture.setup()
	var ids: Array = TestCustomCompetitionFixture.runtime_audit()
	assert_false(ids.has("C-SETUP-13"), str(ids))


func test_catalog_and_load_helpers_cover_their_branches() -> void:
	TestCustomCompetitionFixture.setup()
	assert_eq(CustomCompetitionFixtures.group_split("", {"groups": 2}).size(), 2,
		"an empty group split lost a group")
	var group_fixtures := CustomCompetitionFixtures._group_fixtures("custom:g", {
		"groups": 2, "season_start": "2026-08-08", "season_end": "2027-05-22",
		"matchdays": 4}, 7, [["ENG-ARS1", "ENG-AVL1"], ["ENG-BHA1", "ENG-BOU1"]])
	assert_true(group_fixtures.size() >= 4, "the group fixture builder lost its rounds")
	assert_eq(CustomCompetitionCatalog.custom_id("custom:abc"), "abc", "custom id drifted")
	assert_eq(CustomCompetitionCatalog.internal_id("abc"), "custom:abc", "internal id drifted")
	assert_true(CustomCompetitionCatalog.is_custom("custom:abc"), "a custom prefix was missed")
	assert_false(CustomCompetitionCatalog.is_custom("PL"), "a shipped id looked custom")
	assert_true(CustomCompetitionCatalog.installed_entries(null).is_empty(),
		"a null save has installed entries")
	assert_true(CustomCompetitionCatalog.installed_ids(null).is_empty(),
		"a null save has installed ids")
	assert_true(CustomCompetitionCatalog.installed_club_ids(null).is_empty(),
		"a null save has installed clubs")
	assert_true(CustomCompetitionCatalog.referencing("").is_empty(), "a blank id has saves")
	assert_eq(CustomCompetitionLoadCheck.judge({}, {"ok": false}), "blocked",
		"an unreadable file was not blocked")
	assert_eq(CustomCompetitionLoadCheck.reason({"errors": ["missing file is missing"]}),
		"is missing", "the reason dropped the missing hint")
	assert_eq(CustomCompetitionLoadCheck.reason({"errors": []}), "its id does not match this save",
		"a blank error list did not explain the id mismatch")
	assert_true(CustomCompetitionLoadCheck.message([{"kind": "competition",
		"competition_name": "X", "path": "p", "reason": "is missing"}]).contains(
		"custom competition"), "the message dropped its noun")
	assert_true(CustomCompetitionLoadCheck.drift_notice(["A"]).contains("was edited"),
		"a one-file drift notice used the wrong verb")
	assert_true(CustomCompetitionLoadCheck.entries(null).is_empty(), "a null save has entries")


func test_selection_helpers_cover_error_and_conflict_paths() -> void:
	TestCustomCompetitionFixture.setup()
	var bad_kind := CustomCompetitionSelection.prepare([123], ["PL"])
	assert_false(bool(bad_kind.get("ok", false)), "a numeric selection was accepted")
	var missing := {"id": "11111111-1111-4111-8111-111111111111", "format": "custom-competition",
		"version": 1, "kind": "league", "identity": {"name": "M", "short": "M", "code": "M",
			"country": "Italy"}, "link": {"mode": "attach_below",
			"parent": "custom:22222222-2222-4222-8222-222222222222"}}
	var cascaded := CustomCompetitionSelection.prepare([{"doc": missing}], ["SB"])
	assert_false(bool(cascaded.get("ok", false)), "a missing custom parent was accepted")
	var bad_doc: Dictionary = TestCustomCompetitionFixture.example.duplicate(true)
	bad_doc["identity"]["code"] = "x"
	var invalid := CustomCompetitionSelection.prepare([{"doc": bad_doc}], ["NL"])
	assert_false(bool(invalid.get("ok", false)), "an invalid document was accepted")
	var provided := CustomCompetitionSelection.prepare(
		[{"doc": TestCustomCompetitionFixture.example.duplicate(true)}], ["NL"])
	assert_true(bool(provided.get("ok", false)), str(provided.get("error", "")))
	var first := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, 1)
	first["id"] = "33333333-3333-4333-8333-333333333333"
	var second := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, 2)
	second["id"] = "44444444-4444-4444-8444-444444444444"
	var replaced := CustomCompetitionSelection.prepare(
		[{"doc": first}, {"doc": second}], ["SA"])
	assert_false(bool(replaced.get("ok", false)), "two replacements were accepted")
	assert_true(str(replaced.get("error", "")).contains("both replace"),
		str(replaced.get("error", "")))
	var attached := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "attach_below", "parent": "SB"}, 3)
	attached["id"] = "55555555-5555-4555-8555-555555555555"
	var clash := CustomCompetitionSelection.prepare(
		[{"doc": first}, {"doc": attached}], ["SA"])
	assert_false(bool(clash.get("ok", false)), "an attach to a replaced tier was accepted")


func test_dynamic_audit_covers_every_rule_branch() -> void:
	var base := {"shipped": ["PL", "NL"], "links": [{"competition_id": "custom:A",
		"mode": "attach_below", "parent": "NL"}], "rules": {"NL": {"relegation_places": 2},
		"custom:A": {"promotion_places": 2}},
		"clubs": [{"club_id": "C1", "competition_id": "custom:A"},
			{"club_id": "C2", "competition_id": "custom:A", "mode": "dual"}],
		"custom_clubs": [{"custom_club_id": "U1", "competition_id": "custom:A"}],
		"rollover": {"before": {"NL": 20}, "after": {"NL": 20}}}
	assert_true(CustomCompetitionAudit.dynamic_problems(base).is_empty(), "a clean case failed")
	var unknown := base.duplicate(true)
	(unknown["links"] as Array).append({"competition_id": "custom:B", "mode": "sideways"})
	assert_false(CustomCompetitionAudit.dynamic_problems(unknown).is_empty(),
		"an unknown link mode was accepted")
	var loop := base.duplicate(true)
	loop["links"] = [{"competition_id": "custom:A", "mode": "attach_below",
		"parent": "custom:B"}, {"competition_id": "custom:B", "mode": "attach_below",
		"parent": "custom:A"}]
	assert_true(str(CustomCompetitionAudit.dynamic_problems(loop)).contains("loops"),
		"a pyramid cycle was accepted")
	var clash := base.duplicate(true)
	clash["links"] = [{"competition_id": "custom:A", "mode": "replace_tier",
		"replaces": "NL"}, {"competition_id": "custom:B", "mode": "attach_below",
		"parent": "NL"}]
	assert_true(str(CustomCompetitionAudit.dynamic_problems(clash)).contains("attaches below"),
		"an attach to a replaced tier was accepted")
	var tilted := base.duplicate(true)
	(tilted["rules"]["NL"] as Dictionary)["relegation_places"] = 4
	assert_true(str(CustomCompetitionAudit.dynamic_problems(tilted)).contains("promotes"),
		"an unbalanced boundary was accepted")
	var doubled := base.duplicate(true)
	doubled["placements"] = [{"custom_club_id": "U1", "slot_id": "ENG-ARS1"}]
	assert_true(str(CustomCompetitionAudit.dynamic_problems(doubled)).contains("placement"),
		"a custom club used twice was accepted")
	var lost := base.duplicate(true)
	lost["rollover"] = {"before": {"NL": 20}, "after": {}}
	assert_false(CustomCompetitionAudit.dynamic_problems(lost).is_empty(),
		"a league lost at rollover was accepted")
