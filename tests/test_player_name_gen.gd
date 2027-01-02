extends GdToolsTest


const PROFILES := ["western_single", "hispanic_dual", "lusophone",
	"east_asian_western_order", "east_asian_family_first"]


func _word_set(values: Array) -> Dictionary:
	var out := {}
	for raw in values:
		out[str(raw)] = true
	return out


func _mononym_names(pool: Dictionary) -> Dictionary:
	var out := {}
	for raw in pool.get("mononyms", []):
		out[str((raw as Dictionary).get("name", ""))] = true
	return out


func _mononym_firsts(pool: Dictionary) -> Dictionary:
	var out := {}
	for raw in pool.get("mononyms", []):
		out[str((raw as Dictionary).get("name", ""))] = str((raw as Dictionary).get("first", ""))
	return out


func _rest_after_first(full_name: String, firsts: Array) -> String:
	for raw in firsts:
		var lead := str(raw) + " "
		if full_name.begins_with(lead):
			return full_name.substr(lead.length())
	return full_name


func test_the_pool_file_holds_thirty_four_nationality_pools() -> void:
	var pools := PlayerNameGen.pools()
	assert_eq(pools.size(), 34, "youth_names.json should hold thirty-four pools")
	for nation in ["Denmark", "Sweden", "England", "Spain", "Brazil", "Portugal", "Japan",
			"South Korea", "Israel", "Default"]:
		assert_true(pools.has(nation), "youth_names.json is missing the %s pool" % nation)


func test_every_pool_declares_a_profile_masculine_names_and_codes() -> void:
	var pools := PlayerNameGen.pools()
	for key in pools:
		var pool: Dictionary = pools[key]
		assert_true(PROFILES.has(str(pool.get("profile", ""))),
			"%s declares no known cultural profile" % str(key))
		var firsts: Array = pool.get("first", [])
		var lasts: Array = pool.get("last", [])
		assert_gte(firsts.size(), 10, "%s has a thin given-name pool" % str(key))
		assert_gte(lasts.size(), 10, "%s has a thin surname pool" % str(key))
		for raw in firsts:
			var first := str(raw)
			assert_true(first.length() >= 2 and not first.ends_with("."),
				"%s holds a bare initial: %s" % [str(key), first])
		for raw in lasts:
			assert_true(str(raw).length() >= 2, "%s holds a bare initial surname" % str(key))
		if str(key) != "Default":
			assert_true((pool.get("codes", []) as Array).size() > 0,
				"%s declares no country codes" % str(key))


func test_mononym_entries_pair_with_a_given_name_from_the_pool() -> void:
	var pools := PlayerNameGen.pools()
	for key in pools:
		var pool: Dictionary = pools[key]
		var firsts: Array = pool.get("first", [])
		for raw in pool.get("mononyms", []):
			var entry: Dictionary = raw
			assert_true(firsts.has(str(entry.get("first", ""))),
				"%s mononym %s pairs with an outside given name"
					% [str(key), str(entry.get("name", ""))])
			assert_gte(str(entry.get("name", "")).length(), 3,
				"%s holds a one-letter mononym" % str(key))


func test_dutch_particles_stay_lowercase_and_other_pools_keep_their_casing() -> void:
	var pools := PlayerNameGen.pools()
	var dutch: Array = pools["Netherlands"]["last"]
	assert_true(dutch.has("van Dijk") and dutch.has("de Jong") and dutch.has("de Vries")
		and dutch.has("van Leeuwen"), "Dutch particles lost their lowercase spelling")
	for raw in dutch:
		var last := str(raw)
		assert_false(last.begins_with("De ") or last.begins_with("Van ")
			or last.begins_with("Den "), "a Dutch particle was capitalised: %s" % last)
	assert_true((pools["Belgium"]["last"] as Array).has("De Smet"),
		"Belgium lost its authentic casing")
	assert_true((pools["Italy"]["last"] as Array).has("De Luca"),
		"Italy lost its authentic casing")
	assert_true((pools["Spain"]["last"] as Array).has("de la Cruz"),
		"Spain lost its particle surnames")
	assert_true((pools["Brazil"]["last"] as Array).has("da Silva"),
		"Brazil lost its particle surnames")


func test_israel_uses_full_masculine_given_names() -> void:
	var firsts: Array = PlayerNameGen.pools()["Israel"]["first"]
	assert_gte(firsts.size(), 16, "Israel should hold at least sixteen given names")
	for raw in firsts:
		var first := str(raw)
		assert_true(first.length() >= 2 and not first.ends_with("."),
			"Israel still holds an initial: %s" % first)


