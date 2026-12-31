extends GdToolsTest


func test_news_context_resolves_saga_moves_and_labels() -> void:
	var context := {
		"deals": {
			"d1": {"from_club_id": "A", "to_club_id": "B", "player_id": "P", "war_id": ""},
			"d2": {"from_club_id": "C", "to_club_id": "D", "player_id": "Q", "war_id": "w1"},
		},
		"wars": {"w1": {"from_club_id": "C", "buyer_id": "D", "player_id": "Q"}},
		"clubs": {"A": "Alpha", "B": "Beta"},
		"players": {"P": "Player One"},
	}
	assert_true(ConstraintNewsContext.transfer({"kind": LeagueInterestEvent.KIND_TRANSFER}),
		"the transfer kind was not recognised")
	assert_true(ConstraintNewsContext.transfer({"kind": "interest_open"}),
		"a transfer subkind was not recognised")
	assert_false(ConstraintNewsContext.transfer({"kind": LeagueInterestEvent.KIND_INJURY}),
		"an injury read as a transfer")
	assert_eq(ConstraintNewsContext.expected({"ref_kind": "deal", "ref_id": "d1"}, context),
		"deal|d1", "a plain deal expected the wrong saga key")
	assert_eq(ConstraintNewsContext.expected({"ref_kind": "deal", "ref_id": "d2"}, context),
		"war|w1", "a war deal expected the wrong saga key")
	assert_eq(ConstraintNewsContext.expected({"ref_kind": "war", "ref_id": "w1"}, context),
		"war|w1", "a war expected the wrong saga key")
	assert_eq(ConstraintNewsContext.expected({"ref_kind": "", "ref_id": "d1"}, context), "",
		"a non-saga row expected a saga key")
	assert_eq(ConstraintNewsContext.info("deal|d1", context),
		{"seller": "A", "buyer": "B", "player": "P"}, "a deal info read the wrong move")
	assert_eq(ConstraintNewsContext.info("war|w1", context),
		{"seller": "C", "buyer": "D", "player": "Q"}, "a war info read the wrong move")
	assert_eq(ConstraintNewsContext.info("missing|1", context), {},
		"a missing saga produced info")
	assert_eq(ConstraintNewsContext.club_name("A", context), "Alpha",
		"a club name was not read from the context")
	assert_eq(ConstraintNewsContext.club_name("", context), "",
		"an empty club id named a club")
	assert_eq(ConstraintNewsContext.player_name("P", context), "Player One",
		"a player name was not read from the context")
	assert_eq(ConstraintNewsContext.player_name("missing", context), "",
		"a missing player produced a name")


func test_news_render_flags_null_names_and_broken_details() -> void:
	var null_rows := ConstraintNewsRender.check([{"club_name": "<null>"}], {})
	assert_eq(null_rows.size(), 1, "a null rendered name was not flagged")
	assert_eq(str((null_rows[0] as Dictionary).get("id", "")), "C-NEWS-04",
		"a null rendered name named another predicate")
	var row := {
		"kind": LeagueInterestEvent.KIND_TRANSFER, "ref_kind": "", "ref_id": "",
		"subkind": "rumour", "club_id": "", "other_club_id": "B", "player_id": "",
		"club_name": "→ Alpha", "other_name": "Beta", "player_name": "", "payload": "{}",
	}
	var broken := ConstraintNewsRender.check([row], {})
	assert_eq(broken.size(), 1, "a broken rendered detail was not flagged")
	assert_eq(str((broken[0] as Dictionary).get("id", "")), "C-NEWS-04",
		"a broken rendered detail named another predicate")
	var clean_row := {
		"kind": LeagueInterestEvent.KIND_TRANSFER, "ref_kind": "", "ref_id": "",
		"subkind": "rumour", "club_id": "A", "other_club_id": "B", "player_id": "",
		"club_name": "Alpha", "other_name": "Beta", "player_name": "", "payload": "{}",
	}
	assert_true(ConstraintNewsRender.check([clean_row], {}).is_empty(),
		"a clean rendered row reported a breach")


