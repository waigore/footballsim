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
	season = TestWorldCache.open("Storyline Constraints", "generated", "fixture_days", SEED)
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

	var upset := {"home_club_id": "ENG-ARS1", "away_club_id": "ENG-BUX1",
		"home_name": "Home", "away_name": "Away", "home_goals": 0, "away_goals": 1}
	var upset_facts := {"winner_id": "ENG-BUX1", "winner_name": "Away",
		"loser_id": "ENG-ARS1", "loser_name": "Home",
		"underdog_id": "ENG-BUX1", "underdog_name": "Away", "underdog_side": "away",
		"giant_id": "ENG-ARS1", "giant_name": "Home", "reason": "tier_gap",
		"gap": 5, "gap_basis": "tier", "underdog_tier": 6, "giant_tier": 1,
		"home_tier": 1, "away_tier": 6}
	assert_true(StorylineChecks._claim_breaches("UPSET", upset, upset_facts).is_empty(),
		"the oracle rejected truthful tier-gap upset facts")
	var giant_win := {"home_club_id": "ENG-ARS1", "away_club_id": "ENG-BUX1",
		"home_name": "Home", "away_name": "Away", "home_goals": 1, "away_goals": 0}
	assert_false(StorylineChecks._real_gap(giant_win, "UPSET"),
		"the oracle called a higher-division winner an upset")
	var strength_upset := {"home_club_id": "ENG-ARS1", "away_club_id": "ALB-ALBR11",
		"home_name": "Home", "away_name": "Away", "home_goals": 0, "away_goals": 1}
	assert_true(StorylineChecks._real_gap(strength_upset, "UPSET"),
		"the oracle missed a real squad-strength upset")
	PLDatabase.execute("DELETE FROM player WHERE club_id = 'ALB-ALBR11';")
	PLDatabase.execute("INSERT OR IGNORE INTO club_finance (club_id, reputation) "
		+ "VALUES ('ENG-ARS1', 80);")
	PLDatabase.execute("INSERT OR IGNORE INTO club_finance (club_id, reputation) "
		+ "VALUES ('ALB-ALBR11', 40);")
	PLDatabase.execute("UPDATE club_finance SET reputation = 80 WHERE club_id = 'ENG-ARS1';")
	PLDatabase.execute("UPDATE club_finance SET reputation = 40 WHERE club_id = 'ALB-ALBR11';")
	assert_true(StorylineChecks._real_gap(stub, "GIANT-KILLING"),
		"the oracle missed the reputation fallback giant-killing")
	assert_true(StorylineChecks._real_gap(strength_upset, "UPSET"),
		"the oracle missed the reputation fallback upset")
	var rep_facts := {"winner_id": "ALB-ALBR11", "winner_name": "Away",
		"loser_id": "ENG-ARS1", "loser_name": "Home",
		"underdog_id": "ALB-ALBR11", "underdog_name": "Away", "underdog_side": "away",
		"giant_id": "ENG-ARS1", "giant_name": "Home", "reason": "strength_gap",
		"gap": 40, "gap_basis": "reputation"}
	assert_true(StorylineChecks._claim_breaches("UPSET", strength_upset, rep_facts).is_empty(),
		"the oracle rejected truthful reputation upset facts")

func _mismatch_ctx() -> Dictionary:
	return {"clubs": {
		"T1": {"tier": 1, "strength": 80.0},
		"T6": {"tier": 6, "strength": 70.0},
		"A": {"tier": 2, "strength": 70.0},
		"B": {"tier": 2, "strength": 85.0},
		"C": {"tier": 2, "strength": 75.0},
		"R1": {"tier": 0, "strength": 0.0},
		"R2": {"tier": 0, "strength": 0.0},
		"R3": {"tier": 0, "strength": 0.0}}, "reps": {
		"R1": 80, "R2": 30, "R3": 70}}


