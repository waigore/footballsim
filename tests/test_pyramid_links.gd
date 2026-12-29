extends GdToolsTest


const CACHE_DIR := "cache_pyramid_links"
const PLANT_PATH := "res://data/season_geometry_plants.json"
const ID := "C-GEOM-24"
const SEED := 2416
const FUZZ_ITERATIONS := 60
const LEGACY_SWAPS := [["BSA", "BSB"], ["APD", "APN"], ["GSL", "GSL2"], ["ABL", "AL2"],
	["DSL", "DSL2"], ["IPL", "IL2"], ["CPA", "CPB"], ["URU1", "URU2"], ["ECU1", "ECU2"],
	["CHI1", "CHI2"], ["SC3", "SD"]]
const CUSTOM := {
	"CUA": {"kind": "league", "clubs": 18, "split_after": 22,
		"link": {"mode": "attach_below", "parent": "NL"}},
	"CUB": {"kind": "league", "clubs": 10, "link": {"mode": "standalone", "chain": "Atlantis"}},
	"CUC": {"kind": "league", "clubs": 12, "link": {"mode": "attach_below", "parent": "CUB"}},
	"CUD": {"kind": "league", "clubs": 20, "link": {"mode": "replace_tier", "replaces": "SB"}},
	"CUE": {"kind": "league", "link": {"mode": "attach_below", "parent": "PL"}},
}

var db_dir := ""


func before_all() -> void:
	db_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.cache_dir = db_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLDatabase.execute(LeagueRulesStore.CREATE_SQL)
	LeaguePyramidLinks.set_overlay([])


func after_all() -> void:
	LeaguePyramidLinks.set_overlay([])
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	TestScratch.clear(db_dir)


func _seed_custom() -> void:
	for cid in CUSTOM.keys():
		PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, "
			+ "season_label, country, rules) VALUES (?, ?, ?, '2026/27', 'Custom', ?);",
			[cid, cid, cid, JSON.stringify(CUSTOM[cid])])
	PLDatabase.invalidate_caches()


func _drop_custom() -> void:
	for cid in CUSTOM.keys():
		PLDatabase.execute("DELETE FROM competition WHERE id = ?;", [cid])
	PLDatabase.invalidate_caches()


func _ids(found: Array) -> Array:
	var out: Array = []
	for raw in found:
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func test_the_shipped_registry_resolves_to_the_built_in_chains() -> void:
	var state := LeaguePyramidLinks.resolve(LeaguePyramidLinks.BUILT_IN, [])
	assert_eq(state["chains"], LeaguePyramidLinks.BUILT_IN, "the shipped chains drifted")
	assert_eq(state["unresolved"], [], "a shipped chain refused itself")
	assert_eq(GeometryLinkScopes.chain_breaches(state["chains"], []), [],
		"the shipped chains read dirty")
	assert_eq(LeaguePyramidLinks.chains(), LeaguePyramidLinks.BUILT_IN,
		"the live registry is not the shipped one on a clean seed")


func test_the_derived_direct_swaps_match_the_legacy_list() -> void:
	var derived := LeagueDirectSwap.tiers()
	assert_eq(derived.size(), LEGACY_SWAPS.size(), "derived swaps: %s" % str(derived))
	for pair in LEGACY_SWAPS:
		assert_true(derived.has(pair), "%s lost its direct swap" % str(pair))
	assert_false(derived.has(["BL", "BL2"]), "the Bundesliga tie turned into a direct swap")


func test_every_shipped_pair_has_one_settle_path() -> void:
	for key in LeaguePyramidLinks.BUILT_IN.keys():
		var chain: Array = LeaguePyramidLinks.BUILT_IN[key]
		for i in range(chain.size() - 1):
			var top := str(chain[i])
			var bottom := str(chain[i + 1])
			var path := GeometryLinkScopes.settle_path(top, bottom,
				LeagueRulesStore.declared(top), LeagueRulesStore.declared(bottom))
			assert_ne(path, "", "%s/%s has no settle path" % [top, bottom])
	assert_eq(GeometryLinkScopes.settle_path("BL", "BL2", LeagueRulesStore.declared("BL"),
		LeagueRulesStore.declared("BL2")), GeometryLinkScopes.TIE)
	assert_eq(GeometryLinkScopes.settle_path("X", "Y", {"relegation_playoff_places": 1},
		{"playoff_format": ""}), "", "an unhandled pair found a path")
	assert_eq(_ids(GeometryLinkScopes.path_breaches("X", "Y", {"relegation_playoff_places": 1},
		{"playoff_format": ""})), [ID], "an unhandled pair was not caught")


