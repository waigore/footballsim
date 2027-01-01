extends GdToolsTest


const SEED := 2321
const JAPAN := ["J1L", "J2L"]
const PLANT := "elig_jleague_bench_cap"
const NATIONS := ["Japan", "Thailand", "Qatar", "Vietnam", "Brazil", "Australia", "England"]
const PRISTINE := "_japan_market_pristine.sqlite"

var SAVE_DIR := TestScratch.dir("saves_test_japan_market")
var CACHE_DIR := TestScratch.dir("cache_test_japan_market")
var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestWorldCache.open("_jpn_market", "generated", "", SEED, JAPAN)
	assert_not_null(built, "the Japanese pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	pristine_ready = true


func after_all() -> void:
	pristine_ready = false
	MarketConstraints.assert_on_breach = true
	for item in opened:
		item.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func test_the_caps_follow_the_jleague_law() -> void:
	assert_eq(MarketJapan.cap("J1L"), 5, "J1 does not cap five foreigners")
	assert_eq(MarketJapan.cap("J2L"), 4, "J2 does not cap four foreigners")
	for cup in MarketJapan.CUPS:
		assert_eq(MarketJapan.cap(str(cup)), -1, "%s carries a matchday cap" % cup)
	for code in MarketJapan.PARTNERS:
		assert_false(MarketJapan.is_foreign(str(code)), "%s counts as foreign" % code)
		assert_true(MarketJapan.is_partner(str(code)), "%s is not a Partner Nation" % code)
	assert_false(MarketJapan.is_foreign("Qatar"), "Qatar counts as foreign by name")
	assert_false(MarketJapan.is_foreign("Japan"), "a Japanese player counts as foreign")
	assert_true(MarketJapan.is_foreign("Brazil"), "a Brazilian is not foreign in Japan")
	assert_false(MarketJapan.is_partner("Brazil"), "Brazil reads as a Partner Nation")
	assert_eq(MarketJapan.allowed("J1L", 0), 7, "the seven-player floor does not lift the cap")
	assert_eq(MarketJapan.allowed("J2L", 11), 4, "a full home squad does not keep the J2 cap")
	assert_eq(MarketJapan.allowed("EMPC", 0), -1, "the Emperor's Cup reads a cap")
	assert_eq(MarketJapan.law_breaches(), [], "the J.League law drifted from the data")
	assert_in(MarketJapan.ID, ConstraintListing.ids(), "C-ELIG-21 is not in the listing oracle")
	var partners := ["Japan", "Thailand", "Qatar", "Vietnam", "Japan", "Japan"]
	assert_eq(MarketJapan.sheet_breaches(_sheet("J1L", 18, 5, partners)), [],
		"five foreigners and six exempt players broke J1")
	assert_eq(MarketJapan.sheet_breaches(_sheet("J2L", 18, 5, partners)).size(), 1,
		"five foreigners passed the J2 cap")
	assert_eq(MarketJapan.sheet_breaches(_sheet("J1L", 0, 7, [])), [],
		"a club short of home players lost the seven-player floor")
	assert_eq(MarketJapan.sheet_breaches(_sheet("EMPC", 18, 11, [])), [],
		"an Emperor's Cup sheet was capped")


func test_seeded_matchday_sheets_never_pass_the_cap() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for trial in range(200):
		var competition_id := str(JAPAN[trial % 2])
		var pool := _pool(rng)
		var home := pool.size() - MarketJapan.foreign_count(pool)
		var limit := MarketJapan.allowed(competition_id, home)
		var kept := LineupSheetCap.limited(pool, competition_id, MarketJapan.ASSOCIATION)
		for raw in pool:
			var player: Dictionary = raw
			if not MarketJapan.is_foreign(str(player["nationality"])):
				assert_true(kept.has(player), "trial %d dropped a home or partner player" % trial)
		kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["ovr"]) > int(b["ovr"]))
		var xi := kept.slice(0, 11)
		var bench := pool.filter(func(row: Dictionary) -> bool: return not xi.has(row))
		var named: Array = MatchBenchSheet.named_bench("club", {"starters": xi, "bench": bench},
			{"named": 9, "matchday_non_eu_cap": MarketJapan.cap(competition_id),
				"matchday_non_eu": {"club": _foreign_ids(pool)}})["named"]
		assert_true(MarketJapan.foreign_count(xi + named) <= limit,
			"trial %d named %d foreigners in %s against %d" % [trial,
				MarketJapan.foreign_count(xi + named), competition_id, limit])
		assert_eq(LineupSheetCap.limited(pool, "EMPC", MarketJapan.ASSOCIATION).size(),
			pool.size(), "trial %d capped an Emperor's Cup sheet" % trial)


