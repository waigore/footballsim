extends GdToolsTest


const TEAM_ORDER := ["OVERVIEW", "SQUAD", "LISTS", "TRANSFERS", "NETWORK", "MATCHES"]
const PLAYER_ORDER := ["PROFILE", "STATS", "CONTRACT", "HISTORY"]
const LEAGUE_ORDER := ["TABLE", "LEADERS", "CLUBS", "RESULTS"]
const CUP_ORDER := ["DRAW", "BRACKET", "FIXTURES", "RESULTS"]
const MANAGER_ORDER := ["PROFILE", "CAREER", "SPELLS", "HONOURS"]


func _sec(text: String) -> Dictionary:
	return {"k": "section", "text": text}


func _note(text: String) -> Dictionary:
	return {"k": "note", "text": text}


func _block(kind: String, marker: String) -> Dictionary:
	return {"k": kind, "text": marker, "marker": marker}


func _page(kind: String, blocks: Array) -> Dictionary:
	return {"page": kind, "blocks": blocks}


func _ids(tabs: Array) -> Array:
	var out: Array = []
	for raw in tabs:
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _markers(page: Dictionary, tab: String) -> Array:
	var out: Array = []
	for raw in WikiTabs.blocks_for(page, tab):
		var block: Dictionary = raw
		out.append(str(block.get("marker", block.get("text", block.get("k", "")))))
	return out


func test_tab_filtering_keeps_table_sort_metadata() -> void:
	var table := {
		"k": "table", "table_id": "league.table", "col_ids": ["pts"],
		"sortable": [true], "sort_col": "pts", "sort_dir": "desc",
		"rows": [{"cells": ["1"], "sort_keys": [90]}],
	}
	var page := _page("league", [_sec("LEAGUE TABLE"), table, _block("table", "LATEST RESULTS")])
	var found := {}
	for raw in WikiTabs.blocks_for(page, "TABLE"):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "table":
			found = block
			break
	assert_eq(found, table, "tab filtering stripped a table's sort metadata")


func test_the_breakpoint_and_orders_match_the_accepted_design() -> void:
	assert_true(WikiTabs.desktop(Vector2(720.0, 620.0)), "720x620 did not count as desktop")
	assert_false(WikiTabs.desktop(Vector2(719.0, 900.0)), "a narrow window counted as desktop")
	assert_false(WikiTabs.desktop(Vector2(1600.0, 619.0)), "a compact window counted as desktop")
	assert_eq(WikiTabs.order_for("team"), TEAM_ORDER, "the club tab order moved")
	assert_eq(WikiTabs.order_for("player"), PLAYER_ORDER, "the player tab order moved")
	assert_eq(WikiTabs.order_for("league"), LEAGUE_ORDER, "the league tab order moved")
	assert_eq(WikiTabs.order_for("cup"), CUP_ORDER, "the cup tab order moved")
	assert_eq(WikiTabs.order_for("manager"), MANAGER_ORDER, "the manager tab order moved")