func test_slavic_pools_use_masculine_surnames_only() -> void:
	for key in ["Czechia", "Poland"]:
		var lasts: Array = PlayerNameGen.pools()[key]["last"]
		for raw in lasts:
			var last := str(raw)
			assert_false(last.ends_with("ová") or last.ends_with("ska") or last.ends_with("eva"),
				"%s holds a feminine surname: %s" % [key, last])


func test_pool_resolution_handles_aliases_and_unknown_nations() -> void:
	assert_eq(PlayerNameGen.pool_key("England"), "England")
	assert_eq(PlayerNameGen.pool_key("england"), "England")
	assert_eq(PlayerNameGen.pool_key("TUR"), "Turkey")
	assert_eq(PlayerNameGen.pool_key("Türkiye"), "Turkey")
	assert_eq(PlayerNameGen.pool_key("WAL"), "England")
	assert_eq(PlayerNameGen.pool_key("NIR"), "England")
	assert_eq(PlayerNameGen.pool_key("ESP"), "Spain")
	assert_eq(PlayerNameGen.pool_key("Atlantis"), "Default")
	assert_true(PlayerNameGen.pool_for("Turkey").has("first"), "Turkey lost its pool")
	assert_true(PlayerNameGen.pair_valid_for_pool("P. García", "Pablo García Martínez", "ESP"),
		"a Spanish code did not resolve its pool")
	assert_false(PlayerNameGen.pair_valid_for_pool("P. García", "Pablo García", "ESP"),
		"Spain accepted a single surname pair")
	assert_true(PlayerNameGen.pair_valid_for_pool("S. Martínez", "Santiago Martínez", "Argentina"),
		"Argentina refused a single surname pair")
	assert_false(PlayerNameGen.pair_valid_for_pool("D. van Dijk", "Daan van Dijk", "Japan"),
		"a Dutch pair passed as Japanese")


func test_generated_pairs_conform_to_every_pool() -> void:
	var pools := PlayerNameGen.pools()
	for key in pools:
		for seed_value in range(1, 41):
			var pair := PlayerNameGen.generate(str(key), seed_value, "probe|%s" % str(key), 7)
			var name := str(pair.get("name", ""))
			var full := str(pair.get("full_name", ""))
			assert_true(name != "" and full != "", "%s produced an empty name" % str(key))
			assert_lte(name.length(), 32, "%s name broke the cap" % str(key))
			assert_lte(full.length(), 64, "%s full name broke the cap" % str(key))
			assert_true(PlayerNameGen.pair_valid_for_pool(name, full, str(key)),
				"%s produced a non-conforming pair: %s / %s" % [str(key), name, full])


func test_hispanic_dual_profile_rolls_two_distinct_surnames_and_mononyms() -> void:
	var pool := PlayerNameGen.pool_for("Spain")
	var mononyms := _mononym_firsts(pool)
	var lasts := _word_set(pool["last"])
	var mononym_hits := 0
	var dual_hits := 0
	for seed_value in range(1, 201):
		var pair := PlayerNameGen.generate("Spain", seed_value, "profile|spain", 5)
		var name := str(pair["name"])
		var full := str(pair["full_name"])
		if mononyms.has(name):
			mononym_hits += 1
			assert_true(full.begins_with(str(mononyms[name]) + " "),
				"%s full name does not use its legal first name: %s" % [name, full])
			continue
		var rest := _rest_after_first(full, pool["first"])
		var tokens := rest.split(" ", false)
		assert_true(tokens.size() >= 2, "Spain rolled a single surname: %s" % full)
		var shown := name.substr(name.find(". ") + 2)
		assert_true(rest.begins_with(shown + " "),
			"Spain display name did not keep the paternal surname: %s / %s" % [name, full])
		var maternal := rest.substr(shown.length() + 1)
		assert_true(lasts.has(maternal) and maternal != shown,
			"Spain rolled a repeated or unknown maternal surname: %s" % full)
		dual_hits += 1
	assert_gt(mononym_hits, 0, "Spain never rolled a mononym")
	assert_gt(dual_hits, 100, "Spain never rolled a dual surname")


func test_argentina_rolls_both_dual_and_single_surnames() -> void:
	var pool := PlayerNameGen.pool_for("Argentina")
	var lasts := _word_set(pool["last"])
	var saw_single := false
	var saw_dual := false
	for seed_value in range(1, 301):
		var pair := PlayerNameGen.generate("Argentina", seed_value, "profile|arg", 5)
		var rest := _rest_after_first(str(pair["full_name"]), pool["first"])
		if lasts.has(rest):
			saw_single = true
		else:
			saw_dual = true
	assert_true(saw_single, "Argentina never rolled a single surname")
	assert_true(saw_dual, "Argentina never rolled a dual surname")