func test_a_japanese_season_plays_clean_and_a_plant_is_caught() -> void:
	var season := TestSeasonMint.restore(SAVE_DIR, "_jpn_market", PRISTINE)
	assert_not_null(season, "the Japanese save was not created")
	opened.append(season)
	var guard := 0
	while _played() < 20 and guard < 60:
		season.advance()
		guard += 1
	assert_true(_played() >= 20, "the Japanese leagues did not play")
	for breach in ConstraintBreaches.breaches_for("lineup"):
		assert_ne(str((breach as Dictionary).get("id", "")), "C-LINEUP-13",
			"a played J.League XI passed its cap: %s" % str(breach))
	for competition_id in JAPAN:
		for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? AND stub = 0 "
				+ "ORDER BY id LIMIT 4;", [competition_id]):
			var club := str(row["id"])
			PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id IN (SELECT id "
				+ "FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 8);", [club])
			PLDatabase.invalidate_caches()
			assert_true(LineupSelection.apply(club, str(competition_id)),
				"%s could not pick a %s XI" % [club, competition_id])
			var xi := PLDatabase.rows("SELECT nationality FROM player WHERE club_id = ? "
				+ "AND squad = 'starters';", [club])
			assert_eq(xi.size(), 11, "%s saved a short XI" % club)
			assert_true(MarketJapan.foreign_count(xi) <= MarketJapan.cap(str(competition_id)),
				"%s fielded %d foreigners past its %s cap" % [club,
					MarketJapan.foreign_count(xi), competition_id])
	assert_false(_ids(MarketConstraints.scan("world")).has(MarketJapan.ID),
		"the clean Japanese world reports C-ELIG-21")
	assert_eq(CompetitionProjectionJapan.places(season.save.rules_for("J1L")),
		{"elite": 3, "play_off": 1}, "the J1 template lost its Asian places")
	var projected: Dictionary = CompetitionProjection.project(season, "J1L")
	var rows: Array = projected.get("rows", [])
	assert_eq(str((rows[0] as Dictionary).get("continental_comp", "")), "ACLE",
		"the J1 leader is not headed for the ACL Elite")
	assert_eq(str((rows[4] as Dictionary).get("continental_comp", "")), "ACL2",
		"J1 5th does not take ACL Two with the Emperor's Cup off")
	var spec := MarketPlants.plant(PLANT)
	MarketPlants.apply_sql(spec, "")
	assert_true(_ids(MarketConstraints.scan("world", "", MarketPlants.overrides(spec, ""))).has(
		MarketJapan.ID), "the planted over-cap J2 sheet was not caught")


func test_the_asian_bands_read_the_j1_table() -> void:
	var rows: Array = []
	for i in range(20):
		rows.append({"club_id": "c%d" % (i + 1)})
	var entries := CompetitionProjectionJapan.entries(null, rows)
	for club in ["c1", "c2", "c3"]:
		assert_eq(str(entries[club]["comp"]), "ACLE", "%s is not in the ACL Elite" % club)
	assert_eq(str(entries["c4"]["comp"]), "ACLE", "J1 4th is not in the ACL Elite")
	assert_eq(str(entries["c4"]["round"]), "PS", "J1 4th is not in the ACL Elite preliminary stage")
	assert_eq(str(entries["c4"]["reason"]), "J1 4TH · A DEFEAT DROPS TO ACL TWO",
		"J1 4th does not read the ACL Two fall-back")
	assert_eq(str(entries["c1"]["round"]), "LS", "J1 1st is not in the league stage")
	assert_eq(str(entries["c5"]["comp"]), "ACL2", "J1 5th does not inherit ACL Two")
	assert_false(entries.has("c6"), "J1 6th reads an Asian place")
	var ids: Array = rows.map(func(row: Dictionary) -> String: return str(row["club_id"]))
	assert_eq(CompetitionProjectionAsia.pass_down(ids, 4, true, "c9"), "c9",
		"the Emperor's Cup winner lost ACL Two")
	assert_eq(CompetitionProjectionAsia.pass_down(ids, 4, true, "c2"), "c5",
		"a top-four winner did not pass ACL Two to J1 5th")
	assert_eq(CompetitionProjectionAsia.pass_down(ids, 4, true, "stub"), "stub",
		"a stub winner lost ACL Two")
	assert_eq(CompetitionProjectionAsia.pass_down(ids, 4, true, ""), "",
		"an undecided cup handed out ACL Two")
	assert_eq(CompetitionProjectionAsia.pass_down(ids, 4, false, "c9"), "c5",
		"cups off did not pass ACL Two to J1 5th")
	var notes := CompetitionProjectionJapan.notes(null, rows)
	assert_in(CompetitionProjectionJapan.DISPLAY, notes, "the display-only note is missing")
	assert_true(CompetitionProjectionJapan.applies("J1L"), "J1 does not read Asian bands")
	assert_false(CompetitionProjectionJapan.applies("J2L"), "J2 reads Asian bands")