func test_truth_scope_passes_and_delegates_the_scan() -> void:
	assert_true(CommentaryTruthScopes.breaches({}).is_empty(),
		"an empty truth context reported breaches")
	var aggregate := {
		"tie_home": "H1", "tie_away": "A1",
		"tie_home_abbr": "HOM", "tie_away_abbr": "AWY",
		"home_goals": 1, "away_goals": 0, "leg": 2, "legs": 2,
		"has_aggregate": true, "fixture_home": "H1", "fixture_away": "A1", "final": false,
	}
	var ctx := {
		"scoring": true,
		"home_id": "H1", "away_id": "A1",
		"home_abbr": "HOM", "away_abbr": "AWY",
		"aggregate": aggregate,
		"table": {"rows": [], "by_club": {}},
		"streaks": {"home": {}, "away": {}},
	}
	assert_true(CommentaryTruthScopes.breaches(ctx).is_empty(),
		"an aggregate truth context reported " + str(CommentaryTruthScopes.breaches(ctx)))
	assert_eq(CommentaryConstraints.scan("truth", ctx).get("breaches", []),
		CommentaryTruthScopes.breaches(ctx), "the truth scope dispatch diverged")
	var knockout := ctx.duplicate(true)
	knockout["knockout"] = true
	assert_true(CommentaryTruthScopes.breaches(knockout).is_empty(),
		"a knockout truth context reported " + str(CommentaryTruthScopes.breaches(knockout)))
	var final_ctx := knockout.duplicate(true)
	final_ctx["final"] = true
	assert_true(CommentaryTruthScopes.breaches(final_ctx).is_empty(),
		"a final truth context reported " + str(CommentaryTruthScopes.breaches(final_ctx)))
	var streak := ctx.duplicate(true)
	streak["aggregate"] = {}
	streak["streaks"] = {"home": {"kind": "unbeaten", "run": 5, "club_abbr": "HOM"},
		"away": {}}
	assert_true(CommentaryTruthScopes.breaches(streak).is_empty(),
		"a streak truth context reported " + str(CommentaryTruthScopes.breaches(streak)))
	var table_ctx := ctx.duplicate(true)
	table_ctx["aggregate"] = {}
	table_ctx["relegation_places"] = 3
	table_ctx["table"] = {
		"rows": [
			{"club_id": "OTH", "club_name": "Other", "club_abbr": "OTH", "played": 10,
				"won": 3, "drawn": 2, "lost": 5, "gf": 10, "ga": 10, "points": 11,
				"position": 1},
			{"club_id": "H1", "club_name": "Home Club", "club_abbr": "HOM", "played": 10,
				"won": 3, "drawn": 0, "lost": 7, "gf": 8, "ga": 6, "points": 9,
				"position": 2},
			{"club_id": "A1", "club_name": "Away Club", "club_abbr": "AWY", "played": 10,
				"won": 3, "drawn": 0, "lost": 7, "gf": 7, "ga": 9, "points": 9,
				"position": 3},
		],
		"by_club": {"OTH": {"position": 1}, "H1": {"position": 2}, "A1": {"position": 3}},
		"wins_first": false, "competition_id": "PL",
	}
	assert_true(CommentaryTruthScopes.breaches(table_ctx).is_empty(),
		"a table truth context reported " + str(CommentaryTruthScopes.breaches(table_ctx)))