func test_mismatch_pre_facts_cover_tier_strength_and_reputation() -> void:
	var ctx := _mismatch_ctx()
	var tier_fx := {"id": "m1", "home_club_id": "T6", "away_club_id": "T1",
		"home_name": "Alpha", "away_name": "Beta"}
	var tier := MatchStorylinesMismatch.pre(tier_fx, ctx)
	assert_eq(str(tier.get("reason", "")), "tier_gap", "the tier upset was missed")
	assert_eq(str(tier.get("underdog_id", "")), "T6", "the underdog club drifted")
	assert_eq(str(tier.get("giant_id", "")), "T1", "the giant club drifted")
	assert_eq(str(tier.get("underdog_side", "")), "home", "the underdog side drifted")
	assert_eq(str(tier.get("underdog_name", "")), "Alpha", "the underdog name drifted")
	assert_eq(str(tier.get("giant_name", "")), "Beta", "the giant name drifted")
	assert_eq(int(tier.get("gap", 0)), 5, "the tier gap drifted")
	assert_eq(int(tier.get("underdog_tier", 0)), 6, "the underdog tier drifted")
	assert_eq(int(tier.get("giant_tier", 0)), 1, "the giant tier drifted")
	var away_fx := {"id": "m2", "home_club_id": "T1", "away_club_id": "T6"}
	var away := MatchStorylinesMismatch.pre(away_fx, ctx)
	assert_eq(str(away.get("underdog_id", "")), "T6", "the away underdog drifted")
	assert_eq(str(away.get("underdog_side", "")), "away", "the away side drifted")
	assert_eq(str(away.get("underdog_name", "")), "T6",
		"the name fallback lost the club id")
	var strength := MatchStorylinesMismatch.pre(
		{"id": "m3", "home_club_id": "A", "away_club_id": "B"}, ctx)
	assert_eq(str(strength.get("reason", "")), "strength_gap", "an ovr gap was missed")
	assert_eq(str(strength.get("underdog_id", "")), "A", "the weaker side drifted")
	assert_eq(str(strength.get("gap_basis", "")), "ovr", "the ovr basis drifted")
	assert_almost_eq(float(strength.get("gap", 0.0)), 15.0, 0.001, "the ovr gap drifted")
	assert_true(MatchStorylinesMismatch.pre(
		{"id": "m4", "home_club_id": "A", "away_club_id": "C"}, ctx).is_empty(),
		"a narrow ovr gap produced upset facts")
	var rep_fx := {"id": "m5", "home_club_id": "R1", "away_club_id": "R2",
		"home_name": "Rich", "away_name": "Poor"}
	var rep := MatchStorylinesMismatch.pre(rep_fx, ctx)
	assert_eq(str(rep.get("gap_basis", "")), "reputation", "a reputation gap was missed")
	assert_eq(str(rep.get("underdog_id", "")), "R2", "the low-reputation host drifted")
	assert_almost_eq(float(rep.get("gap", 0.0)), 50.0, 0.001, "the reputation gap drifted")
	assert_true(MatchStorylinesMismatch.pre(
		{"id": "m6", "home_club_id": "R1", "away_club_id": "R3"}, ctx).is_empty(),
		"a small reputation gap produced upset facts")
	assert_true(MatchStorylinesMismatch.pre(
		{"id": "m7", "home_club_id": "X1", "away_club_id": "X2"}, ctx).is_empty(),
		"unknown clubs produced upset facts")


func test_mismatch_post_facts_cover_tier_strength_and_reputation() -> void:
	var ctx := _mismatch_ctx()
	assert_true(MatchStorylinesMismatch.post(
		{"home_club_id": "A", "away_club_id": "B", "home_goals": 1, "away_goals": 1},
		ctx, {}).is_empty(), "a draw produced upset facts")
	var tier_fx := {"id": "p1", "home_club_id": "T6", "away_club_id": "T1",
		"home_name": "Alpha", "away_name": "Beta", "home_goals": 2, "away_goals": 0}
	var tier := MatchStorylinesMismatch.post(tier_fx, ctx, {"tag": "UPSET"})
	assert_eq(str(tier.get("reason", "")), "tier_gap", "the tier upset was missed")
	assert_eq(str(tier.get("underdog_id", "")), "T6", "the winning underdog drifted")
	assert_eq(str(tier.get("underdog_side", "")), "home", "the winner side drifted")
	assert_eq(int(tier.get("underdog_tier", 0)), 6, "the underdog tier was not attached")
	assert_eq(int(tier.get("home_tier", 0)), 6, "the home tier drifted")
	assert_eq(int(tier.get("away_tier", 0)), 1, "the away tier drifted")
	assert_eq(str(tier.get("tag", "")), "UPSET", "the base facts were not kept")
	assert_true(MatchStorylinesMismatch.post(
		{"id": "p2", "home_club_id": "T1", "away_club_id": "T6",
		"home_goals": 1, "away_goals": 0}, ctx, {}).is_empty(),
		"a higher-tier winner produced upset facts")
	var strength := MatchStorylinesMismatch.post(
		{"id": "p3", "home_club_id": "A", "away_club_id": "B",
		"home_goals": 1, "away_goals": 0}, ctx, {})
	assert_eq(str(strength.get("reason", "")), "strength_gap", "the ovr upset was missed")
	assert_eq(str(strength.get("gap_basis", "")), "ovr", "the ovr basis drifted")
	assert_almost_eq(float(strength.get("gap", 0.0)), 15.0, 0.001, "the ovr gap drifted")
	assert_eq(str(strength.get("underdog_name", "")), "A",
		"the post name fallback lost the club id")
	assert_true(MatchStorylinesMismatch.post(
		{"id": "p4", "home_club_id": "A", "away_club_id": "C",
		"home_goals": 1, "away_goals": 0}, ctx, {}).is_empty(),
		"a narrow ovr win produced upset facts")
	var rep := MatchStorylinesMismatch.post(
		{"id": "p5", "home_club_id": "R2", "away_club_id": "R1",
		"home_goals": 2, "away_goals": 0}, ctx, {})
	assert_eq(str(rep.get("gap_basis", "")), "reputation", "a reputation upset was missed")
	assert_eq(str(rep.get("underdog_id", "")), "R2", "the reputation underdog drifted")
	assert_almost_eq(float(rep.get("gap", 0.0)), 50.0, 0.001, "the reputation gap drifted")
	assert_true(MatchStorylinesMismatch.post(
		{"id": "p6", "home_club_id": "R1", "away_club_id": "R3",
		"home_goals": 1, "away_goals": 0}, ctx, {}).is_empty(),
		"a small reputation win produced upset facts")


