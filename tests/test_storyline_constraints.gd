extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_storyline_constraints")
var CACHE_DIR := TestScratch.dir("cache_test_storyline_constraints")
const SEED := 7319

var season: LeagueSeasonReport = null


func before_all() -> void:
	StorylineConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonReport.create("Storyline Constraints", "generated", "fixture_days", SEED)
	assert_not_null(season, "the storyline constraints season was not created")
	var guard := 0
	while season.record.fixtures.played() < 20 and guard < 80:
		season.advance()
		guard += 1
	MatchStorylines.clear_cache()


func after_all() -> void:
	StorylineConstraints.assert_on_breach = true
	StorylineConstraints.audit_enabled = false
	StorylineConstraints.clear()
	if season != null:
		season.close()
	MatchStorylines.clear_cache()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _dates(played: bool, limit: int = 3) -> Array:
	var sql := "SELECT DISTINCT kickoff FROM league_fixture WHERE "
	sql += "status = 'played' AND result_kind = ''" if played else "status <> 'played'"
	var out: Array = []
	for row in PLDatabase.rows(sql + " ORDER BY kickoff DESC LIMIT ?;", [limit]):
		out.append(str(row["kickoff"]))
	return out


func _reports(date: String) -> Array:
	var out: Array = []
	for fx in season.record.fixtures.on(date):
		if str((fx as Dictionary).get("status", "")) == "played":
			out.append(season.report(str((fx as Dictionary).get("id", ""))))
	return out


func test_the_registry_names_every_storyline_predicate() -> void:
	var counts := StorylineConstraints.registry_counts()
	assert_eq(int(counts.get("total", 0)), 12, "the registry lost a predicate")
	assert_eq(int(counts.get("checked", 0)), 12, "a storyline predicate is unchecked")
	assert_eq(StorylineConstraints.checked_ids().size(), 12, "the oracle forgot an id")
	var unique := {}
	for id in StorylineConstraints.checked_ids():
		unique[str(id)] = true
	assert_eq(unique.size(), 12, "the oracle repeats an id")


func test_the_oracle_reads_pre_post_headline_and_story_days() -> void:
	for date in _dates(false):
		for scope in ["pre", "post", "headline", "story"]:
			var report := StorylineConstraints.scan(str(scope), {"date": date})
			assert_true(bool(report.get("ok", false)),
				"%s scope failed on %s: %s" % [scope, date, str(report.get("breaches", []))])
	for date in _dates(true):
		var reports := _reports(str(date))
		for scope in ["pre", "post", "headline", "story"]:
			var report := StorylineConstraints.scan(str(scope), {"date": date,
				"reports": reports})
			assert_true(bool(report.get("ok", false)),
				"%s scope failed on played day %s: %s" % [
					scope, date, str(report.get("breaches", []))])
	StorylineConstraints.audit_enabled = true
	var day := _dates(true, 1)
	if not day.is_empty():
		var audited := StorylineConstraints.after_day(str(day[0]), _reports(str(day[0])))
		assert_true(bool(audited.get("ok", false)), "the audit hook flagged a clean day")
	StorylineConstraints.audit_enabled = false


func test_the_seeded_property_sweep_keeps_order_and_headline_bounds() -> void:
	var dates := _dates(true) + _dates(false)
	assert_true(dates.size() > 0, "the sweep found no fixture day")
	for date in dates:
		MatchStorylines.clear_cache()
		var first := MatchStorylines.day(str(date))
		MatchStorylines.clear_cache()
		var second := MatchStorylines.day(str(date))
		assert_eq(JSON.stringify(first), JSON.stringify(second),
			"the day read is not deterministic on %s" % date)
		var headlines: Array = first.get("headlines", [])
		assert_lte(headlines.size(), 3, "the headline strip grew past three on %s" % date)
		var seen := {}
		for entry in headlines:
			var id := str(((entry as Dictionary).get("fixture", {}) as Dictionary).get("id", ""))
			assert_false(seen.has(id), "a headline repeated a fixture on %s" % date)
			seen[id] = true
		for id in (first.get("entries", {}) as Dictionary).keys():
			var entry: Dictionary = (first.get("entries", {}) as Dictionary)[id]
			var order: Array = MatchStorylines.PRE_ORDER \
				if str(entry.get("phase", "")) == "pre" else MatchStorylines.POST_ORDER
			assert_eq(int(entry.get("rank", -1)), order.find(str(entry.get("tag", ""))),
				"a tag left its priority order on %s" % date)