func test_shipped_rules_read_their_templates() -> void:
	for cid in LeaguePyramidLinks.index().keys():
		assert_true(LeagueRulesStore.shipped(str(cid)), "%s lost its template" % str(cid))
	assert_false(LeagueRulesStore.shipped("NOPE"), "an unknown ID found a template")
	assert_true(bool(LeagueRulesStore.declared("ALM").get("closed", false)),
		"the A-League lost its closed flag")
	assert_eq(int(LeagueRulesStore.declared("APD").get("promedio_years", 0)), 3)
	assert_eq(int(LeagueRulesStore.declared("SPL").get("split_after", 0)), 33)
	assert_eq(LeagueRulesStore.declared("NOPE"), LeagueRulesStore.declared(""),
		"an unknown ID did not fall back to the defaults")


func test_custom_rows_link_into_the_registry_and_merge_their_rules() -> void:
	_seed_custom()
	var chains := LeaguePyramidLinks.chains()
	assert_eq(chains["England"], ["PL", "CH", "L1", "L2", "NL", "CUA"],
		"the attached tier did not hang below the National League")
	assert_eq(chains["Italy"], ["SA", "CUD", "SC3", "SD"], "the replacement did not take Serie B's slot")
	assert_eq(chains["Atlantis"], ["CUB", "CUC"], "the custom chain did not form")
	var refused := LeaguePyramidLinks.unresolved()
	assert_eq(refused.size(), 1, "refused: %s" % str(refused))
	assert_eq(str((refused[0] as Dictionary)["competition_id"]), "CUE")
	assert_eq(LeaguePyramidLinks.applied().size(), 4, "four links should apply")
	var rules := LeagueRulesStore.read("CUA")
	assert_eq(int(rules["clubs"]), 18, "the custom club count was dropped")
	assert_eq(int(rules["split_after"]), 22, "the custom split was dropped")
	assert_eq(str(rules["calendar_mode"]), "generated")
	assert_eq(int(LeagueRulesStore.normalize({"competition_id": "CUA"})["split_after"]), 22)
	assert_eq(int(LeagueRulesStore.declared("CUA").get("split_after", 0)), 22,
		"the declared custom rules dropped the split")
	assert_false(bool(LeagueRulesStore.declared("CUA").get("closed", false)),
		"a custom tier read closed")
	assert_eq(LeagueDirectSwap.tiers().has(["NL", "CUA"]), LeagueDirectSwap.swaps(
		LeagueRulesStore.declared("NL"), LeagueRulesStore.declared("CUA")))
	assert_true(LeagueDirectSwap.tiers().has(["CUB", "CUC"]), "the custom chain does not swap")
	assert_true(_ids(GeometryLinkScopes.link_breaches(["PL", "CH"])).has(ID),
		"the refused link was not reported")
	_drop_custom()
	assert_eq(LeaguePyramidLinks.chains(), LeaguePyramidLinks.BUILT_IN,
		"the registry kept the dropped custom rows")


func test_the_overlay_previews_links_before_a_save_holds_them() -> void:
	LeaguePyramidLinks.set_overlay([{"competition_id": "NEW1", "mode": "standalone"},
		{"competition_id": "NEW2", "mode": "attach_below", "parent": "NEW1"}])
	assert_eq(LeaguePyramidLinks.chains()["NEW1"], ["NEW1", "NEW2"], "the overlay did not apply")
	assert_eq(LeaguePyramidLinks.overlay().size(), 2)
	assert_eq(int((LeaguePyramidLinks.index()["NEW2"] as Dictionary)["tier"]), 1)
	LeaguePyramidLinks.set_overlay([])
	assert_false(LeaguePyramidLinks.chains().has("NEW1"), "the cleared overlay stuck")
	assert_eq(LeaguePyramidLinks.link_of("X", {"link": "standalone"}), {},
		"a malformed link was accepted")
	assert_eq(LeaguePyramidLinks.link_of("X", {"kind": "cup", "link": {"mode": "standalone"}}),
		{}, "a cup joined a pyramid")


func test_the_link_plant_trips_its_predicate() -> void:
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	var spec := {}
	for raw in (corpus as Dictionary).get("plants", []):
		if str((raw as Dictionary).get("name", "")) == "pyramid_link_refused":
			spec = raw
	assert_false(spec.is_empty(), "the corpus lost its link plant")
	assert_false(_ids(GeometryLinkScopes.link_breaches(["PL", "CH"])).has(ID),
		"the clean seed already reported a refused link")
	for step in spec["sql"]:
		PLDatabase.execute(str((step as Dictionary)["sql"]))
	PLDatabase.invalidate_caches()
	assert_true(_ids(GeometryLinkScopes.link_breaches(["PL", "CH"])).has(ID),
		"the planted link was not caught")
	PLDatabase.execute("UPDATE competition SET rules = json_remove(rules, '$.link') "
		+ "WHERE id = 'CH';")
	PLDatabase.invalidate_caches()


