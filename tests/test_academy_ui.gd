extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_academy_ui_1418")
var CACHE_DIR := TestScratch.dir("cache_academy_ui_1418")
const SEED := 8418
const DATE := "2026-08-20"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_academy_ui_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the academy UI pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(open_ready, "the academy UI pristine was never minted")
	var restored := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(restored, "%s was not restored" % name)
	opened.append(restored)
	return restored


func _youth() -> Dictionary:
	return PLDatabase.row(
		"SELECT id, club_id FROM player WHERE roster = 'academy' ORDER BY id LIMIT 1;")


func test_the_roster_door_forgets_and_reads_empty_ids() -> void:
	var season := _fresh("Roster Edges")
	assert_true(PlayerRoster.available(), "the save lost the roster column")
	assert_false(PlayerRoster.is_academy(""), "an empty id read as academy")
	assert_eq(PlayerRoster.of(""), PlayerRoster.SENIOR, "an empty id lost the senior default")
	var youth := str(_youth()["id"])
	assert_true(PlayerRoster.is_academy(youth), "an academy player did not read as academy")
	PlayerRoster.forget()
	assert_true(PlayerRoster.available(), "forget left the roster door stale")
	assert_eq(PlayerRoster.senior(), " AND roster = 'senior'", "senior filter is wrong")
	assert_eq(PlayerRoster.academy(), " AND roster = 'academy'", "academy filter is wrong")


func test_a_curve_row_and_promote_badge_paint() -> void:
	var season := _fresh("Curve Paint")
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(640.0, 120.0)
	row.show_row({
		"k": "curve", "history": [{"age": 17.0, "ovr": 60}, {"age": 18.0, "ovr": 64}],
		"projection": [{"age": 18.0, "ovr": 64}, {"age": 22.0, "ovr": 72}],
		"current": [18.0, 64], "peak": 24.0, "y_min": 50, "y_max": 80,
		"age_min": 16.0, "age_max": 30.0, "accent": "#4a90d9", "label": "RISING",
	}, false)
	assert_gt(row.get_child_count(), 4, "the curve painted no children")
	row.size = Vector2(640.0, 28.0)
	row.show_row({
		"k": "trow", "cells": ["Kid", "ST", "17", "62", "78", "GROW", ""],
		"widths": [0.3, 0.12, 0.1, 0.1, 0.1, 0.12, 0.16], "text_cols": [0, 1, 5],
		"index": 0, "action": {"text": "PROMOTE", "id": "promote:x", "enabled": true,
			"accent": "#4a90d9"},
	}, false)
	assert_gt(row.get_child_count(), 0, "an enabled promote badge painted nothing")
	row.show_row({
		"k": "trow", "cells": ["Kid", "ST", "15", "50", "70", "GROW", ""],
		"widths": [0.3, 0.12, 0.1, 0.1, 0.1, 0.12, 0.16], "text_cols": [0, 1, 5],
		"index": 1, "action": {"text": "TOO YOUNG", "id": "", "enabled": false,
			"accent": "#4a90d9"},
	}, false)
	row.show_row({
		"k": "trow", "cells": ["Kid"], "widths": [1.0], "text_cols": [0], "index": 2,
		"action": {"text": "", "enabled": true},
	}, false)
	row.queue_free()


func test_the_body_lays_out_a_curve_and_hits_a_promote_action() -> void:
	var season := _fresh("Body Curve")
	var youth := _youth()
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
		[str(youth["id"])])
	var body := WikiBody.new()
	body.size = Vector2(900.0, 700.0)
	add_child(body)
	await get_tree().process_frame
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	body.set_page(page, false)
	var saw_curve := false
	for row in body.rows():
		if str(row.get("k", "")) == "curve":
			saw_curve = true
	assert_true(saw_curve, "the player page laid out no curve row")
	var club_page := WikiModel.page(WikiModel.TEAM, str(youth["club_id"]), "SIMPLIFIED")
	body.set_page(club_page, false)
	var hit := ""
	for row in body.rows():
		if str(row.get("k", "")) != "trow":
			continue
		var action: Dictionary = row.get("action", {})
		if not bool(action.get("enabled", false)):
			continue
		var rect: Rect2 = row["rect"]
		body.scroll_to(maxi(rect.position.y - 40.0, 0.0))
		var local_y := clampf(rect.get_center().y - body.scroll, 1.0, body.size.y - 1.0)
		hit = body.button_id(body.position + Vector2(rect.end.x - 8.0, local_y))
		if hit != "":
			break
	assert_true(str(hit).begins_with("promote:"), "the body missed the promote action")
	assert_eq(body.button_id(body.position + Vector2(-4.0, 10.0)), "",
		"an outside tap still named a door")
	body.queue_free()