func test_headline_rank_orders_scores_ranks_and_fixture_ids() -> void:
	var high := {"headline_score": 9.0, "rank": 3, "fixture": {"id": "z"}}
	var low := {"headline_score": 4.0, "rank": 1, "fixture": {"id": "a"}}
	assert_true(MatchStorylinesRank.compare_entries(high, low), "the higher score should win")
	assert_false(MatchStorylinesRank.compare_entries(low, high), "the lower score should lose")
	assert_true(MatchStorylinesRank.compare_entries(
		{"headline_score": 9.0, "rank": 1, "fixture": {"id": "z"}}, high),
		"the lower rank should break a score tie")
	assert_true(MatchStorylinesRank.compare_entries(
		{"headline_score": 9.0, "rank": 3, "fixture": {"id": "a"}}, high),
		"the fixture id should break a full tie")
	assert_true(MatchStorylinesRank.compare_entries({"weight": 7.0}, {"weight": 2.0}),
		"weight should stand in for headline score")


func test_storyline_rank_bases_bonuses_and_prestige() -> void:
	assert_eq(MatchStorylinesRank.tag_base("", "pre", {}), 0.0, "an unknown pre tag scored")
	assert_eq(MatchStorylinesRank.tag_base("", "post", {}), 0.0, "an unknown post tag scored")
	assert_eq(MatchStorylinesRank.tag_base("DERBY", "other", {}), 0.0, "a stray phase scored")
	assert_eq(MatchStorylinesRank.tag_base("DERBY", "pre", {}), 70.0, "the pre derby base drifted")
	assert_eq(MatchStorylinesRank.tag_base("DERBY", "post", {}), 62.0, "the post derby base drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("TITLE RACE", "pre", {"gap": 2}),
		75.0, 0.001, "the title-race base drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("TITLE RACE", "pre", {"gap": 9}),
		73.5, 0.001, "the title-race gap cap drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("TOP-4 CLASH", "pre",
		{"home_pos": 2, "away_pos": 6}), 63.0, 0.001, "the top-four base drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("GIANT-KILLING", "pre",
		{"gap_basis": "tier", "gap": 3}), 78.0, 0.001, "the giant-killing bonus drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("STREAK", "pre", {"run": 9}),
		54.0, 0.001, "the pre streak bonus drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("HOT SEAT", "pre", {"pressure": 1.5}),
		54.0, 0.001, "the hot-seat bonus drifted")
	assert_eq(MatchStorylinesRank.tag_base("SHOOTOUT", "post", {}), 100.0,
		"the shootout base drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("UPSET", "post",
		{"gap_basis": "tier", "gap": 3}), 90.0, 0.001, "the upset bonus drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("LATE WINNER", "post", {"minute": 95}),
		80.0, 0.001, "the late-winner bonus drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("HAT-TRICK", "post", {"goals": 5}),
		70.0, 0.001, "the hat-trick bonus drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("STREAK", "post", {"run": 10}),
		54.0, 0.001, "the post streak bonus drifted")
	assert_almost_eq(MatchStorylinesRank.tag_base("STREAK SNAPPED", "post", {"run": 8}),
		59.2, 0.001, "the snapped streak bonus drifted")
	assert_almost_eq(MatchStorylinesRank.gap_bonus({"gap_basis": "tier", "gap": 3}),
		6.0, 0.001, "the tier gap bonus drifted")
	assert_almost_eq(MatchStorylinesRank.gap_bonus({"gap_basis": "ovr", "gap": 19}),
		4.0, 0.001, "the ovr gap bonus drifted")
	assert_almost_eq(MatchStorylinesRank.gap_bonus({"gap_basis": "reputation", "gap": 45}),
		4.0, 0.001, "the reputation gap bonus drifted")
	assert_eq(MatchStorylinesRank.gap_bonus({"gap_basis": "none"}), 0.0,
		"an unknown gap basis scored")


