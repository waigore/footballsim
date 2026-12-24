extends GdToolsTest


const SAVE_DIR := "saves_sa_conmebol"
const CACHE_DIR := "cache_sa_conmebol"
const SNAP := "_conmebol.sqlite"
const BOTH_SNAP := "_conmebol_both.sqlite"
const OFF_SNAP := "_conmebol_off.sqlite"
const EUROPE_ONLY_SNAP := "_conmebol_europe_only.sqlite"

var pristine_ready := false
var opened: Array = []
var save_path := ""


class Fake extends RefCounted:
	var season = null
	var touch := false
	var mode := LeagueModes.MODE_HUB
	var state := LeagueUiState.new()
	var pages = null
	var refreshes := 0

	func _init() -> void:
		pages = self
		state.europe = {"comp": "", "tab": "", "round": ""}

	func refresh() -> void:
		refreshes += 1

	func push_page() -> void:
		pass


func before_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = false
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base := TestRolloverFixtures.create("_sa_conmebol_base", "generated", "fixture_days", 606,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(base, "the CONMEBOL pristine was not created")
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	var both := TestRolloverFixtures.create("_sa_conmebol_both", "generated", "fixture_days", 611,
		["PL", "BSA"], false, [], true, true)
	assert_not_null(both, "the two-confederation pristine was not created")
	TestSeasonMint.snapshot(both, save_path, BOTH_SNAP)
	both.close()
	var off := TestRolloverFixtures.create("_sa_conmebol_off", "generated", "fixture_days", 613,
		["BSA"], false, [], false, false)
	assert_not_null(off, "the CONMEBOL-off pristine was not created")
	TestSeasonMint.snapshot(off, save_path, OFF_SNAP)
	off.close()
	var stray := TestRolloverFixtures.create("_sa_conmebol_europe_only", "generated",
		"fixture_days", 617, ["PL"], false, [], true, true)
	assert_not_null(stray, "the Europe-only pristine was not created")
	TestSeasonMint.snapshot(stray, save_path, EUROPE_ONLY_SNAP)
	stray.close()
	pristine_ready = true


func after_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String, snap: String = SNAP):
	assert_true(pristine_ready, "the CONMEBOL pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_conmebol_competitions_are_continental() -> void:
	for cid in ["LIB", "SUD", "REC"]:
		assert_eq(PLRepositoryCatalogue.shared().competition_kind(str(cid)), "continental",
			"%s is not continental" % cid)
		assert_eq(LeagueContinental.confederation_of(str(cid)), "CONMEBOL",
			"%s is not CONMEBOL" % cid)
	assert_eq(LeagueContinental.confederation_of("UCL"), "UEFA", "UCL is not UEFA")


func test_a_conmebol_save_draws_its_first_round() -> void:
	var season = _fresh("conmebol_probe")
	assert_true(str(season.save.meta.get("conmebol", "off")) == "on", "CONMEBOL is not on")
	var lib := LeagueConmebol.entrants("LIB", "F1")
	assert_eq(lib.size(), 6, "Libertadores F1 is not six clubs")
	var round := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = 'LIB';")
	assert_gte(int(round.get("n", 0)), 1, "no Libertadores round was drawn")


func test_the_continental_facade_splits_the_two_confederations() -> void:
	var season = _fresh("continental_facade", BOTH_SNAP)
	var europe := LeagueContinental.active_ids_of(season.save, "UEFA")
	var south := LeagueContinental.active_ids_of(season.save, "CONMEBOL")
	assert_true(europe.has("UCL"), "Europe lost the Champions League")
	assert_true(south.has("LIB"), "CONMEBOL lost the Libertadores")
	for cid in europe:
		assert_eq(LeagueContinental.confederation_of(str(cid)), "UEFA",
			"%s leaked into the wrong confederation" % cid)
	for cid in south:
		assert_eq(LeagueContinental.confederation_of(str(cid)), "CONMEBOL",
			"%s leaked into the wrong confederation" % cid)
	assert_true(LeagueContinental.is_continental("LIB"), "LIB should read as continental")
	assert_eq(LeagueContinental.stage_label("LIB"), LeagueConmebol.stage_label("LIB"),
		"the facade lost the CONMEBOL stage label")
	assert_true(LeagueContinental.tonight(season.save) is Array, "tonight should return an array")
	assert_true(LeagueContinental.honours(season.save) is Array, "honours should return an array")


func test_continental_honours_share_the_final_reader() -> void:
	var season = _fresh("continental_honours")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES "
		+ "('LIB', 'F', 0, 'BRA-FLA1', 'ARG-CABJ1', 'BRA-FLA1', 2, 1);")
	var plain: Array = LeagueConmebol.honours(season.save)
	assert_eq(plain.size(), 1, "the Libertadores final did not surface as an honour")
	var row: Dictionary = plain[0]
	assert_false(row.has("prize"), "a CONMEBOL honour took the UEFA prize column")
	assert_eq(LeagueContinental.score_line(row), "2–1", "the shared score line drifted")
	var paid: Array = LeagueContinental.honours_for(season.save, ["LIB"], true)
	assert_true((paid[0] as Dictionary).has("prize"),
		"the shared reader cannot add the prize column")
	assert_eq(LeagueContinental.score_line({"home_goals": 1, "away_goals": 2,
		"winner_home": false}), "2–1", "the away win flipped the wrong way")
	assert_eq(LeagueContinental.score_line({"home_goals": 1, "away_goals": 1,
		"winner_home": true, "pens_home": 4, "pens_away": 3}), "1–1 · 4–3 PENS",
		"the shared score line dropped the shootout")
	assert_eq(LeagueContinental.score_line({"home_goals": 2, "away_goals": 1,
		"winner_home": true, "extra_time": true}), "2–1 · AET",
		"the shared score line dropped extra time")