func _kv(out: Dictionary) -> Array:
	var items: Array = []
	for block in out["blocks"]:
		if str((block as Dictionary).get("k", "")) == "kv":
			items.append_array((block as Dictionary)["items"])
	return items


func test_the_encyclopedia_marks_partner_nations_and_the_matchday_cap() -> void:
	var season := TestSeasonMint.restore(SAVE_DIR, "_jpn_registration", PRISTINE)
	assert_not_null(season, "the Japanese registration save was not created")
	opened.append(season)
	var club := str(PLDatabase.row("SELECT id FROM club WHERE competition_id = 'J2L' "
		+ "AND stub = 0 ORDER BY id LIMIT 1;").get("id", ""))
	var rows := MarketRegistration.rows_of(club, "J2L")
	assert_gt(rows.size(), 1, "the J2 club has no registrations")
	var partner := str(rows[0]["player_id"])
	var foreign := str(rows[1]["player_id"])
	PLDatabase.execute("UPDATE player SET nationality = 'Thailand' WHERE id = ?;", [partner])
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [foreign])
	PLDatabase.invalidate_caches()
	var flags := WikiRegistration.nation_flags(club, "J2L")
	assert_eq(str(flags.get(partner, "")), WikiRegistration.PARTNER_TAG)
	assert_eq(str(flags.get(foreign, "")), WikiRegistration.FOREIGN_TAG)
	assert_eq(WikiRegistration.nation_flags(club, "PL"), {})
	var out := {"blocks": []}
	WikiTeamRoster.append_registration(out, club)
	var items := _kv(out)
	assert_eq(items, [], "a comfortable J2 roster printed a static summary: %s" % str(items))
	assert_eq(WikiRegistration.japan_lines({"competition_id": "PL"}, club), [])
	var squad_out := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(squad_out, club, {}, WikiSquadColumns.default_state())
	var tagged: Array = []
	for block in squad_out.get("blocks", []):
		var row: Dictionary = block
		if not bool(row.get("squad_table", false)):
			continue
		var cols: Array = row.get("cols", [])
		var note: int = cols.find("NOTE")
		if note < 0:
			continue
		for line in row.get("rows", []):
			var cells: Array = (line as Dictionary).get("cells", [])
			if note < cells.size():
				tagged.append(str(cells[note]))
	assert_true(tagged.any(func(t): return str(t).contains(WikiRegistration.PARTNER_TAG)),
		"the unified squad NOTE lost the partner-nation tag")


func test_the_pre_match_card_counts_foreign_starters() -> void:
	var home := {"name": "Kashima"}
	var away := {"name": "Urawa"}
	var xi := [{"nationality": "Brazil"}, {"nationality": "Japan"}, {"nationality": "Thailand"}]
	var line := PreMatchModel.cap_notice("J1L", home, away, xi, [{"nationality": "Japan"}])
	assert_eq(line, "Foreign cap 5 per matchday squad, Partner Nations exempt — "
		+ "Kashima start 1, Urawa start 0.")
	assert_eq(PreMatchModel.cap_notice("PL", home, away, xi, []), "")
	assert_eq(PreMatchModel._joined(["", "a", "b"]), "a · b")


func _pool(rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for i in range(20):
		out.append({"id": "p%d" % i, "ovr": rng.randi_range(50, 90),
			"nationality": str(NATIONS[rng.randi_range(0, NATIONS.size() - 1)])})
	return out


func _sheet(competition_id: String, home: int, foreign: int, exempt: Array) -> Dictionary:
	var named: Array = exempt.duplicate()
	for i in range(foreign):
		named.append("Brazil")
	return {"club_id": "club", "competition_id": competition_id, "home": home, "named": named}


func _foreign_ids(pool: Array) -> Dictionary:
	var out: Dictionary = {}
	for raw in pool:
		var player: Dictionary = raw
		if MarketJapan.is_foreign(str(player["nationality"])):
			out[str(player["id"])] = true
	return out


func _played() -> int:
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played' "
		+ "AND competition_id IN ('J1L', 'J2L');").get("n", 0))


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		out.append(str((item as Dictionary).get("id", "")))
	return out
