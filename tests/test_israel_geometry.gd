extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_israel_geometry")
var CACHE_DIR := TestScratch.dir("cache_test_israel_geometry")
const SEED := 2571
const PAIR := ["IPL", "IL2"]
const SNAP := "_israel_geometry.sqlite"

var season = null
var _restores := 0


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	TestIsraelMint.invalidate()
	season = TestIsraelMint.create("Israel Geometry", SEED, PAIR, true, ["Israel"], true)
	assert_not_null(season, "the Israeli geometry save was not created")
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
	season = TestSeasonMint.restore(SAVE_DIR, "israel-geom-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Israeli geometry save did not restore")
	TestIsraelMint.bind_save(season.save)
	TestIsraelMint.invalidate()


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _breach_ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("id", "")))
	return out


func _details(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("detail", "")))
	return out


func test_the_clean_israel_save_reads_every_scope_green() -> void:
	_fresh()
	for scope in ["league", "europe", "pyramid", "cup", "split"]:
		var found := SeasonGeometryConstraintScopes.collect(str(scope))
		assert_eq(found.size(), 0,
			"the clean Israeli %s scope reported %s"
			% [str(scope), JSON.stringify(found)])


func test_the_oracle_catches_membership_and_deepest_drift() -> void:
	_fresh()
	var ipl := _ids("IPL")
	PLDatabase.execute("UPDATE club SET competition_id = 'IL2' WHERE id = ?;", [ipl[0]])
	PLDatabase.invalidate_caches()
	assert_true(_breach_ids(GeometryIsraeliScopes.league_breaches()).has("C-GEOM-01"),
		"a moved Israeli club was not reported by C-GEOM-01")
	_fresh()
	PLDatabase.execute("UPDATE club SET competition_id = 'ZZ' WHERE id = ?;", [ipl[0]])
	PLDatabase.invalidate_caches()
	var details := _details(GeometryIsraeliScopes.league_breaches())
	assert_true(details.has("1 ISR clubs sit outside the Israeli pyramid (ZZ)"),
		"an ISR club outside the pyramid escaped C-GEOM-03")
	assert_true(_breach_ids(GeometryIsraeliScopes.league_breaches()).has("C-GEOM-03"),
		"an ISR club outside the pyramid was not reported by C-GEOM-03")


func test_the_oracle_catches_pyramid_and_split_drift() -> void:
	_fresh()
	PLDatabase.execute(
		"UPDATE league_rules SET relegation_places = 3 WHERE competition_id = 'IPL';")
	var balance := TestIsraelMint.pyramid_balance(season.save.actives)
	assert_true(_breach_ids(balance).has("C-GEOM-04"),
		"an unbalanced IPL/IL2 swap was not reported by C-GEOM-04")
	_fresh()
	PLDatabase.execute(
		"INSERT OR REPLACE INTO save_meta (key, value) VALUES ('ipl_split_lock', "
		+ "'{\"season\":0,\"settled\":false,\"top\":[\"A\"],\"bottom\":[]}');")
	season.save.reload()
	var split := GeometryIsraeliScopes.split_breaches()
	assert_true(_details(split).has("the IPL groups are not 6 and 8"),
		"a malformed IPL band lock escaped C-GEOM-12")
	assert_true(_breach_ids(split).has("C-GEOM-12"),
		"the split scope did not report the IPL lock drift")


func test_the_oracle_catches_cup_and_hosting_drift() -> void:
	_fresh()
	assert_true(TestIsraelMint.apply_geometry_plant("israel_cup_field"),
		"the corpus lost its Israel cup plant")
	var cup := GeometryIsraeliScopes.cup_breaches()
	assert_true(_breach_ids(cup).has("C-GEOM-05"),
		"the Israel cup field plant was not reported by C-GEOM-05")
	_fresh()
	PLDatabase.execute(
		"UPDATE competition SET rules = replace(rules, 'Teddy Stadium, Jerusalem', "
		+ "'Bloomfield Stadium') WHERE id = 'ISC';")
	PLDatabase.invalidate_caches()
	TestIsraelMint.invalidate()
	var hosted := GeometryIsraeliScopes.cup_breaches()
	assert_true(_details(hosted).has("Israel State Cup final left Teddy Stadium, Jerusalem"),
		"a moved Israel State Cup final escaped C-GEOM-06")
	assert_true(_breach_ids(hosted).has("C-GEOM-06"),
		"the cup scope did not report the moved final")