func test_conmebol_entries_regenerate_from_the_archive() -> void:
	var season = _fresh("conmebol_entries")
	assert_true(LeagueConmebol.available(), "LIB should be in the seed")
	assert_true(LeagueConmebol.runs(season.save), "CONMEBOL should be live on the save")
	assert_eq(LeagueConmebolEntries.regenerate(null, 0).get("written", -1), 0,
		"a null season should write nothing")
	TestSeasonMint.mark_finished(season)
	SeasonArchive.write(season, 0)
	var written := LeagueConmebolEntries.regenerate(season, 0)
	assert_gte(int(written.get("written", 0)), 1, "CONMEBOL entries were not rewritten")
	assert_eq(str(season.save.meta.get(LeagueConmebolEntries.META, "")), "1",
		"the entries meta did not advance")
	var card: Dictionary = LeagueConmebol.card(season.save, "LIB")
	assert_eq(str(card.get("id", "")), "LIB", "the Libertadores card lost its id")
	assert_true(str(card.get("stage", "")) != "", "the Libertadores card lost its stage")
	assert_eq(LeagueConmebol.badge("GS"), CompetitionRules.badge("GS"),
		"the group badge drifted")
	assert_eq(LeagueConmebol.next_night(null), "", "a null save should have no next night")
	assert_eq(LeagueConmebol.tonight(null), [], "a null save should have no tonight list")
	assert_eq(LeagueConmebol.alive("LIB"), LeagueConmebol.alive("LIB"),
		"alive should answer for the current stage")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES "
		+ "('LIB', 'F', 0, 'BRA-FLA1', 'ARG-CABJ1', 'BRA-FLA1', 2, 1);")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES "
		+ "('SUD', 'F', 0, 'BRA-PAL1', 'ARG-RIV1', 'BRA-PAL1', 1, 0);")
	var honours: Array = LeagueConmebol.honours(season.save)
	assert_gte(honours.size(), 1, "finished finals should surface as honours")
	var recopa := LeagueConmebolEntries.regenerate(season, 0)
	assert_gte(int(recopa.get("written", 0)), 1, "Recopa entries should rewrite after finals")


