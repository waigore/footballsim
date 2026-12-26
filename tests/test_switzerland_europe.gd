extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_switzerland_europe")
var CACHE_DIR := TestScratch.dir("cache_test_switzerland_europe")
const SEED := 2559
const PAIR := ["SSL", "SCL"]
const SNAP := "_swiss_europe.sqlite"

var season = null
var _restores := 0


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()
	season = TestSwissMint.create("Swiss Europe", SEED, PAIR, true, ["Switzerland"], true)
	assert_not_null(season, "the Swiss European save was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> void:
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "swiss-europe-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Swiss European save did not restore")
	GreeceSplitHarness.bind_save(season.save)
	GreeceSplitHarness.invalidate()


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _sui_ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND country = 'SUI' AND stub = 0 "
			+ "ORDER BY id;", [competition_id]):
		out.append(str(row["id"]))
	return out


func _rank(competition_id: String, order: Array) -> void:
	PLDatabase.execute(
		"UPDATE league_table SET points = 100, gf = 10, ga = 10 WHERE competition_id = ?;",
		[competition_id])
	for i in range(order.size()):
		PLDatabase.execute(
			"UPDATE league_table SET points = ? WHERE club_id = ? AND competition_id = ?;",
			[900 - i, str(order[i]), competition_id])


func _vaduz_in_ssl() -> Dictionary:
	var vaduz := SwissCrossBorder.lie_club_id()
	var ssl_sui := _sui_ids("SSL")
	var out := str(ssl_sui[ssl_sui.size() - 1])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute(
		"DELETE FROM league_table WHERE club_id IN (?, ?);", [vaduz, out])
	PLDatabase.execute("UPDATE club SET competition_id = 'SCL' WHERE id = ?;", [out])
	PLDatabase.execute("UPDATE club SET competition_id = 'SSL' WHERE id = ?;", [vaduz])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, points) "
		+ "VALUES (?, 'SCL', 0);", [out])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, points) "
		+ "VALUES (?, 'SSL', 0);", [vaduz])
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()
	TestSwissMint.invalidate()
	var sui: Array = []
	for club_id in ssl_sui:
		if str(club_id) != out:
			sui.append(str(club_id))
	return {"vaduz": vaduz, "out": out, "sui": sui}


func _breach_details(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("detail", "")))
	return out