func _base(rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	for c in range(rng.randi_range(1, 4)):
		var chain: Array = []
		for t in range(rng.randi_range(1, 4)):
			chain.append("B%d_%d" % [c, t])
		out["C%d" % c] = chain
	return out


func _links(rng: RandomNumberGenerator, base: Dictionary) -> Array:
	var known: Array = []
	for key in base.keys():
		known.append_array(base[key])
	var out: Array = []
	for i in range(rng.randi_range(0, 8)):
		var cid := "L%d" % i if rng.randf() < 0.9 else str(known[rng.randi_range(0,
			known.size() - 1)])
		var pool := known + ["L%d" % rng.randi_range(0, 9), "GHOST"]
		var mode: String = ["standalone", "attach_below", "replace_tier", "sideways"][
			rng.randi_range(0, 3)]
		out.append({"competition_id": cid, "mode": mode,
			"parent": str(pool[rng.randi_range(0, pool.size() - 1)]),
			"replaces": str(pool[rng.randi_range(0, pool.size() - 1)]),
			"chain": "" if rng.randf() < 0.7 else "C%d" % rng.randi_range(0, 5)})
	return out


func _check_applied(state: Dictionary, base: Dictionary, seed_value: int) -> void:
	var index: Dictionary = state["index"]
	for raw in state["applied"]:
		var link: Dictionary = raw
		var cid := str(link["competition_id"])
		assert_true(index.has(cid), "seed %d lost applied %s" % [seed_value, cid])
		var at: Dictionary = index.get(cid, {})
		match str(link["mode"]):
			"attach_below":
				var parent: Dictionary = index.get(str(link["parent"]), {})
				assert_eq(str(parent.get("chain", "")), str(at.get("chain", "?")),
					"seed %d hung %s off another chain" % [seed_value, cid])
				assert_eq(int(parent.get("tier", -9)) + 1, int(at.get("tier", -1)),
					"seed %d hung %s off a non-bottom tier" % [seed_value, cid])
			"replace_tier":
				assert_false(index.has(str(link["replaces"])),
					"seed %d kept the replaced tier" % seed_value)
				assert_true(base.has(str(at.get("chain", ""))),
					"seed %d replaced into a custom chain" % seed_value)
			"standalone":
				assert_eq(int(at.get("tier", -1)), 0, "seed %d standalone is not a head" % seed_value)


func test_seeded_random_links_resolve_cleanly_and_drift_is_caught() -> void:
	for iteration in range(FUZZ_ITERATIONS):
		var seed_value := SEED + iteration
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var base := _base(rng)
		var links := _links(rng, base)
		var state := LeaguePyramidLinks.resolve(base, links)
		assert_eq((state["applied"] as Array).size() + (state["unresolved"] as Array).size(),
			links.size(), "seed %d dropped a link" % seed_value)
		assert_true(_seated_once(state["chains"]), "seed %d seated a tier twice" % seed_value)
		assert_eq(GeometryLinkScopes.chain_breaches(state["chains"], []), [],
			"seed %d resolved a dirty registry" % seed_value)
		_check_applied(state, base, seed_value)
		for raw in state["unresolved"]:
			assert_ne(str((raw as Dictionary).get("reason", "")), "",
				"seed %d refused a link without a reason" % seed_value)
		var chains: Dictionary = (state["chains"] as Dictionary).duplicate(true)
		var first := str(chains.keys()[0])
		var doubled: Array = chains[first]
		doubled.append(str(doubled[0]))
		assert_true(_ids(GeometryLinkScopes.chain_breaches(chains, [])).has(ID),
			"seed %d missed a doubled seat" % seed_value)
		chains[first] = []
		assert_true(_ids(GeometryLinkScopes.chain_breaches(chains, [])).has(ID),
			"seed %d missed an empty chain" % seed_value)
		var refused := GeometryLinkScopes.chain_breaches(state["chains"], state["unresolved"])
		assert_eq(refused.size(), (state["unresolved"] as Array).size(),
			"seed %d did not report every refused link" % seed_value)


func _seated_once(chains: Dictionary) -> bool:
	var seen := {}
	for key in chains.keys():
		if (chains[key] as Array).is_empty():
			return false
		for cid in chains[key]:
			if seen.has(str(cid)):
				return false
			seen[str(cid)] = true
	return true