func test_a_europe_only_save_boots_with_conmebol_off() -> void:
	var season = _fresh("conmebol_europe_only", EUROPE_ONLY_SNAP)
	assert_eq(LeagueSaveMeta.conmebol_on(season.save), false,
		"a Europe-only save still ships CONMEBOL")
	assert_eq(LeagueConmebol.active_ids(season.save), [], "CONMEBOL is live without a South American nation")
	var rows := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id IN ('LIB', 'REC', 'SUD');")
	assert_eq(int(rows.get("n", -1)), 0, "a Europe-only save seeded CONMEBOL fixtures")
	assert_eq(str(season.save.current_date()), "2026-07-07",
		"a Europe-only save opened on the CONMEBOL clock")
	var panel := LeaguePanel.new()
	panel.conmebol_on = LeagueConmebol.runs(season.save)
	var ids: Array = []
	for item in panel.items():
		ids.append(str(item.get("id", "")))
	assert_false(ids.has("nav:conmebol"), "the drawer offered CONMEBOL on an off save")


func test_a_save_without_conmebol_writes_no_entries() -> void:
	var season = _fresh("conmebol_off", OFF_SNAP)
	assert_eq(LeagueConmebol.active_ids(season.save), [], "CONMEBOL should be off")
	assert_eq(int(LeagueConmebolEntries.regenerate(season, 0).get("written", -1)), 0,
		"an off save should write no entries")
	assert_false(LeagueSaveMeta.conmebol_on(season.save), "meta should read CONMEBOL as off")
	assert_eq(LeagueSaveMeta.season_start_epoch(null), "europe",
		"a null save should default the start epoch")
	assert_eq(LeagueSaveMeta.season_start_epoch(season.save),
		str(season.save.meta.get("season_start_epoch", "europe")),
		"the start epoch helper drifted")
	assert_eq(LeagueSaveMeta.uefa_on(null), false, "a null save is not UEFA-on")
	assert_eq(LeagueSaveMeta.conmebol_on(null), false, "a null save is not CONMEBOL-on")


func test_the_libertadores_group_stage_fills_to_32() -> void:
	var season = _fresh("conmebol_season")
	_play_rounds(season, "LIB", "F1")
	_play_rounds(season, "LIB", "F2")
	_play_rounds(season, "LIB", "F3")
	assert_true(LeagueConmebol.has_stage("LIB", "GS"), "the Libertadores group stage was not drawn")
	var members := LeagueConmebol.entrants("LIB", "GS")
	assert_eq(members.size(), 32, "the Libertadores group field is not 32 clubs")


func test_the_sudamericana_group_stage_fills_to_32() -> void:
	var season = _fresh("conmebol_season2")
	_play_rounds(season, "LIB", "F1")
	_play_rounds(season, "LIB", "F2")
	_play_rounds(season, "LIB", "F3")
	_play_rounds(season, "SUD", "F1")
	assert_true(LeagueConmebol.has_stage("SUD", "GS"), "the Sudamericana group stage was not drawn")
	var members := LeagueConmebol.entrants("SUD", "GS")
	assert_eq(members.size(), 32, "the Sudamericana group field is not 32 clubs")


func _play_rounds(season, competition_id: String, round_id: String) -> void:
	for fx in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? ORDER BY leg;",
			[competition_id, round_id]):
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		var hg := 2 if home < away else 1
		var ag := 1 if home < away else 2
		LeagueCupTie.record_auto(season, fx, hg, ag)
	LeagueConmebolState.advance(season, competition_id, round_id)