func test_pre_season_friendlies_stay_out_of_storylines() -> void:
	var rows := PLDatabase.rows(
		"SELECT DISTINCT competition_id FROM league_fixture WHERE stage <> ?;",
		[CompetitionRules.TIE_STAGE])
	var friendly := ""
	for row in rows:
		if Friendlies.is_friendly(str(row.get("competition_id", ""))):
			friendly = str(row.get("competition_id", ""))
	if friendly == "":
		return
	var date_row := PLDatabase.row(
		"SELECT kickoff FROM league_fixture WHERE competition_id = ? ORDER BY kickoff LIMIT 1;",
		[friendly])
	var date := str(date_row.get("kickoff", ""))
	if date == "":
		return
	var day := MatchStorylines.day(date)
	assert_true((day.get("entries", {}) as Dictionary).is_empty(),
		"a friendly day emitted a storyline tag")
	assert_true((day.get("headlines", []) as Array).is_empty(),
		"a friendly day emitted a headline")
	assert_false(bool(day.get("has_suggestions", false)),
		"a friendly day offered a Suggest Watches pick")
	for fx in season.record.fixtures.on(date):
		var events: Array = []
		if str((fx as Dictionary).get("status", "")) == "played":
			events = season.report(str((fx as Dictionary)["id"])).get("events", [])
		var story := MatchStorylines.story(fx, events)
		assert_eq(str(story.get("text", "")), "", "a friendly emitted a story")
		assert_eq(str(story.get("tag", "")), "", "a friendly emitted a story tag")


func test_the_batched_pressure_matches_the_exit_law() -> void:
	var ids: Array = []
	for row in PLDatabase.rows("SELECT club_id FROM league_table ORDER BY points DESC LIMIT 6;"):
		ids.append(str(row["club_id"]))
	var batch := JobExitLaw.pressures(ids)
	for id in ids:
		assert_almost_eq(float(batch.get(id, 0.0)), JobExitLaw.pressure_of(str(id)), 0.0001,
			"the batched pressure disagrees with the law for %s" % id)


func _knockout_ctx(cid: String, rules: Dictionary) -> Dictionary:
	return {"tables": {}, "rules_by": {cid: rules}, "clubs": {}, "forms": {},
		"reps": {}, "pressure": {}}


func _knockout_fixture(cid: String, stage: String, leg: int) -> Dictionary:
	return {"id": "knockout-%s-%s-%d" % [cid, stage, leg], "competition_id": cid,
		"stage": stage, "status": "pending", "kickoff": "2026-09-01",
		"home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1",
		"home_name": "Home", "away_name": "Away", "leg": leg}


