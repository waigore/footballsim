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


func test_an_unknown_scope_fails_closed() -> void:
	var report := StorylineConstraints.scan("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")


func test_the_oracle_checks_tier_claims_against_real_club_rows() -> void:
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