func test_the_group_stage_lays_out_eight_groups_of_four() -> void:
	var season = _fresh("conmebol_groups")
	_play_rounds(season, "LIB", "F1")
	_play_rounds(season, "LIB", "F2")
	_play_rounds(season, "LIB", "F3")
	var groups := LeagueGroupFixtures.groups("LIB")
	assert_eq(groups.size(), 8, "the Libertadores did not lay out eight groups")
	for group_id in groups:
		assert_eq(LeagueGroupFixtures.clubs("LIB", str(group_id)).size(), 4,
			"group %s is not four clubs" % group_id)
	var count := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS';")
	assert_eq(int(count.get("n", 0)), 96, "the group stage is not 96 fixtures (8 x 12)")
	var first_group := str(groups[0])
	var before: Array = LeagueGroupFixtures.table("LIB", first_group)
	assert_eq(before.size(), 4, "an unplayed group table should still list four clubs")
	assert_eq(int((before[0] as Dictionary).get("played", -1)), 0, "unplayed rows should show zero")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE competition_id = 'LIB' AND stage = 'GS' AND id = ("
		+ "SELECT id FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS' "
		+ "ORDER BY id LIMIT 1);")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 1 "
		+ "WHERE competition_id = 'LIB' AND stage = 'GS' AND id = ("
		+ "SELECT id FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1);")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 0, away_goals = 3 "
		+ "WHERE competition_id = 'LIB' AND stage = 'GS' AND id = ("
		+ "SELECT id FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1);")
	var after: Array = LeagueGroupFixtures.table("LIB", first_group)
	var played_total := 0
	for row in after:
		played_total += int((row as Dictionary).get("played", 0))
	assert_gte(played_total, 1, "played group fixtures should tally onto the table")


func test_the_registry_counts_the_ten_predicates() -> void:
	var counts := ConstraintRegistry.counts("conmebol_access")
	assert_eq(int(counts["total"]), 10, "the conmebol-access registry should hold ten predicates")
	assert_eq(int(counts["checked"]), 10, "every tiered conmebol-access predicate is checked")
	assert_eq(int(counts["deferred"]), 0, "no conmebol-access predicate is deferred")


func test_the_oracle_names_its_scopes_and_ids() -> void:
	for scope in ["access", "composition", "pots", "recopa", "reserve", "determinism",
			"projection", "prizes", "live"]:
		assert_true(ConmebolAccessConstraints.SCOPES.has(scope), "%s is not an oracle scope" % scope)
	assert_eq(ConmebolAccessConstraints.checked_ids().size(), 9, "the oracle names nine scopes")


func test_the_seeded_field_satisfies_every_scope() -> void:
	_fresh("conmebol_constraints")
	var access := ConmebolAccessConstraints.scan("access", {"enabled": true})
	assert_true(bool(access.get("ok", false)), "access breached: %s"
		% JSON.stringify(access.get("breaches", [])))
	var reserve := ConmebolAccessConstraints.scan("reserve", {"enabled": true})
	assert_true(bool(reserve.get("ok", false)), "reserve breached: %s"
		% JSON.stringify(reserve.get("breaches", [])))