func test_promote_confirm_asks_answers_and_cancels() -> void:
	var season := _fresh("Promote Flow")
	var youth := _youth()
	var player_id := str(youth["id"])
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
		[player_id])
	var sheet := ConfirmSheet.new()
	add_child(sheet)
	var host := _PromoteHost.new()
	host.season = season
	add_child(host)
	var flow := WikiPromote.new()
	flow.bind(sheet, host)
	flow.ask("")
	assert_false(flow.is_open(), "an empty promote opened the confirm")
	flow.ask(player_id)
	assert_true(flow.is_open(), "a live promote did not open")
	assert_true(sheet.visible, "the promote sheet is hidden")
	assert_eq(flow.hit(sheet.rect_for("confirm").get_center()), "promote_yes",
		"confirm did not read yes")
	assert_eq(flow.hit(sheet.rect_for("cancel").get_center()), "promote_no",
		"cancel did not read no")
	flow.sync()
	flow.cancel(host)
	assert_false(flow.is_open(), "cancel left the flow open")
	assert_eq(host.refresh_count, 1, "cancel did not refresh")
	flow.ask(player_id)
	flow.answer(host)
	assert_false(flow.is_open(), "answer left the flow open")
	assert_eq(str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;",
		[player_id]).get("roster", "")), "senior", "answer did not promote")
	assert_eq(host.refresh_count, 2, "answer did not refresh")
	flow.clear()
	assert_eq(WikiPromote.new().hit(Vector2.ZERO), "", "an unbound flow named a door")
	sheet.queue_free()
	host.queue_free()


func test_promote_doors_own_input_while_open() -> void:
	var season := _fresh("Promote Doors")
	var youth := _youth()
	var player_id := str(youth["id"])
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
		[player_id])
	var fake := _PromoteHost.new()
	fake.season = season
	add_child(fake)
	var sheet := ConfirmSheet.new()
	add_child(sheet)
	fake.promote = WikiPromote.new()
	fake.promote.bind(sheet, fake)
	var input := WikiScreenInput.new(fake)
	input.click("promote:")
	assert_false(fake.promote.is_open(), "an empty promote door opened")
	input.click("promote:%s" % player_id)
	assert_true(fake.promote.is_open(), "the promote door did not open")
	assert_eq(input.button_at(sheet.rect_for("confirm").get_center()), "promote_yes",
		"an open promote did not own the press")
	input.scroll_by(40.0)
	assert_false(input.tap(Vector2(10, 10)), "an open promote still answered a body tap")
	assert_true(input.key(KEY_ESCAPE), "escape did not own the promote")
	assert_false(fake.promote.is_open(), "escape left the promote open")
	input.click("promote:%s" % player_id)
	assert_true(input.key(KEY_ENTER), "enter did not own the promote")
	assert_false(fake.promote.is_open(), "enter left the promote open")
	assert_eq(str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;",
		[player_id]).get("roster", "")), "senior", "enter did not promote")
	WikiDoors.ask_promote(fake, "")
	WikiDoors.answer_promote(fake, "promote_no")
	assert_true(WikiDoors.press(fake, "dev_view:FAMILY"), "the family door was not claimed")
	assert_eq(Prefs.load_dev_view(), "FAMILY", "the family door did not stick")
	Prefs.save_dev_view("OVERVIEW")
	sheet.queue_free()
	fake.queue_free()


func test_completeness_promotes_academy_before_signing_agents() -> void:
	var season := _fresh("Completeness Promote")
	var club := str(_youth()["club_id"])
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND roster = 'academy';", [club]):
		PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;",
			[str(row["id"])])
	var seniors := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr ASC;",
		[club])
	for i in range(maxi(seniors.size() - 4, 0)):
		var player_id := str(seniors[i]["id"])
		PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
		PLDatabase.execute("UPDATE player_contract SET status = 'expired' WHERE player_id = ? "
			+ "AND status = 'active';", [player_id])
	MarketNeeds.invalidate()
	var need := MarketCompleteness.shortfall(club)
	assert_gt(int(need.get("players", 0)), 0, "the probe club is not short")
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND roster = 'academy';",
		[club]).get("n", 0))
	var signed := MarketCompleteness.ensure_club(club, DATE)
	assert_gt(signed, 0, "completeness filled nobody")
	var after := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND roster = 'academy';",
		[club]).get("n", 0))
	assert_lt(after, before, "completeness did not promote academy youth first")
	assert_eq(MarketCompleteness.ensure_club("", DATE), 0, "an empty club still signed")