func test_lusophone_profile_rolls_mononyms_two_word_and_dual_surnames() -> void:
	var pool := PlayerNameGen.pool_for("Brazil")
	var mononyms := _mononym_names(pool)
	var mononym_hits := 0
	var two_word_hits := 0
	for seed_value in range(1, 301):
		var pair := PlayerNameGen.generate("Brazil", seed_value, "profile|brazil", 5)
		var name := str(pair["name"])
		var full := str(pair["full_name"])
		assert_true(PlayerNameGen.pair_valid_for_pool(name, full, "Brazil"),
			"Brazil produced a non-conforming pair: %s / %s" % [name, full])
		if mononyms.has(name):
			mononym_hits += 1
		elif name.find(". ") < 0:
			two_word_hits += 1
	assert_gt(mononym_hits, 20, "Brazil never rolled a mononym")
	assert_gt(two_word_hits, 10, "Brazil never rolled a two-word name")
	assert_lt(mononym_hits, 300, "Brazil always rolled a mononym")


func test_east_asian_profiles_keep_their_name_order() -> void:
	var japan := PlayerNameGen.pool_for("Japan")
	var jfirst := _word_set(japan["first"])
	var jlast := _word_set(japan["last"])
	for seed_value in range(1, 41):
		var pair := PlayerNameGen.generate("Japan", seed_value, "profile|jpn", 2)
		var parts := str(pair["full_name"]).split(" ", false)
		assert_eq(parts.size(), 2, "Japan full name is not two tokens")
		assert_true(jfirst.has(parts[0]) and jlast.has(parts[1]),
			"Japan reversed its name order: %s" % str(pair["full_name"]))
		assert_eq(str(pair["name"]), "%s. %s" % [parts[0].substr(0, 1), parts[1]],
			"Japan display name broke")
	var korea := PlayerNameGen.pool_for("South Korea")
	var kfirst := _word_set(korea["first"])
	var klast := _word_set(korea["last"])
	for seed_value in range(1, 41):
		var pair := PlayerNameGen.generate("South Korea", seed_value, "profile|kor", 2)
		var parts := str(pair["full_name"]).split(" ", false)
		assert_eq(parts.size(), 2, "Korea full name is not two tokens")
		assert_true(klast.has(parts[0]) and kfirst.has(parts[1]),
			"Korea reversed its name order: %s" % str(pair["full_name"]))
		assert_eq(str(pair["name"]), "%s. %s" % [parts[0].substr(0, 1), parts[1]],
			"Korea display name broke")


func test_derive_display_name_rules_match_each_culture() -> void:
	assert_eq(PlayerNameGen.derive_display_name("Pedri"), "Pedri")
	assert_eq(PlayerNameGen.derive_display_name("  Pedro   González   López "), "P. López")
	assert_eq(PlayerNameGen.derive_display_name("Pedro González López", "Spain"), "P. González")
	assert_eq(PlayerNameGen.derive_display_name("Nicolás de la Cruz Vega", "Uruguay"),
		"N. de la Cruz")
	assert_eq(PlayerNameGen.derive_display_name("Lionel Messi", "Argentina"), "L. Messi")
	assert_eq(PlayerNameGen.derive_display_name("Virgil van Dijk", "Netherlands"),
		"V. van Dijk")
	assert_eq(PlayerNameGen.derive_display_name("Frenkie de Jong"), "F. de Jong")
	assert_eq(PlayerNameGen.derive_display_name("Jude Victor William Bellingham", "England"),
		"J. Bellingham")
	assert_eq(PlayerNameGen.derive_display_name("João Silva Santos", "Brazil"), "J. Santos")
	assert_eq(PlayerNameGen.derive_display_name("Pedro Almeida da Silva", "Portugal"),
		"P. da Silva")
	assert_eq(PlayerNameGen.derive_display_name("Kaoru Mitoma", "Japan"), "K. Mitoma")
	assert_eq(PlayerNameGen.derive_display_name("Kim Min-jun", "South Korea"), "K. Min-jun")
	assert_eq(PlayerNameGen.derive_display_name("Lee Kang-in", "South Korea"), "L. Kang-in")
	assert_eq(PlayerNameGen.derive_display_name("Luca De Luca", "Italy"), "L. De Luca")
	assert_eq(PlayerNameGen.derive_display_name("Sergio de la Cruz Romero", "Spain"),
		"S. de la Cruz")
	assert_eq(PlayerNameGen.derive_display_name("Daan van Dijk", "Netherlands"), "D. van Dijk")
	assert_eq(PlayerNameGen.derive_display_name("   "), "")
	assert_eq(PlayerNameGen.derive_display_name("Jordan van"), "J. van")
	var long := PlayerNameGen.derive_display_name(
		"Maximiliano Alejandro Fernández de la Cruz Villanueva")
	assert_lte(long.length(), 32, "a derived display name broke the cap")
	assert_eq(long, long.strip_edges(), "a derived display name kept trailing whitespace")