func _seed_archive(index: int) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in PAIR:
		var pos := 0
		for row in PLDatabase.rows(
				"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
				[competition_id]):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[index, competition_id, str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func test_the_swiss_cup_pool_is_sixty_four_and_excludes_vaduz() -> void:
	_fresh()
	_seed_archive(0)
	assert_eq(str(LeagueCupPools.TOP.get("Switzerland", "")), "SSL",
		"the Swiss Cup pool does not read the Super League")
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("SC"), "a Swiss save did not activate the Swiss Cup")
	assert_eq(active.size(), 1, "a Swiss save activated a cup other than the Swiss Cup")
	var vaduz := SwissCrossBorder.lie_club_id()
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {}, {}).get("ok", false)),
		"the Swiss Cup pool did not rebuild")
	var reading := LeagueCupPools.reading(season.save, "SC")
	assert_eq(reading.size(), 64, "the Swiss Cup pool is not sixty-four")
	var sources := {}
	for key in reading.keys():
		var row: Dictionary = reading[key]
		assert_eq(str(row.get("round", "")), "R1", "a Swiss Cup entrant skipped round one")
		assert_ne(str(key), vaduz, "FC Vaduz entered the Swiss Cup pool")
		sources[str(row.get("source", ""))] = int(
			sources.get(str(row.get("source", "")), 0)) + 1
	assert_eq(sources, {"SWISS SUPER LEAGUE": 12, "SWISS CHALLENGE LEAGUE": 9,
		"STUB SLOT": 43}, "the Swiss Cup pool is not 12 SSL + 9 SCL + 43 stubs")
	assert_true(TestSwissMint.cup_is_neutral("SC", "F"), "the Swiss Cup final is not neutral")
	assert_true(TestSwissMint.cup_venue("SC", "F").contains("Stadion Wankdorf"),
		"the Swiss Cup final left Stadion Wankdorf")
	assert_eq(str(TestSwissMint.cup_round_rule("SC", "R1").get("host", "")), "lower",
		"the Swiss Cup first round does not host the lower club")
	var field := LeagueMembership.members("SC", "R1")
	assert_eq(field.size(), 64, "the rebuilt Swiss Cup field is not sixty-four")
	assert_false(field.has(vaduz), "FC Vaduz entered the rebuilt Swiss Cup field")
	assert_eq(GeometrySwissScopes.breaches(), [], "the clean Swiss save breaches C-GEOM-28")
	_vaduz_in_ssl()
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {}, {}).get("ok", false)),
		"the Swiss Cup pool did not rebuild with Vaduz in SSL")
	reading = LeagueCupPools.reading(season.save, "SC")
	assert_eq(reading.size(), 64, "the Swiss Cup pool is not sixty-four with Vaduz in SSL")
	sources = {}
	for key in reading.keys():
		var row: Dictionary = reading[key]
		assert_ne(str(key), vaduz, "FC Vaduz entered the Swiss Cup pool from SSL")
		sources[str(row.get("source", ""))] = int(
			sources.get(str(row.get("source", "")), 0)) + 1
	assert_eq(sources, {"SWISS SUPER LEAGUE": 11, "SWISS CHALLENGE LEAGUE": 10,
		"STUB SLOT": 43}, "the Swiss Cup pool is not 11 SSL + 10 SCL + 43 stubs")
	field = LeagueMembership.members("SC", "R1")
	assert_eq(field.size(), 64, "the Swiss Cup field dropped below sixty-four")
	assert_false(field.has(vaduz), "FC Vaduz entered the Swiss Cup field from SSL")
	assert_eq(GeometrySwissScopes.breaches(), [],
		"Vaduz in SSL breaches the Swiss cross-border invariants")