func test_the_academy_hub_labels_blocked_rows_and_empty_youth() -> void:
	var season := _fresh("Academy Labels")
	var youth := _youth()
	var club := str(youth["club_id"])
	var out := {"blocks": []}
	WikiTeamAcademy.append_academy(out, "", {})
	assert_eq((out["blocks"] as Array).size(), 0, "an empty club still painted a hub")
	WikiTeamAcademy.append_academy(out, club, {"stub": 1})
	assert_eq((out["blocks"] as Array).size(), 0, "a stub club still painted a hub")
	assert_eq(WikiTeamAcademy._blocked_label({"code": AcademyPromotion.LIST_FULL}), "LIST FULL",
		"list full lost its label")
	assert_eq(WikiTeamAcademy._blocked_label({"code": AcademyPromotion.TOO_YOUNG}), "TOO YOUNG",
		"too young lost its label")
	assert_eq(WikiTeamAcademy._blocked_label({"code": AcademyPromotion.NO_CLUB}), "NO CLUB",
		"no club lost its label")
	assert_eq(WikiTeamAcademy._blocked_label({"code": "other"}), "PROMOTE",
		"an unknown code lost the promote label")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": AcademyPromotion.LIST_FULL}),
		"LIST FULL", "the player page lost LIST FULL")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": AcademyPromotion.NOT_ACADEMY}),
		"NOT ACADEMY", "the player page lost NOT ACADEMY")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": AcademyPromotion.NO_CLUB}),
		"NO CLUB", "the player page lost NO CLUB")
	assert_eq(WikiPlayerDevelopment._blocked_label({"code": "x"}), "PROMOTE",
		"the player page lost the default label")
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE club_id = ? AND roster = 'academy';",
		[club])
	out = {"blocks": []}
	WikiTeamAcademy.append_academy(out, club, {"color": Color.WHITE})
	var kinds: Array = []
	for block in out["blocks"]:
		kinds.append(str(block.get("k", "")))
	assert_has(kinds, "note", "an empty academy lost its note")


func test_the_wiki_screen_binds_a_promote_flow() -> void:
	var season := _fresh("Screen Bind")
	var wiki = load("res://scripts/ui/wiki_screen.gd").new()
	add_child(wiki)
	await get_tree().process_frame
	assert_not_null(wiki.promote, "the screen lost its promote flow")
	assert_true(wiki.promote is WikiPromote, "the promote flow is the wrong type")
	wiki.bind_season(season)
	var youth := _youth()
	wiki.open(WikiModel.PLAYER, str(youth["id"]))
	await get_tree().process_frame
	assert_true(wiki.is_open(), "the player page did not open")
	assert_true(WikiDoors.press(wiki, "dev_view:FAMILY"), "the live family door failed")
	assert_eq(Prefs.load_dev_view(), "FAMILY", "the live family door did not stick")
	Prefs.save_dev_view("OVERVIEW")
	wiki.queue_free()


class _PromoteHost:
	extends Control
	var promote: WikiPromote = null
	var ffp_clear = null
	var season = null
	var interest := _NoInterest.new()
	var sync := _DevSync.new()
	var state := _State.new()
	var body = null
	var buttons: Array = []
	var names := InterestNames.new()
	var strip := WikiPageStrip.new()
	var ui_scale := 1.0
	var drag_from := Vector2(-10000, -10000)
	var touch := false
	var vp := Vector2(1200.0, 800.0)
	var refresh_count := 0

	func refresh() -> void:
		refresh_count += 1

	func design_vp() -> Vector2:
		return vp

	func back() -> void:
		pass

	func close() -> void:
		pass

	func push(_page: String, _id: String) -> void:
		pass

	func current() -> Dictionary:
		return {"page": WikiModel.PLAYER, "id": "x"}

	func current_season():
		return season


class _DevSync:
	extends RefCounted
	func set_dev_view(mode: String) -> bool:
		Prefs.save_dev_view(mode)
		return true

	func set_attr_view(_mode: String) -> bool:
		return false

	func set_currency(_code: String) -> bool:
		return false


class _State:
	extends RefCounted
	signal changed(scope: String)

	func is_open() -> bool:
		return true

	func truncate_to(_i: int) -> void:
		pass


class _NoInterest:
	extends RefCounted
	func click(_id: String) -> bool:
		return false
	func is_open() -> bool:
		return false
	func close() -> void:
		pass
	func tick(_d: float) -> bool:
		return false