func test_storyline_rank_stage_stature_prestige_and_score() -> void:
	assert_eq(MatchStorylinesRank.competition_prestige("", {}), 0.0,
		"an empty competition scored prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("X",
		{"rules_by": {"X": {"prestige": 7.5}}}), 7.5, "the prestige override drifted")
	var continental := {"rules_by": {
		"UCL": {"kind": "continental"}, "UEL": {"kind": "continental"},
		"UECL": {"kind": "continental"}, "ZED": {"kind": "continental"},
		"C1": {}}}
	assert_eq(MatchStorylinesRank.competition_prestige("UCL", continental), 30.0,
		"the UCL prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("UEL", continental), 22.0,
		"the UEL prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("UECL", continental), 14.0,
		"the UECL prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("ZED", continental), 18.0,
		"the continental fallback prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("C1", continental), 22.0,
		"the shared rules fallback prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("SC",
		{"rules_by": {"SC": {"kind": "supercup"}}}), 20.0, "the supercup prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("CUP",
		{"rules_by": {"CUP": {"kind": "cup"}}}), 18.0, "the cup prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("EFLC",
		{"rules_by": {"EFLC": {"kind": "cup"}}}), 14.0,
		"the secondary cup prestige drifted")
	assert_eq(MatchStorylinesRank.competition_prestige("CUP2",
		{"rules_by": {"CUP2": {"kind": "cup", "cup_tier": "secondary"}}}), 14.0,
		"the cup tier prestige drifted")
	assert_eq(MatchStorylinesRank.stage_bonus("F"), 20.0, "the final stage bonus drifted")
	assert_eq(MatchStorylinesRank.stage_bonus("F3"), 2.0, "the F3 stage bonus drifted")
	assert_eq(MatchStorylinesRank.stage_bonus("POCH"), 2.0, "the play-off bonus drifted")
	assert_eq(MatchStorylinesRank.stage_bonus("Q3CH"), 1.0, "the Q3 stage bonus drifted")
	assert_eq(MatchStorylinesRank.stage_bonus("Q2CH"), 0.5, "the Q2 stage bonus drifted")
	assert_eq(MatchStorylinesRank.stage_bonus("F2"), 0.5, "the F2 stage bonus drifted")
	assert_eq(MatchStorylinesRank.stage_bonus("XX"), 0.0, "an unknown stage scored")
	assert_eq(MatchStorylinesRank.club_stature_bonus({}, {}), 0.0,
		"an empty fixture gained a stature bonus")
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(
		{"home_club_id": "A", "away_club_id": "B"},
		{"clubs": {"A": {"strength": 60.0}, "B": {"strength": 80.0}}}),
		12.0 * 15.0 / 35.0, 0.001, "the strength stature bonus drifted")
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(
		{"home_club_id": "A", "away_club_id": "B"},
		{"clubs": {}, "reps": {"A": 60, "B": 80}}),
		12.0 * 70.0 / 100.0, 0.001, "the reputation stature bonus drifted")
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(
		{"competition_id": "UCL", "home_club_id": "A", "away_club_id": "B"},
		{"clubs": {"A": {"strength": 60.0}, "B": {"strength": 80.0}},
			"uefa": {"A": 20.0, "B": 50.0}}),
		12.0 * 15.0 / 35.0 + 4.0, 0.001, "the UEFA stature lift drifted")
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(
		{"competition_id": "LIB", "home_club_id": "A", "away_club_id": "B"},
		{"clubs": {"A": {"strength": 60.0}, "B": {"strength": 80.0}},
			"conmebol": {"A": 40.0, "B": 60.0}}),
		12.0 * 15.0 / 35.0 + 2.0, 0.001, "the CONMEBOL stature lift drifted")
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(
		{"competition_id": "ACLE", "home_club_id": "A", "away_club_id": "B"},
		{"clubs": {"A": {"strength": 60.0}, "B": {"strength": 80.0}},
			"afc": {"A": 20.0, "B": 40.0}}),
		12.0 * 15.0 / 35.0 + 1.2, 0.001, "the AFC stature lift drifted")
	assert_almost_eq(MatchStorylinesRank.score(
		{"competition_id": "", "stage": "R16", "home_club_id": "A", "away_club_id": "B"},
		{"tag": "DERBY"}, {"clubs": {}}, "pre"), 77.0, 0.001,
		"the combined headline score drifted")


func test_story_copy_renders_giant_killing_streak_and_shootout_hooks() -> void:
	var tier_entry := {"tag": "GIANT-KILLING", "home_name": "Home", "away_name": "Away",
		"facts": {"underdog_name": "Dog", "giant_name": "Giant", "reason": "tier_gap",
			"underdog_tier": 6, "giant_tier": 1}}
	assert_eq(MatchStoryCopy.hook(tier_entry), "Tier-6 Dog host Tier-1 Giant",
		"the tier giant-killing hook drifted")
	var strength_entry := tier_entry.duplicate(true)
	(strength_entry["facts"] as Dictionary)["reason"] = "strength_gap"
	assert_eq(MatchStoryCopy.hook(strength_entry), "Dog host heavy favourites Giant",
		"the strength giant-killing hook drifted")
	var fallback_entry := {"tag": "GIANT-KILLING", "facts": {"home_tier": 4, "away_tier": 1}}
	assert_eq(MatchStoryCopy.hook(fallback_entry),
		"Tier-4 hosts take on tier-1 opposition", "the fallback giant-killing hook drifted")
	var streak_entry := {"tag": "STREAK", "home_name": "Home",
		"facts": {"run_club_name": "Club", "run": 6, "streak_kind": "winning"}}
	assert_eq(MatchStoryCopy.hook(streak_entry), "Club on a 6-match winning run",
		"the typed streak hook drifted")
	assert_eq(MatchStoryCopy.hook({"tag": "STREAK", "home_name": "Home", "facts": {"run": 5}}),
		"Home on a 5-match unbeaten run", "the unbeaten streak hook drifted")
	assert_eq(MatchStoryCopy.hook({"tag": "SHOOTOUT", "facts": {
		"pens_home": 4, "pens_away": 3, "score_text": "2–2"}}),
		"Penalties settle it 4–3 after 2–2", "the shootout hook drifted")
	assert_eq(MatchStoryCopy.hook({"tag": "SHOOTOUT", "facts": {"score_text": "2–2"}}),
		"Penalties settle it after 2–2", "the shootout fallback hook drifted")