func test_league_setup_scope_modules_own_their_checks() -> void:
	var regions := LeagueSetupPayloadScopes.regions([])
	assert_false(regions.is_empty(), "an empty region list missed every country")
	assert_eq(str((regions[0] as Dictionary).get("id", "")), "C-SETUP-01",
		"the region scope named another predicate")
	assert_true(LeagueSetupPayloadScopes.season_start({}).is_empty(),
		"an empty season-start context reported a breach")
	var start := LeagueSetupPayloadScopes.season_start({
		"calendar_year_tiers": 2, "split_year_tiers": 0, "start": "europe"})
	assert_eq(str((start[0] as Dictionary).get("id", "")), "C-SETUP-04",
		"the season-start scope named another predicate")
	assert_true(LeagueSetupPayloadScopes.payload({}, [], []).is_empty(),
		"an empty payload reported a breach")
	var placement := LeagueSetupCustomScopes.placements([
		{"placements": [], "clubs": [], "actives": [], "customs": [], "before": 1, "after": 2}])
	assert_eq(str((placement[0] as Dictionary).get("id", "")), "C-SETUP-08",
		"the placement scope named another predicate")
	var excision := LeagueSetupCustomScopes.excision({"present": ["P"], "removed": ["P"]})
	assert_eq(str((excision[0] as Dictionary).get("id", "")), "C-SETUP-09",
		"the excision scope named another predicate")
	assert_true(LeagueSetupCustomScopes.custom_clubs([]).is_empty(),
		"an empty custom-club list reported a breach")
	assert_true(LeagueSetupCustomScopes.statures({}).is_empty(),
		"a statures context without cases reported a breach")
	assert_true(LeagueSetupCustomScopes.custom_competitions([], {}).is_empty(),
		"an empty custom-competition list reported a breach")
	var load_case := {
		"entry": {"custom_club_id": "c1", "club_name": "Club", "fingerprint": "fp"},
		"read": {"ok": true, "club": {"id": "c1", "fingerprint": "fp"}},
		"verdict": "clean", "mutated": true,
	}
	var loaded := LeagueSetupLoadScopes.load_cases([load_case])
	assert_eq(str((loaded[0] as Dictionary).get("id", "")), "C-SETUP-10",
		"the load scope named another predicate")
	var comp_case := {
		"kind": "competition",
		"entry": {"custom_competition_id": "comp:1", "competition_name": "Custom",
			"fingerprint": "fp"},
		"read": {"ok": true, "competition": {"id": "comp:1", "fingerprint": "fp"}},
		"verdict": "clean", "mutated": true,
	}
	var comp_loaded := LeagueSetupLoadScopes.load_cases([comp_case])
	assert_eq(str((comp_loaded[0] as Dictionary).get("id", "")), "C-SETUP-14",
		"the competition-load scope named another predicate")
	var isolation := LeagueSetupLoadScopes.save_isolation({
		"save_isolation": {"tables": ["season_stat"], "meta": ["source"]}})
	assert_eq(isolation.size(), 2, "the isolation scope missed the banned table or key")
	assert_eq(str((isolation[0] as Dictionary).get("id", "")), "C-SETUP-12",
		"the isolation scope named another predicate")
	assert_true(LeagueSetupLoadScopes.dynamic_cases({}).is_empty(),
		"an empty dynamic context reported a breach")


func test_development_scope_modules_own_their_checks() -> void:
	assert_true(DevelopmentArchetypeScopes.archetypes({}).is_empty(),
		"a clean archetype context reported a breach")
	assert_true(DevelopmentArchetypeScopes.archetypes({"archetype": "missing"}).is_empty(),
		"an unmatched archetype filter reported a breach")
	var peak := DevelopmentArchetypeScopes.archetypes({"peak_age": 99.0})
	assert_false(peak.is_empty(), "an out-of-band archetype peak was not reported")
	assert_eq(str((peak[0] as Dictionary).get("id", "")), "C-DEV-08",
		"the archetype scope named another predicate")
	assert_true(DevelopmentProjectionScopes.projection({}).is_empty(),
		"a clean projection scope reported a breach")
	var stepped := DevelopmentProjectionScopes.projection({"point_zero_stepped": true})
	assert_false(stepped.is_empty(), "a stepped point zero was not reported")
	assert_eq(str((stepped[0] as Dictionary).get("id", "")), "C-DEV-09",
		"the projection scope named another predicate")
	var cards := DevelopmentProjectionScopes.projection({"card_offset": 1})
	assert_false(cards.is_empty(), "a shifted projected card was not reported")
	assert_eq(str((cards[0] as Dictionary).get("id", "")), "C-DEV-09",
		"the card projection scope named another predicate")
	assert_true(DevelopmentTickScopes.determinism({}).is_empty(),
		"a tick determinism check without a month reported a breach")