func test_club_blocks_map_into_the_six_tabs() -> void:
	var page := _page("team", [
		_block("chips", "COMP_STRIP"), _block("chips", "MANAGER_CHIP"),
		_sec("SEASON  ·  IN PLAY"), _block("kv", "SUMMARY"),
		_sec("HONOURS"), _block("kv", "HONOURS_KV"),
		_sec("FINANCES"), _block("kv", "FINANCE_KV"),
		_sec("UEFA COEFFICIENT"), _block("kv", "COEFF"),
		_sec("POSITION  ·  12 FIXTURE DAYS"), _block("spark", "RACE"),
		_sec("TACTICAL PROFILE"), _block("bars", "TACTICS"),
		_sec("SQUAD"), _block("kv", "REGISTERED"), _note("PROJECTION"),
		_block("door", "COLUMNS"), _block("table", "SQUAD_TABLE"),
		_sec("ACADEMY  ·  5 YOUTH"), _block("table", "YOUTH_TABLE"),
		_sec("CHAMPIONS LEAGUE LIST  ·  18 / 25"), _block("table", "UEFA_TABLE"),
		_sec("TRANSFERS"), _block("table", "TRANSFER_TABLE"),
		_sec("LIVE INTEREST"), _block("table", "WARS_TABLE"),
		_sec("NETWORK  ·  ACTIVE LINKS (1)"), _block("table", "LINKS"),
		_sec("PIPELINE FLOW  ·  LAST 3 SEASONS"), _block("table", "FLOW"),
		_sec("RESULTS  ·  SNAPSHOT"), _block("table", "RESULTS_TABLE"),
		_sec("NEXT FIXTURES  ·  SNAPSHOT"), _block("table", "NEXT_TABLE"),
		_sec("SEASON SCORERS"), _block("table", "SCORERS_TABLE"),
		_sec("IN FOOTBALLSIM  ·  RECORD"), _block("kv", "RECORD"), _note("TAIL_NOTE"),
	])
	var tabs := WikiTabs.tabs_for(page)
	assert_eq(_ids(tabs), TEAM_ORDER, "the club tabs dropped or reordered a group")
	assert_eq(_markers(page, "OVERVIEW")[0], "COMP_STRIP", "the competition chips left OVERVIEW")
	assert_eq(_markers(page, "OVERVIEW")[1], "MANAGER_CHIP", "the manager chip left OVERVIEW")
	for marker in ["SUMMARY", "HONOURS_KV", "FINANCE_KV", "COEFF", "RACE", "TACTICS"]:
		assert_in(marker, _markers(page, "OVERVIEW"), "%s left OVERVIEW" % marker)
	for marker in ["REGISTERED", "PROJECTION", "COLUMNS", "SQUAD_TABLE", "YOUTH_TABLE"]:
		assert_in(marker, _markers(page, "SQUAD"), "%s left SQUAD" % marker)
	assert_in("UEFA_TABLE", _markers(page, "LISTS"), "the UEFA list left LISTS")
	for marker in ["TRANSFER_TABLE", "WARS_TABLE"]:
		assert_in(marker, _markers(page, "TRANSFERS"), "%s left TRANSFERS" % marker)
	for marker in ["LINKS", "FLOW"]:
		assert_in(marker, _markers(page, "NETWORK"), "%s left NETWORK" % marker)
	for marker in ["RESULTS_TABLE", "NEXT_TABLE", "SCORERS_TABLE", "RECORD", "TAIL_NOTE"]:
		assert_in(marker, _markers(page, "MATCHES"), "%s left MATCHES" % marker)