func test_the_swiss_entries_and_projection_pass_vaduz_down() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var swap := _vaduz_in_ssl()
	var vaduz := str(swap["vaduz"])
	var sui: Array = swap["sui"]
	_rank("SSL", [vaduz] + sui)
	_rank("SCL", _ids("SCL"))
	TestSwissMint.archive_write(season, 0)
	var cup_winner := str(sui[5])
	var regen := LeagueEuropeEntries.regenerate(season, 0, {"SC": cup_winner})
	assert_true(bool(regen.get("ok", false)), "the Swiss UEFA entries did not regenerate")
	var ucl := LeagueEuropeEntries.reading(season.save, "UCL")
	assert_true(ucl.has(str(sui[0])), "the highest eligible SUI club missed the UCL")
	assert_eq(str((ucl[str(sui[0])] as Dictionary).get("round", "")), "Q2CH",
		"the Swiss champion entered the wrong UCL round")
	assert_eq(str((ucl[str(sui[0])] as Dictionary).get("source", "")), "SSL 2ND",
		"the Swiss champion does not carry SSL 2ND")
	assert_false(ucl.has(vaduz), "FC Vaduz entered the Champions League")
	var uel := LeagueEuropeEntries.reading(season.save, "UEL")
	assert_true(uel.has(cup_winner), "the Swiss Cup winner missed the Europa League")
	assert_eq(str((uel[cup_winner] as Dictionary).get("source", "")), "SWISS CUP WINNER",
		"the Swiss Cup winner lost its source")
	assert_false(uel.has(vaduz), "FC Vaduz entered the Europa League")
	var uecl := LeagueEuropeEntries.reading(season.save, "UECL")
	assert_true(uecl.has(str(sui[1])), "the first eligible UECL club missed the slot")
	assert_true(uecl.has(str(sui[2])), "the second eligible UECL club missed the slot")
	assert_eq(str((uecl[str(sui[1])] as Dictionary).get("source", "")), "SSL 3RD",
		"the first UECL club lost its passed-down place")
	assert_eq(str((uecl[str(sui[2])] as Dictionary).get("source", "")), "SSL 4TH",
		"the second UECL club lost its passed-down place")
	assert_true(uecl.has(vaduz), "FC Vaduz missed the LIE UECL slot")
	assert_eq(str((uecl[vaduz] as Dictionary).get("source", "")),
		"LIECHTENSTEIN CUP WINNER", "FC Vaduz lost its LIE source")
	assert_eq(str((uecl[vaduz] as Dictionary).get("association", "")), "LIE",
		"FC Vaduz is marked as a SUI entrant")
	assert_eq(GeometrySwissScopes.breaches(), [],
		"the rebuilt Swiss entries breach C-GEOM-28")
	var projected := CompetitionProjection.project(season, "SSL")
	var rows: Array = projected.get("rows", [])
	assert_eq(rows.size(), 12, "the projected Super League table is not twelve clubs")
	var vaduz_row: Dictionary = {}
	var champion_row: Dictionary = {}
	for raw in rows:
		var row: Dictionary = raw
		if str(row["club_id"]) == vaduz:
			vaduz_row = row
		if str(row["club_id"]) == str(sui[0]):
			champion_row = row
	assert_false(vaduz_row.is_empty(), "the projection dropped FC Vaduz from the table")
	assert_false(vaduz_row.has("continental_comp"),
		"the projection gave FC Vaduz a Swiss UEFA place")
	assert_true(str(champion_row.get("destination", "")).begins_with("UCL"),
		"the passed-down champion missed the UCL projection: %s"
		% str(champion_row.get("destination", "")))
	assert_eq(str(champion_row.get("reason", "")), "SSL 2ND",
		"the projection does not name the passed-down place")
	var notes: Array = projected.get("notes", [])
	assert_true(notes.has("FC VADUZ (LIE) EXCLUDED FROM SWISS UEFA PLACES · PLACE PASSES DOWN"),
		"the projection lost the Vaduz pass-down note")
	assert_true(notes.has("6/6 FULL-POINTS SPLIT AFTER M33"),
		"the projection lost the Swiss split note")


func test_the_swiss_champion_is_never_vaduz() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var swap := _vaduz_in_ssl()
	var vaduz := str(swap["vaduz"])
	var sui: Array = swap["sui"]
	_rank("SSL", [vaduz] + sui)
	var table: Array = season.record.standings.table("SSL")
	assert_eq(str(table[0]["club_id"]), vaduz, "the Super League table moved FC Vaduz")
	var section := LeagueSeasonSummary._section(season, "SSL")
	assert_eq(str(section["champion"]["club_id"]), str(sui[0]),
		"FC Vaduz was recorded as Swiss champion")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO job_trophy (manager_id, club_id, competition_id, "
		+ "season_index, date) VALUES ('M-SWISS', ?, 'SSL', 0, '2027-05-30');", [vaduz])
	var found := GeometrySwissScopes.breaches()
	var details := _breach_details(found)
	assert_true(details.has("%s is recorded as Swiss champion" % vaduz),
		"a Vaduz Swiss championship escaped C-GEOM-28")


func test_the_champion_trophy_skips_vaduz() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var swap := _vaduz_in_ssl()
	var vaduz := str(swap["vaduz"])
	var sui: Array = swap["sui"]
	_rank("SSL", [vaduz] + sui)
	TestSwissMint.archive_write(season, 0)
	var awarded := JobCareer.award_trophies(season.save, 0, "2027-05-30")
	assert_gt(awarded, 0, "the Swiss champions earned no trophy")
	var row := PLDatabase.row(
		"SELECT t.club_id, c.country FROM job_trophy t JOIN club c ON c.id = t.club_id "
		+ "WHERE t.competition_id = 'SSL' AND t.season_index = 0;")
	assert_false(row.is_empty(), "the Super League trophy was not awarded")
	assert_ne(str(row.get("country", "")), "LIE",
		"FC Vaduz was awarded the Swiss champion trophy")
	assert_eq(str(row.get("club_id", "")), str(sui[0]),
		"the Swiss champion trophy went to the wrong club")