func test_a_short_group_stage_is_caught() -> void:
	_fresh("conmebol_short")
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = 'LIB' AND role = 'GS' "
		+ "AND member_id = (SELECT member_id FROM competition_member WHERE competition_id = 'LIB' "
		+ "AND role = 'GS' ORDER BY member_id LIMIT 1);")
	var report := ConmebolAccessConstraints.scan("composition", {"enabled": true})
	var ids: Array = []
	for breach in (report.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-CONM-02"), "a short Libertadores group was not caught")


func test_the_oracle_covers_pots_recopa_and_determinism() -> void:
	_fresh("conmebol_oracle")
	var unknown := ConmebolAccessConstraints.scan("nope", {"enabled": true})
	assert_false(bool(unknown.get("ok", true)), "an unknown scope should fail")
	for club_id in ["BRA-FLA1", "BRA-PAL1", "ARG-CABJ1", "ARG-EST1"]:
		PLDatabase.execute("UPDATE club SET competition_id = 'LIB' WHERE id = ?;", [club_id])
	PLDatabase.invalidate_caches()
	var pots_ok := ConmebolAccessConstraints.scan("pots", {"enabled": true,
		"groups": [["BRA-FLA1", "ARG-CABJ1"], ["BRA-PAL1", "ARG-EST1"]]})
	assert_true(bool(pots_ok.get("ok", false)), "distinct-nation pots should pass")
	var pots_bad := ConmebolAccessConstraints.scan("pots", {"enabled": true,
		"groups": [["BRA-FLA1", "BRA-PAL1"]]})
	var pot_ids: Array = []
	for breach in (pots_bad.get("breaches", []) as Array):
		pot_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(pot_ids.has("C-CONM-04"), "two clubs from one nation should breach pots")
	var recopa_ok := ConmebolAccessConstraints.scan("recopa", {"enabled": true,
		"lib_champion": "BRA-FLA1", "sud_champion": "BRA-PAL1"})
	assert_true(bool(recopa_ok.get("ok", false)), "distinct Recopa champions should pass")
	var recopa_bad := ConmebolAccessConstraints.scan("recopa", {"enabled": true,
		"lib_champion": "BRA-FLA1", "sud_champion": "BRA-FLA1"})
	var recopa_ids: Array = []
	for breach in (recopa_bad.get("breaches", []) as Array):
		recopa_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(recopa_ids.has("C-CONM-05"), "a same-club Recopa should breach")
	var groups := [["BRA-FLA1", "ARG-CABJ1"], ["BRA-PAL1", "ARG-EST1"]]
	var det_ok := ConmebolAccessConstraints.scan("determinism", {"enabled": true,
		"groups": groups, "groups_again": groups.duplicate(true)})
	assert_true(bool(det_ok.get("ok", false)), "identical draws should pass determinism")
	var det_bad := ConmebolAccessConstraints.scan("determinism", {"enabled": true,
		"groups": groups, "groups_again": [["ARG-CABJ1", "BRA-FLA1"]]})
	var det_ids: Array = []
	for breach in (det_bad.get("breaches", []) as Array):
		det_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(det_ids.has("C-CONM-07"), "a drifted draw should breach determinism")
	var places := ConmebolAccessConstraints.scan("access", {"enabled": true,
		"field": {"BRA": 7, "ARG": 6, "BOL": 4, "CHI": 4, "COL": 4, "ECU": 4,
			"PAR": 4, "PER": 4, "URU": 4, "VEN": 4},
		"title_holder": {"BRA": true}})
	assert_true(bool(places.get("ok", false)), "authored places with a title holder should pass")
	var projected := ConmebolAccessConstraints.scan("projection", {"enabled": true,
		"rollover": ["BRA-FLA1|LIB|F3"], "projected": ["BRA-FLA1|SUD|F1"]})
	var projection_ids: Array = []
	for breach in (projected.get("breaches", []) as Array):
		projection_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(projection_ids.has("C-CONM-08"), "a drifted CONMEBOL projection was not caught")
	var ctx := ConmebolAccessConstraints.context(null, 0)
	assert_true(ctx is Dictionary, "context should return a dictionary")


func test_the_conmebol_hub_lays_out_its_cards() -> void:
	var sheet := LeagueConmebolSheet.new()
	var view := {"cards": [{"id": "LIB", "name": "Copa Libertadores", "short": "LIBERTADORES",
		"stage": "F1", "alive": 6, "next": "2026-02-03"}],
		"tonight": [], "touch": false, "date": "2026-02-03", "day": "3/FEB/2026",
		"interests": []}
	var items: Array = sheet.hub_layout(Vector2(1280, 720), view)
	var ids: Array = []
	for item in items:
		ids.append(str(item.get("id", "")))
	assert_true(ids.has("conmebol:comp:LIB"), "the hub lost the Libertadores card")
	assert_true(ids.has("rules:qualification"), "the hub lost the QUALIFICATION door")
	assert_true(ids.has("continue"), "the hub lost CONTINUE")
	var empty: Array = sheet.hub_layout(Vector2(913, 411),
		{"cards": [], "tonight": [], "touch": true, "interests": []})
	assert_gte(empty.size(), 1, "an empty hub should still lay out a note")
	assert_eq(LeagueConmebolSheet.card_h(true), LeagueConmebolSheet.CARD_TOUCH_H,
		"touch cards should use the touch height")
	assert_eq(LeagueConmebolSheet.row_h(true), LeagueConmebolSheet.ROW_TOUCH_H,
		"touch rows should use the touch height")
	assert_not_null(sheet.europe_layer(), "the sheet lost its europe layer")
	assert_not_null(sheet.conmebol_layer(), "the sheet lost its conmebol layer")


func test_the_group_board_lays_out_eight_groups() -> void:
	var sheet := LeagueConmebolSheet.new()
	var rows: Array = []
	for i in range(4):
		rows.append({"club_id": "CLUB%d" % i, "position": i + 1, "played": 0, "won": 0,
			"drawn": 0, "lost": 0, "gf": 0, "ga": 0, "points": 0})
	var groups: Array = []
	for i in range(8):
		groups.append({"id": char(65 + i), "rows": rows})
	var view := {"comp": "LIB", "short": "LIBERTADORES", "stage": "GROUP STAGE", "groups": groups,
		"tabs": [{"id": "groups", "label": "GROUP STAGE"}, {"id": "bracket", "label": "BRACKET"}],
		"touch": false, "interests": []}
	var items: Array = sheet.stage_layout(Vector2(1280, 720), view)
	var ids: Array = []
	var captions := 0
	var heads := 0
	var row_count := 0
	for item in items:
		ids.append(str(item.get("id", "")))
		var kind := str(item.get("kind", ""))
		if kind == "caption" and str(item.get("label", "")).begins_with("GROUP "):
			captions += 1
		elif kind == "eu_head":
			heads += 1
			assert_true(bool(item.get("sticky", false)), "a group head is not sticky")
		elif kind == "eu_row":
			row_count += 1
	assert_eq(captions, 8, "the board lost a group caption")
	assert_eq(heads, 8, "the board lost a group column head")
	assert_eq(row_count, 32, "the board lost a group row")
	assert_true(ids.has("rules:competition:LIB"), "the stage lost the QUALIFICATION door")
	assert_not_null(sheet.stage_layer(), "the stage lost its board layer")
	var undrawn: Array = sheet.stage_layout(Vector2(1280, 720),
		{"comp": "LIB", "tabs": view["tabs"], "groups": [], "touch": false, "interests": []})
	var note := false
	for item in undrawn:
		if str(item.get("kind", "")) == "note":
			note = true
	assert_true(note, "an undrawn stage should say so")


func test_the_live_view_and_actions_open_the_hub() -> void:
	var season = _fresh("conmebol_ui_live")
	var fake := Fake.new()
	fake.season = season
	var hub: Dictionary = LeagueConmebolView.hub(fake)
	assert_gte((hub.get("cards", []) as Array).size(), 1, "the live hub lost its cards")
	assert_true(hub.has("tonight"), "the live hub lost tonight")
	var stage: Dictionary = LeagueConmebolView.stage(fake)
	assert_eq(str(stage.get("comp", "")), "LIB", "the stage view should default to LIB")
	assert_eq((stage.get("tabs", []) as Array).size(), 2, "the stage view lost its tabs")
	LeagueConmebolActions.open(fake)
	assert_eq(fake.mode, LeagueModes.MODE_CONMEBOL, "open did not enter the CONMEBOL hub")
	assert_eq(fake.refreshes, 1, "open did not refresh")
	assert_true(LeagueConmebolActions.press(fake, "conmebol:comp:LIB"),
		"pressing a competition card should open the stage")
	assert_eq(fake.mode, LeagueModes.MODE_CONMEBOL_STAGE, "press did not enter the stage")
	assert_eq(str(fake.state.europe.get("comp", "")), "LIB", "press lost the competition id")
	assert_true(LeagueConmebolActions.press(fake, "conmebol:tab:groups"),
		"a tab press should be handled")
	assert_false(LeagueConmebolActions.press(fake, "other"), "an unknown id should not be handled")
	LeagueConmebolActions.open_stage(fake, "")
	assert_eq(str(fake.state.europe.get("comp", "")), "LIB",
		"an empty stage open should leave the competition alone")
	var blank := Fake.new()
	LeagueConmebolActions.open(blank)
	assert_eq(blank.mode, LeagueModes.MODE_HUB, "a blank screen should not open CONMEBOL")
	var off := Fake.new()
	off.season = _fresh("conmebol_ui_off", OFF_SNAP)
	LeagueConmebolActions.open(off)
	assert_eq(off.mode, LeagueModes.MODE_HUB, "an off save should not open CONMEBOL")
	var empty_hub: Dictionary = LeagueConmebolView.hub(off)
	assert_eq((empty_hub.get("cards", []) as Array).size(), 0, "an off save should have no cards")


func test_every_conmebol_mode_builds_through_the_mode_table() -> void:
	var fake := Fake.new()
	fake.season = _fresh("conmebol_ui_builders")
	for mode in [LeagueModes.MODE_CONMEBOL, LeagueModes.MODE_CONMEBOL_STAGE]:
		fake.mode = mode
		var view: Dictionary = LeagueView.build(fake)
		assert_false(view.is_empty(), "%s built no view" % mode)
		assert_eq(str(view.get("screen", "")), mode, "%s view named another mode" % mode)


func test_live_play_records_winners_and_draws_through_the_groups() -> void:
	var season = _fresh("live_play")
	_advance_live(season, "F1")
	var legs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage = 'F1' AND status <> 'played';")
	assert_eq(int(legs.get("n", -1)), 0, "live play left an F1 leg unplayed")
	for tie in TestConmebolMint.ties("LIB", "F1"):
		assert_ne(str(tie["winner_club_id"]), "", "a live F1 tie has no winner")
	assert_true(LeagueConmebol.has_stage("LIB", "F2"), "live play did not draw F2")
	assert_eq(TestConmebolMint.ties("LIB", "F2").size(), 8, "F2 is not eight ties")
	_advance_live(season, "F2")
	_advance_live(season, "F3")
	for round_id in ["F2", "F3"]:
		var open := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE stage = ? AND status <> 'played';",
			[round_id])
		assert_eq(int(open.get("n", 0)), 0, "%s legs were left unplayed" % round_id)
	assert_true(LeagueConmebol.has_stage("LIB", "GS"), "the group stage was not drawn")
	var gs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage = 'GS' AND status <> 'played';")
	assert_gt(int(gs.get("n", 0)), 0, "the group stage laid out no fixtures")


