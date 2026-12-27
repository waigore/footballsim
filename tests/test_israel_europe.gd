extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_israel_europe")
var CACHE_DIR := TestScratch.dir("cache_test_israel_europe")
const SEED := 2570
const PAIR := ["IPL", "IL2"]
const SNAP := "_israel_europe.sqlite"

var season = null
var _restores := 0


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	TestIsraelMint.invalidate()
	season = TestIsraelMint.create("Israel Europe", SEED, PAIR, true, ["Israel"], true)
	assert_not_null(season, "the Israeli European save was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	TestIsraelMint.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> void:
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "israel-europe-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Israeli European save did not restore")
	TestIsraelMint.bind_save(season.save)
	TestIsraelMint.invalidate()


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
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


func _breach_details(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("detail", "")))
	return out


func _row_at(rows: Array, position: int) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if int(row.get("position", 0)) == position:
			return row
	return {}


func test_the_israel_state_cup_pool_is_sixty_four_and_the_super_cup_pairs() -> void:
	_fresh()
	_seed_archive(0)
	assert_eq(str(LeagueCupPools.TOP.get("Israel", "")), "IPL",
		"the Israel State Cup pool does not read Ligat Ha'Al")
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("ISC"), "an Israeli save did not activate the Israel State Cup")
	assert_true(active.has("ISSC"), "an Israeli save did not activate the Israel Super Cup")
	var ipl := _ids("IPL")
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {}, {}).get("ok", false)),
		"the Israel State Cup pool did not rebuild")
	var reading := LeagueCupPools.reading(season.save, "ISC")
	assert_eq(reading.size(), 64, "the Israel State Cup pool is not sixty-four")
	var sources := {}
	for key in reading.keys():
		var row: Dictionary = reading[key]
		assert_eq(str(row.get("round", "")), "R1", "an ISC entrant skipped round one")
		sources[str(row.get("source", ""))] = int(
			sources.get(str(row.get("source", "")), 0)) + 1
	assert_eq(sources, {"LIGAT HA'AL": 14, "LIGA LEUMIT": 16, "STUB SLOT": 34},
		"the ISC pool is not 14 IPL + 16 IL2 + 34 stubs")
	assert_true(TestIsraelMint.cup_is_neutral("ISC", "F"),
		"the Israel State Cup final is not neutral")
	assert_true(TestIsraelMint.cup_venue("ISC", "F").contains("Teddy Stadium"),
		"the Israel State Cup final left Teddy Stadium")
	assert_eq(str(TestIsraelMint.cup_round_rule("ISC", "R1").get("host", "")), "lower",
		"the Israel State Cup first round does not host the lower club")
	assert_eq(str(TestIsraelMint.cup_round_rule("ISSC", "F").get("host", "")), "champion",
		"the Israel Super Cup does not host at the champion's ground")
	var field := LeagueMembership.members("ISC", "R1")
	assert_eq(field.size(), 64, "the rebuilt Israel State Cup field is not sixty-four")
	assert_eq(GeometryIsraeliScopes.cup_breaches(), [],
		"the clean Israel State Cup fields breach the cup oracle")
	var super_rows := LeagueCupPools.reading(season.save, "ISSC")
	assert_eq(super_rows.size(), 2, "the Israel Super Cup pool is not two clubs")
	assert_eq(str((super_rows[str(ipl[0])] as Dictionary).get("source", "")), "IPL 1ST",
		"the Israel Super Cup does not take the IPL champion")
	assert_eq(str((super_rows[str(ipl[1])] as Dictionary).get("source", "")),
		"ISC OFF · IPL 2ND", "an off State Cup did not fall back to the IPL runner-up")
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {"ISC": str(ipl[4])}, {}).get(
		"ok", false)), "the Israel State Cup pool did not rebuild with a winner")
	super_rows = LeagueCupPools.reading(season.save, "ISSC")
	assert_true(super_rows.has(str(ipl[4])), "the ISC winner missed the Israel Super Cup")
	assert_eq(str((super_rows[str(ipl[4])] as Dictionary).get("source", "")), "ISC WINNER",
		"the ISC winner lost its Super Cup source")
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {"ISC": str(ipl[0])}, {}).get(
		"ok", false)), "the Israel State Cup pool did not rebuild on a double")
	super_rows = LeagueCupPools.reading(season.save, "ISSC")
	assert_true(super_rows.has(str(ipl[1])), "a double did not fall back to the IPL runner-up")
	assert_eq(str((super_rows[str(ipl[1])] as Dictionary).get("source", "")),
		"DOUBLE · IPL 2ND", "the double fallback lost its source")
	assert_eq(GeometryIsraeliScopes.cup_breaches(), [],
		"the rebuilt Israel State Cup and Super Cup pools breach the oracle")