func test_player_and_manager_tabs_keep_trailing_chips_in_profile() -> void:
	var player := _page("player", [
		_block("kv", "SUMMARY"), _sec("ATTRIBUTES"), _block("door", "ATTR_DOOR"),
		_sec("CARD"), _block("kv", "CARD_KV"),
		_sec("DEVELOPMENT"), _block("curve", "CURVE"),
		_sec("CONTRACT"), _block("kv", "CONTRACT_KV"), _note("REPAIR"),
		_sec("VALUE"), _block("kv", "VALUE_KV"),
		_sec("FORM"), _block("kv", "FORM_KV"),
		_sec("SEASON  ·  2026-27"), _block("kv", "SEASON_KV"),
		_sec("CAREER"), _block("kv", "CAREER_KV"),
		_sec("IN FOOTBALLSIM  ·  MATCH BY MATCH"), _block("table", "LOG"),
		_sec("CAREER BY CLUB"), _block("table", "CLUB_LINES"),
		_sec("TRANSFER HISTORY"), _block("table", "SPELLS"), _note("HISTORY_TAIL"),
		_sec("MATCH BY MATCH"), _block("table", "LIVE_LOG"),
		_block("chips", "CLUB_CHIP"), _block("chips", "COMP_CHIP"),
	])
	var tabs := WikiTabs.tabs_for(player)
	assert_eq(_ids(tabs), PLAYER_ORDER, "the player tabs dropped or reordered a group")
	for marker in ["SUMMARY", "ATTR_DOOR", "CARD_KV", "CURVE", "CLUB_CHIP",
			"COMP_CHIP"]:
		assert_in(marker, _markers(player, "PROFILE"), "%s left PROFILE" % marker)
	assert_eq(WikiTabs.section_tab("player", "EXAMPLE CURVES", "DEVELOPMENT"), "DEVELOPMENT",
		"the obsolete EXAMPLE CURVES tab rule survived")
	for marker in ["FORM_KV", "SEASON_KV", "CAREER_KV", "LOG", "LIVE_LOG"]:
		assert_in(marker, _markers(player, "STATS"), "%s left STATS" % marker)
	for marker in ["CONTRACT_KV", "REPAIR", "VALUE_KV"]:
		assert_in(marker, _markers(player, "CONTRACT"), "%s left CONTRACT" % marker)
	for marker in ["CLUB_LINES", "SPELLS", "HISTORY_TAIL"]:
		assert_in(marker, _markers(player, "HISTORY"), "%s left HISTORY" % marker)
	var manager := _page("manager", [
		_block("chips", "CLUB_CHIP"), _block("kv", "IDENTITY"),
		_sec("TEMPERAMENT"), _block("bars", "BARS"), _note("TRAIT"),
		_sec("PREFERRED LEVERS"), _note("LEVERS"),
		_sec("CAREER"), _block("kv", "CAREER_KV"),
		_sec("SPELLS"), _block("table", "SPELLS_TABLE"),
		_sec("HONOURS"), _note("HONOURS_NOTE"), _block("chips", "TRAIL_CHIP"),
	])
	assert_eq(_ids(WikiTabs.tabs_for(manager)), MANAGER_ORDER,
		"the manager tabs dropped or reordered a group")
	for marker in ["CLUB_CHIP", "IDENTITY", "BARS", "TRAIT", "LEVERS", "TRAIL_CHIP"]:
		assert_in(marker, _markers(manager, "PROFILE"), "%s left the manager PROFILE" % marker)
	assert_in("CAREER_KV", _markers(manager, "CAREER"), "the manager career left CAREER")
	assert_in("SPELLS_TABLE", _markers(manager, "SPELLS"), "the spells left SPELLS")
	assert_in("HONOURS_NOTE", _markers(manager, "HONOURS"), "the honours left HONOURS")