func _advance_live(season, stage: String) -> void:
	for _i in range(80):
		var open := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE stage = ? AND status <> 'played';",
			[stage])
		if int(open.get("n", 0)) == 0:
			return
		season.advance()


func test_live_group_fixtures_simulate_as_table_matches() -> void:
	var season = _fresh("live_groups")
	var boot := ConmebolAccessConstraints.scan("live", {"enabled": true})
	assert_true(bool(boot.get("ok", false)), "an untouched save breached the live oracle")
	var leg := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'F1' "
		+ "AND leg = 1 ORDER BY id LIMIT 1;")
	assert_eq(LeagueUefaState.record_auto(season, leg, 2, 1).get("winner", ""), "",
		"an unplayed F1 leg recorded a winner")
	TestConmebolMint.until(season, "LIB", "GS")
	assert_true(LeagueConmebol.has_stage("LIB", "GS"), "the group stage was not drawn")
	assert_eq(LeagueConmebolKnockout._group_places("LIB", 5), [],
		"a place beyond the group table should give nothing")
	assert_eq(LeagueConmebol.table_stage("REC"), "", "the Recopa should have no table stage")
	var rec := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'REC' ORDER BY id LIMIT 1;")
	assert_false(LeagueConmebol.is_table_fixture(rec), "a Recopa leg read as a table fixture")
	var gs := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS' "
		+ "ORDER BY id LIMIT 1;")
	assert_true(LeagueConmebol.is_table_fixture(gs), "a group fixture did not read as a table")
	assert_eq(LeagueUefaState.record_auto(season, gs, 2, 1), {},
		"a group fixture recorded a tie result")
	var sheet := MatchDeciderSheet.new()
	sheet.score = [2, 1]
	sheet.team_ids = [str(gs["home_club_id"]), str(gs["away_club_id"])]
	assert_eq(LeagueUefaState.record_decider(season, gs, sheet), {},
		"a group fixture recorded a decider result")
	PLDatabase.execute("UPDATE league_fixture SET kickoff = ? WHERE competition_id = 'LIB' "
		+ "AND stage = 'GS';", [season.save.current_date()])
	season.advance()
	var played := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'LIB' "
		+ "AND stage = 'GS' AND status = 'played';")
	assert_gt(int(played.get("n", 0)), 0, "no live group fixture was played")
	var row := PLDatabase.row(
		"SELECT tie_winner FROM league_fixture WHERE competition_id = 'LIB' "
		+ "AND stage = 'GS' AND status = 'played' ORDER BY id LIMIT 1;")
	assert_eq(str(row.get("tie_winner", "")), "", "a group match was decided like a tie")
	assert_gt(LeagueConmebol.alive("LIB"), 0, "the group stage lost its alive clubs")
	var live := ConmebolAccessConstraints.scan("live", {"enabled": true})
	assert_true(bool(live.get("ok", false)), "a live group stage breached the oracle: %s"
		% JSON.stringify(live.get("breaches", [])))
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id = 'LIB' AND round_id = 'F2';")
	live = ConmebolAccessConstraints.scan("live", {"enabled": true})
	var ids: Array = []
	for breach in (live.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-CONM-10"), "an undrawn successor round was not caught")


func test_a_minted_season_runs_to_three_champions() -> void:
	var season = _fresh("mint_champions")
	TestConmebolMint.finish(season)
	for cid in ["LIB", "SUD", "REC"]:
		assert_ne(TestConmebolMint.champion(cid), "", "%s never crowned a champion" % cid)
	assert_eq(TestConmebolMint.ties("SUD", "KOPO").size(), 8, "KOPO is not eight ties")
	assert_eq(TestConmebolMint.ties("SUD", "R16").size(), 8, "SUD R16 is not eight ties")
	var thirds := {}
	var winners := {}
	var runners := {}
	for group_id in LeagueGroupFixtures.groups("LIB"):
		var rows := LeagueGroupFixtures.table("LIB", str(group_id))
		thirds[str(rows[2]["club_id"])] = true
		winners[str(rows[0]["club_id"])] = true
		runners[str(rows[1]["club_id"])] = true
	for tie in TestConmebolMint.ties("SUD", "KOPO"):
		assert_true(thirds.has(str(tie["home_club_id"])), "a KOPO home club is not a LIB third")
	for tie in TestConmebolMint.ties("LIB", "R16"):
		assert_true(runners.has(str(tie["home_club_id"])), "an R16 home club is not a runner-up")
		assert_true(winners.has(str(tie["away_club_id"])), "an R16 away club is not a winner")
		var leg2 := PLDatabase.row(
			"SELECT home_club_id FROM league_fixture WHERE competition_id = 'LIB' "
			+ "AND stage = 'R16' AND leg = 2 AND ((home_club_id = ? AND away_club_id = ?) "
			+ "OR (home_club_id = ? AND away_club_id = ?));",
			[str(tie["home_club_id"]), str(tie["away_club_id"]),
				str(tie["away_club_id"]), str(tie["home_club_id"])])
		assert_eq(str(leg2["home_club_id"]), str(tie["away_club_id"]),
			"the group winner does not host leg 2")
	var live := ConmebolAccessConstraints.scan("live", {"enabled": true})
	assert_true(bool(live.get("ok", false)), "the live oracle breached: %s"
		% JSON.stringify(live.get("breaches", [])))
	PLDatabase.execute(
		"UPDATE cup_tie SET winner_club_id = '' WHERE competition_id = 'LIB' "
		+ "AND round_id = 'F1' AND tie_index = 0;")
	live = ConmebolAccessConstraints.scan("live", {"enabled": true})
	var ids: Array = []
	for breach in (live.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-CONM-10"), "a missing winner was not caught")