func test_knockout_legs_facts_and_hooks_follow_the_round_rules() -> void:
	var comps: Array = []
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY id;"):
		var parsed: Variant = row.get("rules", "{}")
		if parsed is String:
			parsed = JSON.parse_string(str(parsed))
		comps.append({"id": str(row.get("id", "")),
			"rules": parsed if parsed is Dictionary else {}})
	assert_true(comps.size() > 0, "the season has no competitions")
	var checked := 0
	for raw in comps:
		var comp: Dictionary = raw
		var cid := str(comp.get("id", ""))
		var rules: Dictionary = comp.get("rules", {})
		var rounds: Array = rules.get("rounds", [])
		for raw_rule in rounds:
			var rule: Dictionary = raw_rule
			var stage := str(rule.get("id", ""))
			if stage == "" or stage == CompetitionRules.LEAGUE_STAGE:
				continue
			var rule_legs := int(rule.get("legs", 1))
			if rule_legs <= 0:
				rule_legs = 1
			var legs_to_check: Array = [0, 1, 2] if rule_legs >= 2 else [0, 1]
			for raw_leg in legs_to_check:
				var leg := int(raw_leg)
				var fx := _knockout_fixture(cid, stage, leg)
				var ctx := _knockout_ctx(cid, rules)
				var story_signal := MatchStorylinesScore.pre(fx, ctx)
				var tag := str(story_signal.get("tag", ""))
				if tag != "FINAL" and tag != "SEMI-FINAL" and tag != "KNOCKOUT":
					continue
				var expected_legs := maxi(rule_legs, maxi(leg, 1))
				var facts: Dictionary = story_signal.get("facts", {})
				assert_eq(int(facts.get("leg", -1)), leg,
					"%s %s leg %d facts leg drifted" % [cid, stage, leg])
				assert_eq(int(facts.get("legs", -1)), expected_legs,
					"%s %s leg %d facts legs drifted" % [cid, stage, leg])
				var entry := {"tag": tag, "phase": "pre", "fixture": fx,
					"home_name": "Home", "away_name": "Away", "facts": facts}
				entry["hook"] = MatchStoryCopy.hook(entry)
				var breaches := StorylineChecks._knockout_facts(str(fx["id"]), tag, entry, ctx)
				assert_true(breaches.is_empty(),
					"%s %s leg %d failed the leg oracle: %s" % [
						cid, stage, leg, str(breaches)])
				if expected_legs >= 2:
					var bad := entry.duplicate(true)
					bad["hook"] = "Knockout tie · no second chances"
					var caught := StorylineChecks._knockout_facts(str(fx["id"]), tag, bad, ctx)
					assert_false(caught.is_empty(),
						"%s %s leg %d accepted single-match wording" % [cid, stage, leg])
				else:
					var bad_single := entry.duplicate(true)
					bad_single["hook"] = "First leg · return leg still to come"
					assert_false(StorylineChecks._knockout_facts(
						str(fx["id"]), tag, bad_single, ctx).is_empty(),
						"%s %s leg %d accepted multi-leg wording" % [cid, stage, leg])
				var bad_facts := entry.duplicate(true)
				(bad_facts["facts"] as Dictionary)["legs"] = expected_legs + 1
				assert_false(StorylineChecks._knockout_facts(
					str(fx["id"]), tag, bad_facts, ctx).is_empty(),
					"%s %s leg %d accepted wrong facts" % [cid, stage, leg])
				checked += 1
	assert_true(checked > 0, "the sweep checked no knockout fixture")
	var plain := {"tables": {}, "rules_by": {}, "clubs": {}, "forms": {},
		"reps": {}, "pressure": {}}
	var fallback_fx := _knockout_fixture("UCL", "Q3CH", 1)
	var fallback_entry := {"tag": "KNOCKOUT", "fixture": fallback_fx,
		"home_name": "Home", "away_name": "Away", "facts": {"leg": 1, "legs": 2},
		"hook": "First leg · return leg still to come"}
	assert_true(StorylineChecks._knockout_facts(
		"fallback", "KNOCKOUT", fallback_entry, plain).is_empty(),
		"the oracle fallback to shared competition rules failed")
	var no_rounds := {"tables": {}, "rules_by": {"UCL": {"kind": "continental"}},
		"clubs": {}, "forms": {}, "reps": {}, "pressure": {}}
	assert_true(StorylineChecks._knockout_facts(
		"fallback", "KNOCKOUT", fallback_entry, no_rounds).is_empty(),
		"the oracle fallback for rules without rounds failed")


func test_an_unknown_scope_fails_closed() -> void:
	var report := StorylineConstraints.scan("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")