func test_league_and_cup_keep_the_competition_index_in_the_first_tab() -> void:
	var league := _page("league", [
		_block("chips", "COMPETITION_INDEX"),
		_sec("LEAGUE TABLE"), _block("table", "TABLE"),
		_sec("PREMIERS AND CHAMPIONS"), _block("table", "FINALS"),
		_sec("TOP SCORERS  ·  SNAPSHOT"), _block("table", "SCORERS"),
		_sec("CLUB INDEX"), _block("chips", "CLUB_CHIPS"),
		_sec("LATEST RESULTS  ·  SNAPSHOT"), _block("table", "RESULTS"),
		_sec("FOOTBALLSIM  ·  IN-SIM SCORERS"), _block("table", "SIM_SCORERS"),
		_note("TRAIL"),
	])
	var tabs := WikiTabs.tabs_for(league)
	assert_eq(_ids(tabs), LEAGUE_ORDER, "the league tabs dropped or reordered a group")
	var table_blocks := _markers(league, "TABLE")
	assert_eq(table_blocks[0], "COMPETITION_INDEX", "the competition index left the first tab")
	for marker in ["TABLE", "FINALS"]:
		assert_in(marker, table_blocks, "%s left TABLE" % marker)
	for marker in ["SCORERS", "SIM_SCORERS", "TRAIL"]:
		assert_in(marker, _markers(league, "LEADERS"), "%s left LEADERS" % marker)
	assert_in("CLUB_CHIPS", _markers(league, "CLUBS"), "the club index left CLUBS")
	assert_in("RESULTS", _markers(league, "RESULTS"), "the results left RESULTS")
	var snapshot := _page("league", [
		_block("chips", "COMPETITION_INDEX"), _sec("LEAGUE TABLE"), _block("table", "TABLE"),
		_sec("LATEST RESULTS  ·  SNAPSHOT"), _block("table", "RESULTS"), _note("TRAIL"),
	])
	assert_eq(_ids(WikiTabs.tabs_for(snapshot)), ["TABLE", "RESULTS"],
		"empty league tabs were not omitted")
	assert_in("TRAIL", _markers(snapshot, "RESULTS"), "a trailing note missed the last tab")
	var cup := _page("cup", [
		_block("chips", "CUP_INDEX"), _block("kv", "FACTS"),
		_sec("THE DRAW"), _note("DRAW_NOTE"),
		_sec("BRACKET"), _sec("ROUND 1  ·  12/8/2026"), _block("table", "R1"),
		_sec("ROUND 2  ·  1/9/2026"), _block("table", "R2"),
		_sec("FIXTURES AHEAD"), _block("table", "FIXTURES"),
		_sec("LATEST RESULTS"), _block("table", "RESULTS"), _note("TAIL"),
	])
	assert_eq(_ids(WikiTabs.tabs_for(cup)), CUP_ORDER, "the cup tabs dropped or reordered a group")
	var draw_blocks := _markers(cup, "DRAW")
	assert_eq(draw_blocks[0], "CUP_INDEX", "the cup competition index left DRAW")
	assert_in("FACTS", draw_blocks, "the cup facts left DRAW")
	assert_in("DRAW_NOTE", draw_blocks, "the draw note left DRAW")
	for marker in ["R1", "R2"]:
		assert_in(marker, _markers(cup, "BRACKET"), "%s left BRACKET" % marker)
	assert_in("FIXTURES", _markers(cup, "FIXTURES"), "the fixtures left FIXTURES")
	for marker in ["RESULTS", "TAIL"]:
		assert_in(marker, _markers(cup, "RESULTS"), "%s left RESULTS" % marker)


func test_the_default_tab_follows_the_first_visible_section_or_first_tab() -> void:
	var page := _page("team", [
		_block("chips", "COMP"), _sec("RESULTS  ·  SNAPSHOT"), _block("table", "RESULTS"),
		_sec("SQUAD"), _block("table", "SQUAD_TABLE"),
	])
	var tabs := WikiTabs.tabs_for(page)
	assert_eq(_ids(tabs), ["OVERVIEW", "SQUAD", "MATCHES"],
		"synthetic club tabs omitted or ordered wrongly")
	assert_eq(WikiTabs.active_for(page, "", true), "MATCHES",
		"the default tab did not follow the first visible section")
	assert_eq(WikiTabs.active_for(page, "SQUAD", true), "SQUAD",
		"a remembered tab was not honoured")
	assert_eq(WikiTabs.active_for(page, "NOPE", true), "MATCHES",
		"an unknown remembered tab did not fall back")
	assert_eq(WikiTabs.active_for(page, "SQUAD", false), "",
		"a phone layout claimed a desktop tab")
	var only := _page("team", [_sec("SQUAD"), _block("table", "SQUAD_TABLE")])
	assert_eq(_ids(WikiTabs.tabs_for(only)), ["SQUAD"], "a one-tab page kept empty tabs")
	assert_eq(WikiTabs.active_for(only, "", true), "", "a one-tab page drew a tab bar")
	var first_section := _page("team", [
		_sec("RESULTS  ·  SNAPSHOT"), _block("table", "RESULTS"),
		_sec("SQUAD"), _block("table", "SQUAD_TABLE"),
	])
	assert_eq(WikiTabs.active_for(first_section, "", true), "MATCHES",
		"the default tab did not follow the first visible section")
	assert_eq(_markers(first_section, ""), ["RESULTS  ·  SNAPSHOT", "RESULTS",
		"SQUAD", "SQUAD_TABLE"], "an empty tab id did not keep the full block list")
