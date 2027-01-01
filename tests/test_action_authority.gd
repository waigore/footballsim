extends GdToolsTest


func _row(category: String, scope: String, sim_entry: Array, coupled: bool = false) -> Dictionary:
	return {
		"category": category,
		"scope": scope,
		"sim_entry": sim_entry,
		"god_coupled": coupled,
	}


func _ro() -> Dictionary:
	return _row("read_only", "none", [])


func test_valid_tables_pass() -> void:
	var table := {
		"news:": _ro(),
		"continue": _row("all", "world", ["LeagueSeasonAdvance.begin", "LeagueSeasonAdvance.auto"]),
		"god:force:": _row("god", "world", ["MarketDeals.force"]),
		"market:act:recall": _row("manager", "loan_parent", ["MarketLoans.recall"], true),
		"market:act:exercise": _row("manager", "loan_loanee", ["MarketLoans.exercise_option"]),
		"kick": _row("all", "fixture_side", ["MatchEngine._init"]),
	}
	assert_eq(ActionAuthority.validate_table(table), [] as Array[String],
		"a valid table was rejected")


func test_invalid_category_is_a_fault() -> void:
	var faults := ActionAuthority.validate_table({"x": _row("admin", "world", ["A.b"])})
	assert_eq(faults.size(), 1, "an invalid category was not flagged")
	assert_true(faults[0].contains("invalid category"), "the fault did not name the category")


func test_read_only_requires_none_and_empty_entry() -> void:
	var faults := ActionAuthority.validate_table({
		"a": _row("read_only", "world", []),
		"b": _row("read_only", "none", ["MarketDeals.force"]),
	})
	assert_eq(faults.size(), 2, "read_only scope and sim_entry faults were not both flagged")


func test_god_and_all_require_scope_and_entry() -> void:
	var faults := ActionAuthority.validate_table({
		"a": _row("god", "none", []),
		"b": _row("all", "club", []),
	})
	assert_eq(faults.size(), 4, "god and all constraints were not fully enforced")


func test_manager_requires_entity_scope_and_entry() -> void:
	var faults := ActionAuthority.validate_table({
		"a": _row("manager", "world", ["MarketLoans.recall"]),
		"b": _row("manager", "player_club", []),
	})
	assert_eq(faults.size(), 2, "manager entity-scope and sim_entry constraints were not enforced")


func test_god_coupled_only_on_manager() -> void:
	var faults := ActionAuthority.validate_table({
		"a": _row("god", "world", ["MarketDeals.force"], true),
		"b": _row("manager", "loan_parent", ["MarketLoans.recall"], true),
	})
	assert_eq(faults.size(), 1, "god_coupled was allowed outside manager")
	assert_true(faults[0].contains("god_coupled"), "the fault did not name god_coupled")


func test_sim_entry_must_be_class_method() -> void:
	var faults := ActionAuthority.validate_table({
		"a": _row("god", "world", ["MarketDeals"]),
		"b": _row("god", "world", ["market-deals.force"]),
	})
	assert_eq(faults.size(), 2, "malformed sim_entry values were not flagged")


func test_resolve_prefers_exact_then_longest_prefix() -> void:
	var table := {
		"market:act:force": _row("god", "world", ["MarketDeals.force"]),
		"market:act:": _ro(),
		"god:force:": _row("god", "world", ["MarketDeals.force"]),
		"god:": _ro(),
	}
	assert_eq(ActionAuthority.resolve(table, "market:act:force").get("category"), "god",
		"exact key did not win")
	assert_eq(ActionAuthority.resolve(table, "market:act:block").get("category"), "read_only",
		"the longer prefix did not win")
	assert_eq(ActionAuthority.resolve(table, "god:force:deal-1").get("category"), "god",
		"a compound verb key was not resolved as a prefix")
	assert_eq(ActionAuthority.resolve(table, "unknown"), {}, "an unknown id resolved to an entry")