func test_swiss_jobs_youth_and_windows_read_switzerland() -> void:
	assert_eq(str(JobMint.COUNTRY_KEYS.get("SUI", "")), "Switzerland",
		"the job mint has no Swiss name pool")
	var pool: Dictionary = JobMint.names().get("Switzerland", {})
	assert_true(not (pool.get("first", []) as Array).is_empty()
		and not (pool.get("last", []) as Array).is_empty(),
		"the youth names file has no Swiss pool")
	assert_true(JobMint.name_for("SUI", "swiss-manager").contains(". "),
		"the Swiss manager name is malformed")
	assert_eq(YouthIntake._nationality({"competition_id": "SSL", "country": "SUI"}),
		"Switzerland", "a Swiss academy intake is not Swiss")
	assert_eq(YouthIntake._nationality({"competition_id": "SCL", "country": "LIE"}),
		"Switzerland", "FC Vaduz's academy intake does not read Switzerland")
	assert_eq(TestSwissMint.market_country({"competition_id": "SCL", "country": "LIE"}),
		"SUI", "FC Vaduz does not read the Swiss association")
	var state := TestSwissMint.market_state("2026-08-01", "SUI")
	assert_true(bool(state.get("open", false)), "the Swiss summer window is not open")


func test_the_cross_border_geometry_catches_cup_and_entry_drift() -> void:
	_fresh()
	assert_eq(GeometrySwissScopes.breaches(), [], "the clean Swiss save breaches C-GEOM-28")
	var vaduz := SwissCrossBorder.lie_club_id()
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "VALUES ('SC', 'club', ?, 'R1');", [vaduz])
	var found := _breach_details(GeometrySwissScopes.breaches())
	assert_true(found.has("%s enters the Swiss Cup" % vaduz),
		"a Vaduz Swiss Cup entry escaped C-GEOM-28")
	_fresh()
	PLDatabase.execute("UPDATE club SET country = 'LIE' WHERE id = 'SUI-YB1';")
	PLDatabase.invalidate_caches()
	TestSwissMint.invalidate()
	found = _breach_details(GeometrySwissScopes.breaches())
	assert_true(found.has("2 LIE clubs exist, not one"),
		"a duplicate LIE club escaped C-GEOM-28")
	_fresh()
	TestSeasonMint.mark_finished(season)
	var swap := _vaduz_in_ssl()
	_rank("SSL", [str(swap["vaduz"])] + swap["sui"])
	_rank("SCL", _ids("SCL"))
	TestSwissMint.archive_write(season, 0)
	assert_true(bool(LeagueEuropeEntries.regenerate(season, 0,
		{"SC": str(swap["sui"][5])}).get("ok", false)),
		"the Swiss entries did not regenerate")
	var parsed: Variant = JSON.parse_string(str(season.save.meta.get("uefa_entries", "{}")))
	assert_true(parsed is Dictionary, "the UEFA entries payload is not an object")
	var entries: Dictionary = (parsed as Dictionary).get("entries", {})
	var ucl: Dictionary = entries.get("UCL", {})
	ucl[str(swap["vaduz"])] = {"round": "Q2CH", "source": "SSL 2ND", "kind": "place",
		"association": "SUI"}
	entries["UCL"] = ucl
	(parsed as Dictionary)["entries"] = entries
	season.save.put_meta("uefa_entries", JSON.stringify(parsed))
	found = _breach_details(GeometrySwissScopes.breaches())
	assert_true(found.has("%s fills a SUI UCL place but is LIE" % str(swap["vaduz"])),
		"a LIE club in a SUI UEFA place escaped C-GEOM-28")