func test_the_israel_uefa_entries_fill_the_rank_18_shape() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var ipl := _ids("IPL")
	_rank("IPL", ipl)
	_rank("IL2", _ids("IL2"))
	TestIsraelMint.archive_write(season, 0)
	var cup_winner := str(ipl[5])
	var regen := TestIsraelMint.europe_regenerate(season, 0, {"ISC": cup_winner})
	assert_true(bool(regen.get("ok", false)), "the Israeli UEFA entries did not regenerate")
	var ucl := TestIsraelMint.europe_reading(season.save, "UCL")
	assert_true(ucl.has(str(ipl[0])), "the IPL champion missed the Champions League")
	assert_eq(str((ucl[str(ipl[0])] as Dictionary).get("round", "")), "Q2CH",
		"the IPL champion entered the wrong UCL round")
	assert_eq(str((ucl[str(ipl[0])] as Dictionary).get("source", "")), "IPL 1ST",
		"the IPL champion does not carry IPL 1ST")
	var uel := TestIsraelMint.europe_reading(season.save, "UEL")
	assert_true(uel.has(cup_winner), "the Israel State Cup winner missed the Europa League")
	assert_eq(str((uel[cup_winner] as Dictionary).get("source", "")),
		"ISRAEL STATE CUP WINNER", "the Israel State Cup winner lost its source")
	assert_eq(str((uel[cup_winner] as Dictionary).get("kind", "")), "cup",
		"the Israel State Cup slot is not a cup slot")
	var uecl := TestIsraelMint.europe_reading(season.save, "UECL")
	assert_true(uecl.has(str(ipl[1])), "IPL 2nd missed the Conference League")
	assert_true(uecl.has(str(ipl[2])), "IPL 3rd missed the Conference League")
	assert_eq(str((uecl[str(ipl[1])] as Dictionary).get("source", "")), "IPL 2ND",
		"IPL 2nd lost its source")
	assert_eq(str((uecl[str(ipl[2])] as Dictionary).get("source", "")), "IPL 3RD",
		"IPL 3rd lost its source")
	var isr_entries := 0
	for cid in ["UCL", "UEL", "UECL"]:
		var rows := TestIsraelMint.europe_reading(season.save, str(cid))
		for key in rows.keys():
			if str((rows[key] as Dictionary).get("association", "")) == "ISR":
				isr_entries += 1
	assert_eq(isr_entries, 4, "Israel entered %d UEFA clubs, not four" % isr_entries)
	assert_eq(GeometryIsraeliScopes.access_breaches(), [],
		"the rebuilt Israeli UEFA entries breach C-GEOM-08")
	var parsed: Variant = JSON.parse_string(str(season.save.meta.get("uefa_entries", "{}")))
	assert_true(parsed is Dictionary, "the UEFA entries payload is not an object")
	var entries: Dictionary = (parsed as Dictionary).get("entries", {})
	var uecl_meta: Dictionary = entries.get("UECL", {})
	uecl_meta[str(ipl[1])] = (uecl_meta[str(ipl[1])] as Dictionary).duplicate()
	(uecl_meta[str(ipl[1])] as Dictionary)["kind"] = "playoff"
	entries["UECL"] = uecl_meta
	(parsed as Dictionary)["entries"] = entries
	season.save.put_meta("uefa_entries", JSON.stringify(parsed))
	var details := _breach_details(GeometryIsraeliScopes.access_breaches())
	assert_true(details.has("%s holds a play-off slot Israel does not run" % str(ipl[1])),
		"a play-off slot on an ISR place escaped C-GEOM-08")