func test_grounded_story_cues_hooks_and_briefings_cover_legacy_and_thresholds() -> void:
	var tier := {"tag": "GIANT-KILLING", "fixture": {"id": "fx-tier"},
		"home_name": "Wrexham", "away_name": "Arsenal",
		"facts": {"underdog_name": "Wrexham", "giant_name": "Arsenal",
			"underdog_side": "home", "reason": "tier_gap", "gap": 2,
			"gap_basis": "tier", "underdog_tier": 3, "giant_tier": 1}}
	assert_eq(MatchStoryCopy.hook(tier), "Tier-3 Wrexham host Tier-1 Arsenal",
		"the tier giant-killing host hook drifted")
	assert_eq(MatchStoryCopy.row_cue(tier), "Wrexham · Tier 3 vs Tier 1",
		"the tier giant-killing cue drifted")
	assert_eq(MatchStoryCopy.row_cue(tier, true), "Wrexham · T3vT1",
		"the compact tier cue drifted")
	assert_eq(MatchStoryCopy.briefing_giant_killing(tier["facts"], "Racecourse Ground",
		"FA Cup", "They trail 2–0."),
		"Tier-3 Wrexham host Tier-1 Arsenal at Racecourse Ground — Arsenal sit 2 divisions higher. They trail 2–0.",
		"the tier giant-killing briefing drifted")
	var away := tier.duplicate(true)
	away["fixture"] = {"id": "fx-away", "home_goals": 1, "away_goals": 0}
	away["home_name"] = "Arsenal"
	away["away_name"] = "Wrexham"
	var away_facts: Dictionary = away["facts"]
	away_facts["underdog_name"] = "Wrexham"
	away_facts["giant_name"] = "Arsenal"
	away_facts["underdog_side"] = "away"
	away_facts["underdog_tier"] = 2
	away_facts["giant_tier"] = 1
	away_facts["gap"] = 1
	assert_eq(MatchStoryCopy.hook(away), "Tier-2 Wrexham visit Tier-1 Arsenal",
		"the away giant-killing hook drifted")
	assert_eq(MatchStoryCopy.briefing_giant_killing(away_facts, "", "FA Cup", ""),
		"Tier-2 Wrexham visit Tier-1 Arsenal — Arsenal sit one division higher.",
		"the single-tier briefing drifted")
	var legacy := {"tag": "GIANT-KILLING", "home_name": "Home", "away_name": "Away",
		"facts": {"home_tier": 4, "away_tier": 1}}
	assert_eq(MatchStoryCopy.hook(legacy), "Tier-4 Home host Tier-1 Away",
		"a legacy giant-killing did not derive its underdog")
	assert_eq(MatchStoryCopy.row_cue(legacy), "Home · Tier 4 vs Tier 1",
		"a legacy giant-killing lost its cue")
	var missing := tier.duplicate(true)
	var missing_facts: Dictionary = missing["facts"]
	missing_facts["underdog_tier"] = 0
	missing_facts["facts"] = {}
	assert_false(MatchStoryCopy.row_cue(missing).contains("Tier 0"),
		"a missing tier leaked division wording")
	assert_true(MatchStoryCopy.hook(missing) != "", "a missing tier dropped the hook")
	var missing_upset := {"tag": "UPSET", "fixture": {"id": "fx-missing",
		"home_goals": 0, "away_goals": 1}, "home_name": "Arsenal", "away_name": "Wrexham",
		"facts": {"underdog_name": "Wrexham", "giant_name": "Arsenal",
			"underdog_side": "away", "reason": "tier_gap", "underdog_tier": 0,
			"giant_tier": 1}}
	assert_eq(MatchStoryCopy.hook(missing_upset), "Underdogs Wrexham stun Arsenal",
		"a missing-tier upset hook broke its grammar")
	var halved := tier.duplicate(true)
	var half_facts: Dictionary = halved["facts"]
	half_facts["reason"] = "strength_gap"
	half_facts["gap_basis"] = "ovr"
	half_facts["gap"] = 14.0
	halved["fixture"] = {"id": "fx-major", "home_goals": 1, "away_goals": 0}
	assert_eq(MatchStoryCopy.hook(halved), "Wrexham host heavy favourites Arsenal",
		"the strength giant-killing hook drifted")
	assert_eq(MatchStoryCopy.row_cue(halved), "Wrexham · major underdog",
		"the major underdog cue drifted")
	assert_eq(MatchStoryCopy.briefing_giant_killing(half_facts, "Racecourse Ground",
		"FA Cup", ""),
		"Wrexham host heavy favourites Arsenal at Racecourse Ground — a major step up in squad strength.",
		"the major strength briefing drifted")
	var minor := halved.duplicate(true)
	var minor_facts: Dictionary = minor["facts"]
	minor_facts["gap"] = 13.9
	assert_eq(MatchStoryCopy.row_cue(minor), "Wrexham · big underdog",
		"the minor underdog cue drifted")
	assert_eq(MatchStoryCopy.briefing_giant_killing(minor_facts, "", "FA Cup", ""),
		"Wrexham host favourites Arsenal — a clear step up in squad strength.",
		"the minor strength briefing drifted")
	var major_upset := {"tag": "UPSET", "fixture": {"id": "fx-major",
		"home_goals": 1, "away_goals": 0}, "home_name": "Wrexham", "away_name": "Arsenal",
		"facts": {"winner_name": "Wrexham", "loser_name": "Arsenal", "score_text": "1–0",
			"underdog_name": "Wrexham", "giant_name": "Arsenal", "underdog_side": "home",
			"reason": "strength_gap", "gap": 14.0, "gap_basis": "ovr"}}
	assert_eq(MatchStoryCopy.story(major_upset),
		"Underdogs Wrexham stunned favourites Arsenal 1–0."
			if posmod(MatchStoryCopy.stable_seed("fx-major"), 3) % 2 == 1
			else "Heavy underdogs Wrexham pulled off an upset, beating Arsenal 1–0.",
		"the major strength story drifted")
	var upset := {"tag": "UPSET", "fixture": {"id": "fx-upset",
		"home_goals": 0, "away_goals": 1}, "home_name": "Arsenal", "away_name": "Bux",
		"facts": {"winner_name": "Bux", "loser_name": "Arsenal", "score_text": "0–1",
			"underdog_name": "Bux", "giant_name": "Arsenal", "underdog_side": "away",
			"reason": "tier_gap", "gap": 5, "gap_basis": "tier",
			"underdog_tier": 6, "giant_tier": 1}}
	assert_eq(MatchStoryCopy.hook(upset), "Tier-6 Bux stun Tier-1 Arsenal",
		"the away upset hook drifted")
	assert_eq(MatchStoryCopy.row_cue(upset), "Bux · Tier 6 beat Tier 1",
		"the upset tier cue drifted")
	assert_eq(MatchStoryCopy.row_cue(upset, true), "Bux · T6 beat T1",
		"the compact upset cue drifted")
	var upset_story := MatchStoryCopy.story(upset)
	assert_true(upset_story.contains("Tier-6 Bux") and upset_story.contains("Tier-1 Arsenal"),
		"the upset story lost its tiers: %s" % upset_story)
	var old_upset := {"tag": "UPSET", "fixture": {"id": "fx-old", "home_name": "Home",
		"away_name": "Away", "home_goals": 2, "away_goals": 1},
		"facts": {"winner_name": "Home", "loser_name": "Away", "score_text": "2–1"}}
	assert_eq(MatchStoryCopy.hook(old_upset), "Home stun Away",
		"the legacy upset hook drifted")
	assert_eq(MatchStoryCopy.row_cue(old_upset), "Home stunned Away",
		"the legacy upset cue drifted")
	assert_eq(MatchStoryCopy.row_cue(old_upset, true), "Home · upset",
		"the compact legacy upset cue drifted")
	assert_eq(MatchStoryCopy.story(old_upset), "Home upset Away 2–1.",
		"the legacy upset story drifted")


