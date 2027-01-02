extends GdToolsTest


func test_tidy_collapses_whitespace_and_trims() -> void:
	assert_eq(PlayerNameRules.tidy("  Pedro   González  "), "Pedro González",
		"the rules stopped collapsing inner spaces")
	assert_eq(PlayerNameRules.tidy("   "), "", "blank text did not tidy to empty")


func test_profile_of_falls_back_to_western() -> void:
	assert_eq(PlayerNameRules.profile_of({"profile": "lusophone"}),
		PlayerNameRules.PROFILE_LUSOPHONE, "a known profile was dropped")
	assert_eq(PlayerNameRules.profile_of({"profile": "unknown"}),
		PlayerNameRules.PROFILE_WESTERN, "an unknown profile did not fall back")
	assert_eq(PlayerNameRules.profile_of({}), PlayerNameRules.PROFILE_WESTERN,
		"a missing profile did not fall back")


func test_surname_units_group_particles_and_keep_trailing_ones() -> void:
	var units := PlayerNameRules.surname_units(
		"Pedro Almeida da Silva".split(" ", false))
	assert_eq(units.size(), 2, "the surname units were not split")
	assert_eq(" ".join(units[0]), "Almeida", "the first surname unit drifted")
	assert_eq(" ".join(units[1]), "da Silva", "the particle was dropped")
	var trailing := PlayerNameRules.surname_units("Jordan van".split(" ", false))
	assert_eq(trailing.size(), 1, "a trailing particle was lost")
	assert_eq(" ".join(trailing[0]), "van", "a trailing particle was dropped")


func test_derive_display_name_covers_each_cultural_rule() -> void:
	assert_eq(PlayerNameRules.derive_display_name("Pedri"), "Pedri",
		"a mononym stopped passing through")
	assert_eq(PlayerNameRules.derive_display_name("Pedro González López",
		PlayerNameRules.PROFILE_HISPANIC), "P. González",
		"the paternal surname was not kept")
	assert_eq(PlayerNameRules.derive_display_name("Nicolás de la Cruz Vega",
		PlayerNameRules.PROFILE_HISPANIC), "N. de la Cruz",
		"the paternal particle was dropped")
	assert_eq(PlayerNameRules.derive_display_name("Pedro Almeida da Silva",
		PlayerNameRules.PROFILE_LUSOPHONE), "P. da Silva",
		"the final particle was dropped")
	assert_eq(PlayerNameRules.derive_display_name("Virgil van Dijk",
		PlayerNameRules.PROFILE_WESTERN), "V. van Dijk",
		"the western particle was dropped")
	assert_eq(PlayerNameRules.derive_display_name("Kim Min-jun",
		PlayerNameRules.PROFILE_EAST_FAMILY), "K. Min-jun",
		"the family-first order was lost")
	assert_eq(PlayerNameRules.derive_display_name("Kaoru Mitoma",
		PlayerNameRules.PROFILE_EAST_WESTERN), "K. Mitoma",
		"the western-order east profile drifted")
	assert_eq(PlayerNameRules.derive_display_name("   "), "",
		"blank text did not derive empty")


func test_pair_valid_for_pool_checks_each_profile() -> void:
	var western := {"profile": "western_single", "first": ["Alex"], "last": ["Novak"]}
	assert_true(PlayerNameRules.pair_valid_for_pool("A. Novak", "Alex Novak", western),
		"a valid western pair was rejected")
	assert_false(PlayerNameRules.pair_valid_for_pool("A. Novak", "A. Novak", western),
		"a bare display full name passed")
	var hispanic := {"profile": "hispanic_dual", "first": ["Pedro"],
		"last": ["González", "López"], "dual_share": 1.0}
	assert_true(PlayerNameRules.pair_valid_for_pool("P. González",
		"Pedro González López", hispanic), "a valid dual pair was rejected")
	assert_false(PlayerNameRules.pair_valid_for_pool("P. González", "Pedro González",
		hispanic), "a single surname passed the dual profile")
	var lusophone := {"profile": "lusophone", "first": ["Rafael"],
		"last": ["Silva", "Santos"], "mononym_share": 0.2,
		"mononyms": [{"name": "Rafinha", "first": "Rafael"}]}
	assert_true(PlayerNameRules.pair_valid_for_pool("Rafinha",
		"Rafael Silva Santos", lusophone), "a valid lusophone mononym was rejected")
	assert_true(PlayerNameRules.pair_valid_for_pool("R. Santos",
		"Rafael Silva Santos", lusophone), "a valid lusophone pair was rejected")
	assert_false(PlayerNameRules.pair_valid_for_pool("Rafinha",
		"Pedro Silva Santos", lusophone), "a mononym took an unrelated given name")
	var family := {"profile": "east_asian_family_first", "first": ["Min-jun"],
		"last": ["Kim"]}
	assert_true(PlayerNameRules.pair_valid_for_pool("K. Min-jun", "Kim Min-jun",
		family), "a valid family-first pair was rejected")
	assert_false(PlayerNameRules.pair_valid_for_pool("K. Min-jun", "Min-jun Kim",
		family), "a given-first pair passed the family-first profile")


func test_space_size_counts_tiny_and_empty_pools() -> void:
	var pool := {"profile": "western_single", "first": ["Alex"], "last": ["Novak"]}
	assert_eq(PlayerNameRules.space_size(pool), 1, "a one-name pool had the wrong size")
	assert_eq(PlayerNameRules.space_size({}), 0, "an empty pool reported free space")
