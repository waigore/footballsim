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
	assert_true(LeagueSetupPayloadScopes.payload({}).is_empty(),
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


func test_league_setup_detail_cases_match_the_queue_rules() -> void:
	var clean: Array = [
		_detail_case(
			_detail_state(["PL", "PL", "CH"], {"PL": "full", "CH": "full"}, {}, {}),
			{"kind": "cancel_all"}, _detail_ok(), {"PL": "", "CH": ""}),
		_detail_case(
			_detail_state(["PL", "CH", "L1"], {"PL": "full", "CH": "fast", "L1": "fast"},
				{}, {}),
			{"kind": "nation_floor", "country": "England", "floor_id": "CH"},
			_detail_ok(), {"PL": "", "CH": "full", "L1": ""}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "full"}, {}, {}),
			{"kind": "nation_floor", "country": "England", "floor_id": ""},
			_detail_refusal(SimulationDetailQueue.CODE_LAST_FULL), {}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {}, {}),
			{"kind": "nation_floor", "country": "Narnia", "floor_id": ""},
			_detail_refusal(SimulationDetailQueue.CODE_UNKNOWN_COUNTRY), {}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {}, {}),
			{"kind": "nation_floor", "country": "England", "floor_id": "L2"},
			_detail_refusal(SimulationDetailQueue.CODE_INVALID_FLOOR), {}),
		_detail_case(
			_detail_state(["PL", "CH", "L1"], {"PL": "full", "CH": "fast", "L1": "fast"},
				{}, {}),
			{"kind": "competition", "competition_id": "CH", "detail": "full"},
			_detail_ok(), {"PL": "", "CH": "full", "L1": ""}),
		_detail_case(
			_detail_state(["PL", "CH", "L1"], {"PL": "full", "CH": "full", "L1": "full"},
				{}, {}),
			{"kind": "competition", "competition_id": "L1", "detail": "fast"},
			_detail_ok(), {"PL": "", "CH": "", "L1": "fast"}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {}, {}),
			{"kind": "competition", "competition_id": "CH", "detail": "medium"},
			_detail_refusal(SimulationDetailQueue.CODE_INVALID_DETAIL), {}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {}, {}),
			{"kind": "competition", "competition_id": "ZZ", "detail": "full"},
			_detail_refusal(SimulationDetailQueue.CODE_UNKNOWN_COMPETITION), {}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "full"}, {}, {}),
			{"kind": "competition", "competition_id": "PL", "detail": "fast"},
			_detail_refusal(SimulationDetailQueue.CODE_LAST_FULL), {}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "full"}, {},
				{"CH": ["Test FC"]}),
			{"kind": "competition", "competition_id": "CH", "detail": "fast"},
			_detail_refusal(SimulationDetailReads.CODE_CUSTOM_CLUB), {}),
		_detail_case(
			_detail_state(["PL", "CH", "L1"], {"PL": "full", "CH": "fast", "L1": "fast"},
				{"CH": "full", "L1": "fast"}, {}),
			{"kind": "cancel_nation", "country": "England"},
			_detail_ok(), {"PL": "", "CH": "", "L1": ""}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {}, {}),
			{"kind": "cancel_nation", "country": "Narnia"},
			_detail_refusal(SimulationDetailQueue.CODE_UNKNOWN_COUNTRY), {}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {"CH": "full"},
				{}),
			{"kind": "cancel_competition", "competition_id": "CH"},
			_detail_ok(), {"PL": "", "CH": ""}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {}, {}),
			{"kind": "cancel_competition", "competition_id": "ZZ"},
			_detail_refusal(SimulationDetailQueue.CODE_UNKNOWN_COMPETITION), {}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {"CH": "full"},
				{}),
			{"kind": "cancel_all"}, _detail_ok(), {"PL": "", "CH": ""}),
		_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "fast"}, {}, {}),
			{"kind": "mystery"}, _detail_refusal("bad_request"), {}),
	]
	for case in clean:
		assert_eq(LeagueSetupDetailCases.cases([case]), [], str(case["request"]))
		var report: Dictionary = LeagueSetupConstraints.scan("detail_switch",
			{"detail_cases": [case]})
		assert_eq(report.get("breaches", []), [], str(case["request"]))
	var broken: Array = [
		[_detail_case(
			_detail_state(["PL", "CH"], {"PL": "full", "CH": "full"}, {},
				{"PL": ["Host FC"]}),
			{"kind": "competition", "competition_id": "PL", "detail": "fast"},
			{"ok": false, "code": "", "reason": ""},
			{"PL": "fast", "CH": "fast", "ZZ": "fast"}), "plain-English reason"],
		[_detail_case(
			_detail_state(["PL", "CH", "L1"], {"PL": "full", "CH": "fast", "L1": "full"},
				{}, {}),
			{"kind": "cancel_all"}, _detail_ok(), {"PL": "", "CH": "", "L1": ""}),
			"below a Fast tier"],
		[_detail_case(
			_detail_state(["PL"], {"PL": "full"}, {}, {}),
			{"kind": "cancel_all"}, _detail_ok(), {"PL": "full"}),
			"no-op target"],
		[_detail_case(
			_detail_state(["PL"], {"PL": "full"}, {}, {}),
			{"kind": "cancel_all"}, _detail_ok(), {"PL": "medium"}),
			"invalid pending detail"],
		[_detail_case(
			_detail_state(["PL"], {"PL": "full"}, {}, {}),
			{"kind": "nation_floor", "country": "Narnia", "floor_id": ""},
			{"ok": true, "code": SimulationDetailQueue.CODE_UNKNOWN_COUNTRY,
				"reason": "Ignored"}, {}),
			"reported ok=true"],
	]
	for entry in broken:
		var case: Dictionary = entry[0]
		var direct: Array = LeagueSetupDetailCases.cases([case])
		assert_false(direct.is_empty(), str(case["request"]))
		for raw in direct:
			assert_eq(str((raw as Dictionary).get("id", "")), "C-SETUP-19",
				"a detail breach named another predicate")
		assert_true(_detail_has_text(direct, str(entry[1])),
			"missing detail breach for " + str(case["request"]))
		var report: Dictionary = LeagueSetupConstraints.scan("detail_switch",
			{"detail_cases": [case]})
		assert_eq(_detail_ids(report), _detail_ids({"breaches": direct}),
			"the detail scope dispatch diverged")


func _detail_ok() -> Dictionary:
	return {"ok": true, "code": "", "reason": ""}


func _detail_refusal(code: String) -> Dictionary:
	return {"ok": false, "code": code, "reason": "Refused by the queue."}


func _detail_state(actives: Array, details: Dictionary, pending: Dictionary,
		hosts: Dictionary) -> Dictionary:
	return {"actives": actives, "details": details, "pending": pending, "hosts": hosts}


func _detail_case(state: Dictionary, request: Dictionary, result: Dictionary,
		after: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	out["request"] = request
	out["result"] = result
	out["after"] = {"pending": after}
	return out


func _detail_ids(report: Dictionary) -> Array:
	var out: Array = []
	for raw in report.get("breaches", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _detail_has_text(found: Array, part: String) -> bool:
	for raw in found:
		if str((raw as Dictionary).get("detail", "")).contains(part):
			return true
	return false