func test_oracle_bounds_catch_order_repeats_and_missing_entries() -> void:
	var first := {"fixture": {"id": "fx1"}, "headline_score": 5.0, "rank": 1}
	var second := {"fixture": {"id": "fx2"}, "headline_score": 4.0, "rank": 2}
	assert_false(StorylineChecks._bounds([first], [], "day", {}).is_empty(),
		"a non-qualifying headline passed")
	assert_false(StorylineChecks._bounds([], ["fx1"], "day", {}).is_empty(),
		"an empty headline list passed with qualifying fixtures")
	assert_false(StorylineChecks._bounds([first, first], ["fx1"], "day", {}).is_empty(),
		"a repeated headline passed")
	assert_false(StorylineChecks._bounds([second, first], ["fx1", "fx2"], "day",
		{"fx1": first, "fx2": second}).is_empty(), "an unordered headline list passed")
	assert_false(StorylineChecks._bounds([first], ["fx1", "fx2"], "day",
		{"fx1": first}).is_empty(), "a qualifying fixture with no scored entry passed")
	var ordered := StorylineChecks._bounds([first, second], ["fx1", "fx2"], "day",
		{"fx1": first, "fx2": second})
	assert_true(ordered.is_empty(), "a valid headline list failed: %s" % str(ordered))


func test_oracle_specific_checks_cover_post_tags_and_upset_claims() -> void:
	assert_false(StorylineChecks._specific("UPSET", "UPSET", {}, {}, {}).is_empty(),
		"an upset claim without clubs passed")
	var fx := {"id": "spec", "home_club_id": "ENG-BUX1", "away_club_id": "ENG-ARS1",
		"home_goals": 1, "away_goals": 0}
	for tag in ["LATE WINNER", "10-MAN WIN", "HAT-TRICK", "COMEBACK"]:
		assert_false(StorylineChecks._specific(tag, tag, fx, {}, {}).is_empty(),
			"%s specific claim passed" % tag)
	var derby := StorylineChecks._specific("DERBY", "DERBY",
		{"id": "d", "home_club_id": "ENG-ARS1", "away_club_id": "ENG-BUX1"}, {"e": {}}, {})
	assert_true(derby.size() >= 2, "the derby specific checks lost a breach")