func test_the_shared_seed_mix_is_deterministic() -> void:
	assert_eq(MarketSeed.mix(41, "name|mix", 9), MarketSeed.mix(41, "name|mix", 9),
		"the shared seed mix stopped being deterministic")
	var unit := MarketSeed.unit(41, "name|mix", 9)
	assert_true(unit >= 0.0 and unit < 1.0, "the shared seed unit left 0 to 1")


func test_the_name_rules_tidy_and_cap_names() -> void:
	assert_eq(PlayerNameRules.tidy("  Pedro   González  "), "Pedro González",
		"the name rules stopped tidying names")
	assert_eq(PlayerNameRules.NAME_CAP, 32, "the display name cap changed")
	assert_eq(PlayerNameRules.FULL_CAP, 64, "the full name cap changed")
	assert_eq(PlayerNameRules.profile_of({"profile": "lusophone"}),
		PlayerNameRules.PROFILE_LUSOPHONE, "the name rules lost a profile")


func test_generation_is_deterministic_and_avoids_taken_and_avoid_names() -> void:
	var first := PlayerNameGen.generate("England", 99, "det|key", 11)
	var again := PlayerNameGen.generate("England", 99, "det|key", 11)
	assert_eq(first, again, "the same inputs did not reproduce the pair")
	var taken := {}
	taken[JobPeople.normalise_name(str(first["name"]))] = true
	taken[JobPeople.normalise_name(str(first["full_name"]))] = true
	var second := PlayerNameGen.generate("England", 99, "det|key", 11, taken)
	assert_ne(second["name"], first["name"], "a taken name was reused")
	assert_ne(second["full_name"], first["full_name"], "a taken full name was reused")
	var avoid := {}
	avoid[JobPeople.normalise_name(str(second["name"]))] = true
	avoid[JobPeople.normalise_name(str(second["full_name"]))] = true
	var third := PlayerNameGen.generate("England", 99, "det|key", 11, {}, avoid)
	assert_ne(third["name"], second["name"],
		"the current pair was kept while a free different pair exists")


func test_derived_display_names_round_trip_generated_full_names() -> void:
	for key in ["England", "Spain", "Brazil", "Netherlands", "Japan", "South Korea"]:
		for seed_value in range(1, 21):
			var pair := PlayerNameGen.generate(str(key), seed_value, "round|%s" % str(key), 3)
			var derived := PlayerNameGen.derive_display_name(str(pair["full_name"]), str(key))
			assert_true(derived != "", "%s derived an empty display name" % str(key))
			assert_lte(derived.length(), 32, "%s derived name broke the cap" % str(key))


func test_squad_and_single_player_generation_fit_the_speed_budgets() -> void:
	var started := Time.get_ticks_usec()
	var squad := CustomClubSquad.generate(70, "ENG", Formations.DEFAULT_FORMATION, 4242)
	var squad_usec := Time.get_ticks_usec() - started
	assert_eq(squad.size(), CustomClubSquad.SIZE, "the squad size changed")
	assert_lt(squad_usec, 100000, "a 24-player squad took %d ms" % int(squad_usec / 1000))
	var club := CustomClubDefaults.build("Speed Town", "established", "ENG", 9)
	var before := Time.get_ticks_usec()
	var rolled := CustomClubPlayerGen.generate(club, 77)
	var single_usec := Time.get_ticks_usec() - before
	assert_lt(single_usec, 5000, "a single-player roll took %d us" % single_usec)
	assert_true(str(rolled.get("full_name", "")) != "", "a single-player roll lost its full name")
	var taken := {}
	for raw in squad:
		taken[JobPeople.normalise_name(str((raw as Dictionary)["name"]))] = true
		taken[JobPeople.normalise_name(str((raw as Dictionary)["full_name"]))] = true
	assert_eq(taken.size(), CustomClubSquad.SIZE * 2,
		"a generated squad reused a name across players")
