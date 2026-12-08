extends GdToolsTest


const PLANT_PATH := "res://data/league_setup_plants.json"
const REGIONS_PATH := "res://data/league_regions.json"


func _clean_regions() -> Array:
	LeagueRegions.install()
	return LeagueRegions.regions()


func _payload(floors: Dictionary, cups_off: Array = []) -> Dictionary:
	return {"floors": floors, "competitions": LeagueFloors.floor_set(floors),
		"cups": LeagueFloors.cups_on(floors, cups_off)}


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_clean_seed_regions_read_europe_first_and_in_authored_order() -> void:
	var records := _clean_regions()
	assert_gte(records.size(), 1, "the shipped seed holds no region")
	assert_eq(str((records[0] as Dictionary)["id"]), "europe", "Europe is not the first region")
	assert_eq(LeagueRegions.countries_in("europe"),
		["England", "Spain", "Germany", "Italy", "Netherlands", "France", "Portugal"],
		"Europe's countries are not in the authored order")
	assert_eq(LeagueRegions.label("europe"), "Europe", "the region lost its label")
	var continental := LeagueRegions.continental("europe")
	assert_eq(str(continental.get("id", "")), "UEFA", "Europe carries no continental control")
	assert_eq(str(continental.get("label", "")), "UEFA CLUB COMPETITIONS (2026/27)",
		"the continental control lost its label")
	assert_true(bool(continental.get("default_on", false)), "the continental control does not default on")
	assert_eq(str(continental.get("adds", "")), "ADDS UCL · UEL · UECL",
		"the continental control lost its adds line")


func test_every_seeded_country_sits_in_exactly_one_region() -> void:
	_clean_regions()
	assert_eq(LeagueRegions.duplicates(), [], "a country is listed twice")
	var expected := {"Brazil": "south_america", "Argentina": "south_america"}
	for country in LeagueTiers.countries():
		assert_eq(LeagueRegions.region_id(str(country)),
			str(expected.get(str(country), "europe")),
			"%s sits in the wrong region" % str(country))
	assert_eq(LeagueRegions.region_id("Atlantis"), "", "an unknown country joined a region")
	assert_eq(LeagueRegions.region_of("Atlantis"), {}, "an unknown country resolved to a record")


func test_a_country_listed_twice_or_missing_fails_the_predicate() -> void:
	var doubled: Array = _clean_regions()
	(doubled[0] as Dictionary)["countries"].append("England")
	LeagueRegions.install(doubled)
	assert_eq(LeagueRegions.duplicates(), ["England"], "the doubled country was not caught")
	var report := LeagueSetupConstraints.scan("league_setup", {})
	assert_eq(_ids(report), ["C-SETUP-01"], "the doubled seed did not breach the region rule")

	var thin: Array = [{"id": "europe", "label": "Europe", "order": 0,
		"countries": ["England", "Spain", "Germany"], "continental": {}}]
	LeagueRegions.install(thin)
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", {})), ["C-SETUP-01"],
		"a seeded country in no region did not breach the rule")
	_clean_regions()
	assert_true(bool(LeagueSetupConstraints.scan("league_setup", {}).get("ok", false)),
		"the clean seed is not green")


func test_a_floor_choice_buys_that_league_and_every_league_above_it() -> void:
	for country in LeagueTiers.countries():
		var chain: Array = LeagueTiers.chain(str(country))
		for i in range(chain.size()):
			var floor_id := str(chain[i])
			var got := LeagueFloors.floor_set({str(country): floor_id})
			assert_eq(got, chain.slice(0, i + 1),
				"%s floor %s did not buy the tiers above it" % [str(country), floor_id])


func test_floor_choices_read_the_pyramid_top_down_with_what_they_buy() -> void:
	var choices := LeagueFloors.floor_choices("England")
	assert_eq(str((choices[0] as Dictionary)["id"]), LeagueFloors.OFF,
		"the off option is not first")
	assert_eq(str((choices[0] as Dictionary)["label"]), "NOT IN THIS SAVE",
		"the off option lost its copy")
	assert_eq(str((choices[1] as Dictionary)["label"]), "PREMIER LEAGUE · 1 LEAGUE",
		"the top floor does not name its league")
	assert_eq(str((choices[2] as Dictionary)["label"]), "CHAMPIONSHIP · 2 LEAGUES",
		"the second floor lost its cascade count")
	assert_eq(str((choices[5] as Dictionary)["label"]), "NATIONAL LEAGUE · 5 LEAGUES",
		"the bottom floor lost its cascade count")
	assert_eq(LeagueFloors.floor_choices("England").size(), 6, "England's floor list lost an option")
	assert_eq(str((LeagueFloors.floor_choices("Spain")[1] as Dictionary)["label"]),
		"LA LIGA · 1 LEAGUE", "Spain's top floor reads off its own seed")
	assert_eq(LeagueFloors.floor_label("England", ""), "NOT IN THIS SAVE",
		"the closed control would show a blank")


func test_floors_round_trip_through_the_competition_list() -> void:
	for country in LeagueTiers.countries():
		var chain: Array = LeagueTiers.chain(str(country))
		for i in range(chain.size()):
			var floors := {str(country): str(chain[i])}
			var back := LeagueFloors.floors_from(LeagueFloors.floor_set(floors))
			assert_eq(str(back.get(str(country), "")), str(chain[i]),
				"%s did not round-trip" % str(chain[i]))
	var multi := {"England": "L2", "Spain": "LL2", "Germany": "", "Italy": ""}
	assert_eq(LeagueFloors.floor_set(multi), ["PL", "CH", "L1", "L2", "LL", "LL2"],
		"two floors did not merge into one published-order set")
	assert_eq(LeagueFloors.floor_set({"England": ""}), [], "the off floor still bought leagues")