func test_israel_projection_notes_and_bands() -> void:
	assert_eq(IsraeliProjection.rule_notes("PL", {}), [],
		"the Israeli notes leaked into England")
	var ipl_notes := IsraeliProjection.rule_notes("IPL", {"split_after": 26})
	assert_eq(ipl_notes.size(), 5, "the Ligat Ha'Al rules notes moved")
	assert_true(ipl_notes.has("6/8 FULL-POINTS SPLIT AFTER M26"),
		"the Ligat Ha'Al split note moved")
	assert_true(ipl_notes.has("ISRAEL STATE CUP · 64 CLUBS · ISRAEL SUPER CUP"),
		"the Israeli cup notes moved")
	var il2_notes := IsraeliProjection.rule_notes("IL2", {"split_after": 30})
	assert_eq(il2_notes.size(), 5, "the Liga Leumit rules notes moved")
	assert_true(il2_notes.has("8/8 FULL-POINTS SPLIT AFTER M30"),
		"the Liga Leumit split note moved")
	assert_true(il2_notes.has("15TH–16TH READ RELEGATED · CLOSED FLOOR OF 2"),
		"the Liga Leumit floor note moved")
	_fresh()
	var ipl_rules: Dictionary = season.save.rules_for("IPL")
	var rows := CompetitionProjectionDomestic.outcomes(season, "IPL", ipl_rules,
		season.record.standings.table("IPL"))
	assert_eq(rows.size(), 14, "the projected Ligat Ha'Al table is not fourteen clubs")
	var ipl_notes_all := CompetitionProjectionNotes.notes("IPL", ipl_rules)
	assert_true(ipl_notes_all.has("6/8 FULL-POINTS SPLIT AFTER M26"),
		"the Ligat Ha'Al projection lost its split note")
	assert_true(ipl_notes_all.has("RELEGATION HANDS THE BOTTOM PLACES TO IL2"),
		"the Ligat Ha'Al projection lost its tier note")
	assert_eq(str(_row_at(rows, 13).get("band", "")), "relegation",
		"Ligat Ha'Al 13th is not in the relegation band")
	assert_eq(str(_row_at(rows, 14).get("label", "")), "RELEGATED",
		"Ligat Ha'Al 14th does not read RELEGATED")
	var il2_rules: Dictionary = season.save.rules_for("IL2")
	var il2_rows := CompetitionProjectionDomestic.outcomes(season, "IL2", il2_rules,
		season.record.standings.table("IL2"))
	assert_eq(il2_rows.size(), 16, "the projected Liga Leumit table is not sixteen clubs")
	assert_eq(str(_row_at(il2_rows, 1).get("label", "")), "PROMOTED",
		"Liga Leumit 1st does not read PROMOTED")
	assert_eq(str(_row_at(il2_rows, 2).get("label", "")), "PROMOTED",
		"Liga Leumit 2nd does not read PROMOTED")
	assert_eq(str(_row_at(il2_rows, 15).get("label", "")), "RELEGATED",
		"Liga Leumit 15th does not read RELEGATED")
	assert_eq(str(_row_at(il2_rows, 16).get("reason", "")),
		"BOTTOM 2 · NO LOWER TIER IN PLAY", "Liga Leumit's closed floor note moved")
	var il2_notes_all := CompetitionProjectionNotes.notes("IL2", il2_rules)
	assert_true(il2_notes_all.has("8/8 FULL-POINTS SPLIT AFTER M30"),
		"the Liga Leumit projection lost its split note")


func test_israel_jobs_youth_and_windows_read_israel() -> void:
	assert_eq(str(JobMint.COUNTRY_KEYS.get("ISR", "")), "Israel",
		"the job mint has no Israeli name pool")
	var pool: Dictionary = JobMint.names().get("Israel", {})
	assert_true(not (pool.get("first", []) as Array).is_empty()
		and not (pool.get("last", []) as Array).is_empty(),
		"the youth names file has no Israeli pool")
	assert_true(JobMint.name_for("ISR", "israel-manager").contains(". "),
		"the Israeli manager name is malformed")
	assert_eq(YouthIntake._nationality({"competition_id": "IPL", "country": "ISR"}),
		"Israel", "an Israeli academy intake is not Israeli")
	assert_eq(TestIsraelMint.market_country({"competition_id": "IL2", "country": "ISR"}), "ISR",
		"Liga Leumit does not read the Israeli association")
	var state := TestIsraelMint.market_state("2026-08-01", "ISR")
	assert_true(bool(state.get("open", false)), "the Israeli summer window is not open")