func test_stature_load_uses_continental_coefficients_and_rankings() -> void:
	PLDatabase.execute("UPDATE player SET ovr = 80 WHERE club_id = 'ENG-ARS1';")
	assert_true((MatchStorylinesStature.load([], false, []).get("strength", {}) as Dictionary)
		.is_empty(), "an empty club list loaded strength")
	var uefa_row := PLDatabase.row(
		"SELECT club_id FROM uefa_club_prior WHERE season_index BETWEEN -4 AND -1 "
		+ "ORDER BY coefficient DESC LIMIT 1;")
	var uefa_club := str(uefa_row.get("club_id", ""))
	var top_row := PLDatabase.row(
		"SELECT club_id FROM conmebol_club_ranking ORDER BY score DESC LIMIT 1;")
	var low_row := PLDatabase.row(
		"SELECT club_id FROM conmebol_club_ranking ORDER BY score ASC LIMIT 1;")
	var afc_row := PLDatabase.row(
		"SELECT club_id FROM afc_club_order ORDER BY slot ASC LIMIT 1;")
	var conmebol_top := str(top_row.get("club_id", ""))
	var conmebol_low := str(low_row.get("club_id", ""))
	var afc_club := str(afc_row.get("club_id", ""))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO uefa_club_coefficient "
		+ "(season_index, club_id, association, total) VALUES (0, ?, '', 12.5);", [uefa_club])
	var rules_by := {"UCL": {"kind": "continental"}, "LIB": {"kind": "continental"},
		"ACLE": {"kind": "continental"}}
	var clubs := ["ENG-ARS1", uefa_club, conmebol_top, conmebol_low, afc_club, "ZZ-NONE"]
	var stature := MatchStorylinesContext._stature(clubs, ["UCL", "LIB", "ACLE"], rules_by)
	PLDatabase.execute("DELETE FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "AND club_id = ?;", [uefa_club])
	var strengths: Dictionary = stature.get("strength", {})
	assert_true(float(strengths.get("ENG-ARS1", 0.0)) > 0.0,
		"the strength table lost the club")
	var uefa: Dictionary = stature.get("uefa", {})
	assert_true(float(uefa.get(uefa_club, 0.0)) >= 12.5,
		"the UEFA coefficients lost the current season")
	var conmebol: Dictionary = stature.get("conmebol", {})
	assert_almost_eq(float(conmebol.get(conmebol_top, 0.0)), 100.0, 0.001,
		"the CONMEBOL ranking top club drifted")
	assert_almost_eq(float(conmebol.get(conmebol_low, 0.0)), 0.0, 0.001,
		"the CONMEBOL ranking bottom club drifted")
	assert_eq(float(conmebol.get("ZZ-NONE", -1.0)), 0.0, "an unranked CONMEBOL club scored")
	var afc: Dictionary = stature.get("afc", {})
	assert_true(float(afc.get(afc_club, 0.0)) > 0.0, "the AFC order lost its top club")
	assert_eq(float(afc.get("ZZ-NONE", -1.0)), 0.0, "an unlisted AFC club scored")
	var fallback: Dictionary = MatchStorylinesContext._stature(["ENG-ARS1"], ["UCL"], {})
	assert_true((fallback.get("uefa", {}) as Dictionary).has("ENG-ARS1"),
		"the shared competition rules fallback lost UEFA")


func test_storyline_claims_cover_pre_post_and_fact_fallbacks() -> void:
	var pre_rep := StorylineClaims._pre_claim("H", "A", 0, 0, 0.0, 0.0, 30, 80)
	assert_eq(str(pre_rep.get("gap_basis", "")), "reputation", "a pre rep gap was missed")
	assert_eq(str(pre_rep.get("underdog_id", "")), "H", "the pre rep underdog drifted")
	assert_almost_eq(float(pre_rep.get("gap", 0.0)), 50.0, 0.001, "the pre rep gap drifted")
	assert_true(StorylineClaims._pre_claim("H", "A", 0, 0, 0.0, 0.0, 80, 70).is_empty(),
		"a narrow pre reputation gap qualified")
	assert_true(StorylineClaims._pre_claim("H", "A", 2, 2, 70.0, 75.0, 0, 0).is_empty(),
		"a narrow pre strength gap qualified")
	var post_rep := StorylineClaims._post_claim(
		{"home_goals": 1, "away_goals": 0}, "H", "A", 0, 0, 0.0, 0.0, 30, 80)
	assert_eq(str(post_rep.get("gap_basis", "")), "reputation", "a post rep gap was missed")
	assert_eq(str(post_rep.get("underdog_id", "")), "H", "the post rep underdog drifted")
	assert_almost_eq(float(post_rep.get("gap", 0.0)), 50.0, 0.001, "the post rep gap drifted")
	assert_true(StorylineClaims._post_claim(
		{"home_goals": 1, "away_goals": 1}, "H", "A", 1, 2, 70.0, 80.0, 0, 0).is_empty(),
		"a draw qualified for a post claim")
	assert_true(StorylineClaims._post_claim(
		{"home_goals": 1, "away_goals": 0}, "H", "A", 1, 2, 70.0, 80.0, 0, 0).is_empty(),
		"a higher-tier winner qualified for an upset claim")
	assert_true(StorylineClaims._post_claim(
		{"home_goals": 1, "away_goals": 0}, "H", "A", 2, 2, 70.0, 75.0, 0, 0).is_empty(),
		"a narrow post strength gap qualified")
	var post_strength := StorylineClaims._post_claim(
		{"home_goals": 1, "away_goals": 0}, "H", "A", 2, 2, 70.0, 80.0, 0, 0)
	assert_eq(str(post_strength.get("gap_basis", "")), "ovr", "a post ovr gap was missed")
	assert_true(StorylineClaims.claim({}, "UPSET").is_empty(), "a clubless fixture made a claim")


func test_storyline_claim_facts_reject_missing_wrong_and_unnamed_fields() -> void:
	PLDatabase.execute("UPDATE player SET ovr = 80 WHERE club_id IN "
		+ "('ENG-BUX1', 'ENG-ARS1');")
	var cup := {"id": "cup-1", "home_club_id": "ENG-BUX1", "away_club_id": "ENG-ARS1",
		"home_name": "Home", "away_name": "Away", "home_goals": 1, "away_goals": 0}
	assert_true(StorylineClaims.breaches("KNOCKOUT", cup).is_empty(),
		"a non-upset tag asked for upset breaches")
	assert_false(StorylineClaims.breaches("GIANT-KILLING", cup,
		{"underdog_id": "ENG-BUX1"}).is_empty(), "missing upset facts passed")
	assert_false(StorylineClaims.breaches("GIANT-KILLING", cup,
		{"underdog_id": ""}).is_empty(), "empty upset facts passed")
	var good := {"underdog_id": "ENG-BUX1", "underdog_name": "Home", "underdog_side": "home",
		"giant_id": "ENG-ARS1", "giant_name": "Away", "reason": "tier_gap",
		"gap": 5, "gap_basis": "tier", "underdog_tier": 6, "giant_tier": 1,
		"home_tier": 6, "away_tier": 1}
	assert_true(StorylineClaims.breaches("GIANT-KILLING", cup, good).is_empty(),
		"truthful tier facts failed")
	var wrong_ids := good.duplicate(true)
	wrong_ids["giant_id"] = "ALB-ALBR11"
	assert_false(StorylineClaims.breaches("GIANT-KILLING", cup, wrong_ids).is_empty(),
		"a wrong giant id passed")
	var wrong_basis := good.duplicate(true)
	wrong_basis["gap_basis"] = "ovr"
	assert_false(StorylineClaims.breaches("GIANT-KILLING", cup, wrong_basis).is_empty(),
		"a wrong gap basis passed")
	var wrong_tiers := good.duplicate(true)
	wrong_tiers["underdog_tier"] = 2
	assert_false(StorylineClaims.breaches("GIANT-KILLING", cup, wrong_tiers).is_empty(),
		"a wrong underdog tier passed")
	var wrong_home := good.duplicate(true)
	wrong_home["home_tier"] = 1
	wrong_home["away_tier"] = 6
	assert_false(StorylineClaims.breaches("GIANT-KILLING", cup, wrong_home).is_empty(),
		"a wrong home tier passed")
	var named := {"id": "cup-2", "home_club_id": "ENG-BUX1", "away_club_id": "ENG-ARS1",
		"home_goals": 1, "away_goals": 0}
	var fallback := good.duplicate(true)
	fallback["underdog_name"] = "ENG-BUX1"
	fallback["giant_name"] = "ENG-ARS1"
	assert_true(StorylineClaims.breaches("GIANT-KILLING", named, fallback).is_empty(),
		"the club-name fallback failed")
	var wrong_name := fallback.duplicate(true)
	wrong_name["giant_name"] = "Other"
	assert_false(StorylineClaims.breaches("GIANT-KILLING", named, wrong_name).is_empty(),
		"an unnamed fixture accepted a wrong club name")


func test_predicate_fallbacks_use_reputation_when_strength_is_absent() -> void:
	var gap_ctx := {"clubs": {"H": {"tier": 0, "strength": 0.0},
		"A": {"tier": 0, "strength": 0.0}}, "reps": {"H": 30, "A": 80}}
	var fx := {"competition_id": "ENG-PL", "stage": "", "status": "pending",
		"home_club_id": "H", "away_club_id": "A"}
	assert_true(StorylinePredicates.pre_mismatch(fx, gap_ctx),
		"the pre mismatch ignored a reputation gap")
	var played := {"competition_id": "ENG-PL", "stage": "", "status": "played",
		"result_kind": "", "home_club_id": "H", "away_club_id": "A",
		"home_goals": 1, "away_goals": 0, "kickoff": "2026-09-01"}
	assert_eq(StorylinePredicates.raw_post(played, [], gap_ctx), "UPSET",
		"the post predicate ignored a reputation gap")
	var close_ctx := {"clubs": {"H": {"tier": 0, "strength": 0.0},
		"A": {"tier": 0, "strength": 0.0}}, "reps": {"H": 80, "A": 70}}
	assert_false(StorylinePredicates.pre_mismatch(fx, close_ctx),
		"a narrow reputation gap triggered a mismatch")
	assert_eq(StorylinePredicates.raw_post(played, [], close_ctx), "",
		"a narrow reputation gap triggered a post upset")