func test_the_oracle_catches_access_shape_drift() -> void:
	_fresh()
	PLDatabase.execute(
		"UPDATE uefa_access_rank SET slot_detail = '5' "
		+ "WHERE rank = 18 AND competition_id = 'UECL' AND slot_index = 0;")
	var drifted := GeometryIsraeliScopes.access_breaches()
	assert_true(drifted.size() > 0, "a drifted rank-18 shape escaped C-GEOM-08")
	assert_true(_breach_ids(drifted).has("C-GEOM-08"),
		"the access scope did not report the rank-18 drift")
	_fresh()
	assert_eq(GeometryIsraeliScopes.access_breaches(), [],
		"the clean rank-18 access shape reports a breach")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO uefa_access_rank "
		+ "(rank, competition_id, round_id, slot_index, slot_kind, slot_detail) "
		+ "VALUES (18, 'UECL', 'Q2MP', 2, 'playoff', '4');")
	PLDatabase.invalidate_caches()
	assert_true(GeometryIsraeliScopes.access_breaches().size() > 0,
		"an added rank-18 play-off slot escaped C-GEOM-08")


func test_the_oracle_catches_entry_drift_and_short_places() -> void:
	_fresh()
	var ipl := _ids("IPL")
	var eng := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
		"id", ""))
	assert_true(eng != "", "the seeded Premier League has no club for the entry drift probe")
	var entries := {
		"UCL": {
			str(ipl[0]): {"round": "Q2LP", "source": "IPL 1ST", "kind": "playoff",
				"association": "ISR"},
			eng: {"round": "Q2CH", "source": "LEAGUE WINNER", "kind": "place", "association": "ENG"},
		},
		"UEL": {
			str(ipl[1]): {"round": "Q3", "source": "WRONG", "kind": "cup", "association": "ISR"},
		},
		"UECL": {
			str(ipl[2]): {"round": "Q1", "source": "IPL 2ND", "kind": "place", "association": "ISR"},
			eng: {"round": "Q2MP", "source": "IPL 3RD", "kind": "place", "association": "ISR"},
		},
	}
	season.save.put_meta("uefa_entries", JSON.stringify({"season": 0, "entries": entries}))
	var found := GeometryIsraeliScopes.access_breaches()
	var details := _details(found)
	assert_true(_breach_ids(found).has("C-GEOM-08"), "drifted ISR entries read green")
	assert_true(details.has("%s holds a play-off slot Israel does not run" % str(ipl[0])),
		"a play-off slot on an ISR place was not reported")
	assert_true(details.has("%s fills an ISR UCL place in Q2LP, not Q2CH" % str(ipl[0])),
		"a wrong ISR UCL round was not reported")
	assert_true(details.has("%s fills an ISR UEL place in Q3, not Q2" % str(ipl[1])),
		"a wrong ISR UEL round was not reported")
	assert_true(details.has(
		"%s fills Israel's UEL place without the Israel State Cup source" % str(ipl[1])),
		"a wrong ISR UEL source was not reported")
	assert_true(details.has("%s fills an ISR UECL place in Q1, not Q2MP" % str(ipl[2])),
		"a wrong ISR UECL round was not reported")
	assert_true(details.has("%s fills an ISR UECL place but is ENG" % eng),
		"a non-ISR club in an ISR place was not reported")
	season.save.put_meta("uefa_entries", JSON.stringify({"season": 0, "entries": {
		"UCL": {str(ipl[0]): {"round": "Q2CH", "source": "IPL 1ST", "kind": "place",
			"association": "ISR"}}}}))
	var short := _details(GeometryIsraeliScopes.access_breaches())
	assert_true(short.has("Israel holds 1 ISR UCL, 0 UEL and 0 UECL places, not 1, 1 and 2"),
		"a short ISR entry list was not reported")