func test_the_oracle_checks_tier_claims_against_real_club_rows() -> void:
	PLDatabase.execute("UPDATE player SET ovr = 80 WHERE club_id IN "
		+ "('ALB-ALBR11', 'ENG-ARS1', 'ENG-BUX1');")
	assert_true(StorylineChecks._claim_breaches("KNOCKOUT", {}).is_empty(),
		"a non-upset tag asked for a tier claim")
	var stub := {"home_club_id": "ALB-ALBR11", "away_club_id": "ENG-ARS1",
		"home_goals": 1, "away_goals": 0}
	assert_false(StorylineChecks._real_gap(stub, "GIANT-KILLING"),
		"the oracle imagined a giant-killing between tier-1 clubs")
	assert_false(StorylineChecks._claim_breaches("GIANT-KILLING", stub).is_empty(),
		"the oracle passed an equal-tier giant-killing claim")
	var cup := {"home_club_id": "ENG-BUX1", "away_club_id": "ENG-ARS1",
		"home_goals": 1, "away_goals": 0}
	assert_true(StorylineChecks._real_gap(cup, "GIANT-KILLING"),
		"the oracle missed a real tier-6 cup giant-killing claim")
	assert_true(StorylineChecks._claim_breaches("GIANT-KILLING", cup).is_empty(),
		"the oracle rejected a real tier-6 cup giant-killing claim")
	assert_true(StorylineChecks._real_gap(cup, "UPSET"),
		"the oracle missed a real tier-6 cup upset")
	var missing := {"home_club_id": "NO-SUCH-CLUB", "away_club_id": "ENG-ARS1",
		"home_goals": 1, "away_goals": 0}
	assert_false(StorylineChecks._real_gap(missing, "UPSET"),
		"the oracle trusted a missing club row")


func test_the_oracle_checks_strength_and_reputation_gap_facts() -> void:
	PLDatabase.execute("UPDATE player SET ovr = 80 WHERE club_id IN "
		+ "('ALB-ALBR11', 'ENG-ARS1', 'ENG-BUX1');")
	PLDatabase.execute("UPDATE player SET ovr = 60 WHERE club_id = 'ALB-ALBR11';")
	var stub := {"home_club_id": "ALB-ALBR11", "away_club_id": "ENG-ARS1",
		"home_name": "Home", "away_name": "Away", "home_goals": 1, "away_goals": 0}
	var strength_claim := {"underdog_id": "ALB-ALBR11", "underdog_name": "Home",
		"underdog_side": "home", "giant_id": "ENG-ARS1", "giant_name": "Away",
		"reason": "strength_gap", "gap_basis": "ovr", "gap": 20.0}
	assert_true(StorylineChecks._claim_breaches("GIANT-KILLING", stub,
		strength_claim).is_empty(), "the oracle rejected truthful strength-gap facts")
	var tier_claim := strength_claim.duplicate(true)
	tier_claim["reason"] = "tier_gap"
	tier_claim["gap_basis"] = "tier"
	tier_claim["underdog_tier"] = 2
	tier_claim["giant_tier"] = 1
	assert_false(StorylineChecks._claim_breaches("GIANT-KILLING", stub,
		tier_claim).is_empty(), "the oracle accepted a fabricated tier gap")
	var wrong_gap := strength_claim.duplicate(true)
	wrong_gap["gap"] = 19.5
	assert_false(StorylineChecks._claim_breaches("GIANT-KILLING", stub,
		wrong_gap).is_empty(), "the oracle accepted a wrong strength gap")
	var wrong_name := strength_claim.duplicate(true)
	wrong_name["underdog_name"] = "Someone Else"
	assert_false(StorylineChecks._claim_breaches("GIANT-KILLING", stub,
		wrong_name).is_empty(), "the oracle accepted a false underdog name")
	var wrong_side := strength_claim.duplicate(true)
	wrong_side["underdog_side"] = "away"
	assert_false(StorylineChecks._claim_breaches("GIANT-KILLING", stub,
		wrong_side).is_empty(), "the oracle accepted a false underdog side")