func test_a_competition_with_no_chain_still_resolves() -> void:
	var floors := {"England": "PL", "OBSCURE": "OBSCURE"}
	var comps := LeagueFloors.floor_set(floors)
	assert_true(comps.has("OBSCURE"), "a chained-less competition was dropped from the payload")
	assert_true(comps.has("PL"), "the known country left the payload")
	assert_eq(str(LeagueFloors.floor_label("OBSCURE", "OBSCURE")), "OBSCURE · 1 LEAGUE",
		"a chained-less competition grew no label")


func test_regions_group_only_nations_with_a_record_and_keep_one_ungrouped_tail() -> void:
	var groups := LeagueRegions.groups(["Italy", "England", "Atlantis", "Spain"])
	assert_eq(groups.size(), 2, "the group pass lost a section")
	assert_eq(str((groups[0] as Dictionary)["id"]), "europe", "Europe did not lead")
	assert_eq((groups[0] as Dictionary)["countries"], ["England", "Spain", "Italy"],
		"Europe's rows are not in the authored order")
	assert_eq(str((groups[1] as Dictionary)["id"]), "UNGROUPED", "the tail is not UNGROUPED")
	assert_eq((groups[1] as Dictionary)["countries"], ["Atlantis"], "the loose nation left its tail")
	assert_eq(LeagueRegions.groups([]), [], "an empty save grew a section")


func test_the_payload_rule_cups_follow_a_nation_that_is_on() -> void:
	var floors := {"England": "CH", "Spain": "", "Germany": "", "Italy": ""}
	var payload := _payload(floors)
	assert_eq(payload["competitions"], ["PL", "CH"], "the payload is not the close-up")
	assert_eq(payload["cups"], ["England"], "cups did not follow the only nation that is on")
	assert_true(bool(LeagueSetupConstraints.scan("league_setup", payload).get("ok", false)),
		"a legal payload breached the setup rules")

	var off_cups := _payload(floors, ["England"])
	assert_eq(off_cups["cups"], [], "a remembered off choice still ran cups")

	var broken := {"floors": {"England": "CH"}, "competitions": ["CH"], "cups": []}
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", broken)), ["C-SETUP-02"],
		"a payload that dropped the league above did not breach the floor rule")


func test_zero_nations_is_a_breach_not_a_default() -> void:
	var floors := {"England": "", "Spain": "", "Germany": "", "Italy": ""}
	var payload := _payload(floors)
	assert_eq(payload["competitions"], [], "the all-off form still drafted a competition")
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", payload)), ["C-SETUP-03"],
		"an empty create payload did not breach the at-least-one rule")


func test_the_clean_registry_reads_three_predicates() -> void:
	var counts := LeagueSetupConstraints.registry_counts()
	assert_eq(int(counts["total"]), 5, "the registry should hold five predicates")
	assert_eq(int(counts["checked"]), 5, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(LeagueSetupConstraints.checked_ids().size(), 5,
		"every tiered predicate needs a check")


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/league_setup_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not LeagueSetupConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))
	assert_true(not names.is_empty(), "the corpus is empty")


func test_each_plant_override_raises_its_named_predicates() -> void:
	var seed_countries: Array = LeagueTiers.countries()
	var controls := 0
	for spec in TestPlants.all(PLANT_PATH):
		var overrides := TestPlants.overrides(spec)
		var found: Array = []
		if overrides.has("regions"):
			LeagueRegions.install(overrides["regions"])
			found.append_array(_ids(LeagueSetupConstraints.scan("league_setup", {})))
			LeagueRegions.install()
		if overrides.has("competitions") or overrides.has("floors") or overrides.has("cups"):
			found.append_array(_ids(LeagueSetupConstraints.scan("league_setup",
				{"floors": overrides.get("floors", {}),
					"competitions": overrides.get("competitions", []),
					"cups": overrides.get("cups", [])})))
		found = Array(found).duplicate()
		var unique: Array = []
		for raw_id in found:
			if not unique.has(raw_id):
				unique.append(raw_id)
		if TestPlants.miss(spec):
			controls += 1
			assert_eq(unique, [], "%s: a control plant flagged %s" % [str(spec["name"]), str(unique)])
			continue
		for raw_id in TestPlants.expected(spec):
			assert_true(unique.has(str(raw_id)), "%s: %s was not proved" % [
				str(spec["name"]), str(raw_id)])
	_clean_regions()
	assert_gte(controls, 1, "the corpus holds no must-miss control plant")
	assert_gte(seed_countries.size(), 4, "the seed lost a country")


func test_the_regions_file_loads_by_authority_not_dictionary_order() -> void:
	var text := FileAccess.get_file_as_string(REGIONS_PATH)
	assert_true(text != "", "the region records are missing")
	var parsed: Dictionary = JSON.parse_string(text)
	var records: Array = parsed.get("regions", [])
	assert_gte(records.size(), 1, "the file declares no region")
	LeagueRegions.install()
	assert_eq(LeagueRegions.regions(), records, "the loader reordered the records")