func test_the_oracle_catches_cup_field_and_super_cup_drift() -> void:
	_fresh()
	var member := str(PLDatabase.row(
		"SELECT member_id FROM competition_member WHERE competition_id = 'ISC' "
		+ "AND member_kind = 'club' AND role = 'R1' ORDER BY member_id LIMIT 1;").get(
		"member_id", ""))
	PLDatabase.execute("UPDATE club SET country = 'ENG' WHERE id = ?;", [member])
	PLDatabase.invalidate_caches()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"%s is not an ISR club in the Israel State Cup" % member),
		"a non-ISR club in the Israel State Cup was not reported")
	_fresh()
	var real := str(PLDatabase.row(
		"SELECT m.member_id FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = 'ISC' AND m.role = 'R1' AND c.stub = 0 "
		+ "ORDER BY m.member_id LIMIT 1;").get("member_id", ""))
	PLDatabase.execute("UPDATE club SET competition_id = 'ZZ' WHERE id = ?;", [real])
	PLDatabase.invalidate_caches()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"%s is not an IPL, IL2 or ISC stub club" % real),
		"a club outside the Israeli tiers in the Israel State Cup was not reported")
	_fresh()
	var stub := str(PLDatabase.row(
		"SELECT m.member_id FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = 'ISC' AND m.role = 'R1' AND c.stub = 1 "
		+ "ORDER BY m.member_id LIMIT 1;").get("member_id", ""))
	PLDatabase.execute("UPDATE club SET competition_id = 'IL2' WHERE id = ?;", [stub])
	PLDatabase.invalidate_caches()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"stub %s outside ISC enters the Israel State Cup" % stub),
		"an ISR stub outside ISC in the Israel State Cup was not reported")
	_fresh()
	var finalist := str(PLDatabase.row(
		"SELECT member_id FROM competition_member WHERE competition_id = 'ISSC' "
		+ "AND member_kind = 'club' AND role = 'F' ORDER BY member_id LIMIT 1;").get(
		"member_id", ""))
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id = 'ISSC' "
		+ "AND member_kind = 'club' AND role = 'F' AND member_id = ?;", [finalist])
	PLDatabase.invalidate_caches()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"the Israel Super Cup holds 1 clubs, not two"),
		"a short Israel Super Cup field was not reported")
	_fresh()
	PLDatabase.execute("UPDATE club SET country = 'ENG' WHERE id = ?;", [finalist])
	PLDatabase.invalidate_caches()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"%s is not an ISR league club in the Israel Super Cup" % finalist),
		"a non-ISR Israel Super Cup club was not reported")


func test_the_oracle_catches_cup_hosting_drift() -> void:
	_fresh()
	PLDatabase.execute(
		"UPDATE competition SET rules = replace(rules, '\"host\": \"lower\"', "
		+ "'\"host\": \"draw\"') WHERE id = 'ISC';")
	PLDatabase.invalidate_caches()
	TestIsraelMint.invalidate()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"Israel State Cup R1 is marked draw, not lower"),
		"a non-lower Israel State Cup early round was not reported")
	_fresh()
	PLDatabase.execute(
		"UPDATE competition SET rules = replace(rules, '\"host\": \"neutral\"', "
		+ "'\"host\": \"draw\"') WHERE id = 'ISC';")
	PLDatabase.invalidate_caches()
	TestIsraelMint.invalidate()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"Israel State Cup F is marked draw, not neutral"),
		"a non-neutral Israel State Cup final was not reported")
	_fresh()
	PLDatabase.execute(
		"UPDATE competition SET rules = replace(rules, '\"host\": \"champion\"', "
		+ "'\"host\": \"draw\"') WHERE id = 'ISSC';")
	PLDatabase.invalidate_caches()
	TestIsraelMint.invalidate()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"Israel Super Cup F is marked draw, not champion"),
		"a non-champion Israel Super Cup venue was not reported")
	_fresh()
	PLDatabase.execute(
		"UPDATE competition SET rules = replace(rules, '\"legs\": 1', '\"legs\": 2') "
		+ "WHERE id = 'ISC';")
	PLDatabase.invalidate_caches()
	TestIsraelMint.invalidate()
	assert_true(_details(GeometryIsraeliScopes.cup_breaches()).has(
		"Israel State Cup R1 is not single leg"),
		"a two-leg Israel State Cup round was not reported")
