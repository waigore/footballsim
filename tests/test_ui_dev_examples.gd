extends GdToolsTest


const CLUB := "ENG-MUN1"
const SCROLLER_VP := 4.0

var wiki: Control = null


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_ui_dev_examples")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	wiki = Control.new()
	wiki.set_script(load("res://scripts/ui/wiki_screen.gd"))
	wiki.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wiki)
	await get_tree().process_frame
	_widen()


func after_all() -> void:
	if is_instance_valid(wiki):
		wiki.queue_free()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _widen() -> void:
	wiki.ui_scale = 1.0
	wiki.touch = false


func _example_titles(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(str((raw as Dictionary).get("title", "")))
	return out


func test_the_dialog_layout_is_two_by_two_on_desktop() -> void:
	var wide := DevExamplesSheet.build_layout(Vector2(1600.0, 906.0), false)
	assert_false(bool(wide["compact"]), "a desktop viewport read compact")
	assert_eq(int(wide["cols"]), 2, "the desktop grid is not two columns")
	var panel: Rect2 = wide["panel"]
	assert_almost_eq(panel.size.x, 840.0, 0.01, "the desktop sheet width drifted")
	assert_lte(panel.size.y, 906.0 - 48.0, "the desktop sheet ran past the viewport")
	assert_almost_eq(panel.get_center().x, 800.0, 0.01, "the desktop sheet is not centred")
	assert_gte((wide["close"] as Rect2).size.x, 34.0,
		"the desktop close button is under the minimum target")
	var cards: Array = wide["cards"]
	assert_eq(cards.size(), 4, "the dialog lost an example card")
	var xs := {}
	var ys := {}
	for raw in cards:
		var rect: Rect2 = raw
		xs[snappedf(rect.position.x, 0.01)] = true
		ys[snappedf(rect.position.y, 0.01)] = true
		assert_almost_eq(rect.size.x, float(wide["card_w"]), 0.01,
			"a card left its column width")
		assert_almost_eq(rect.size.y, float(wide["card_h"]), 0.01, "a card left its row height")
	assert_eq(xs.size(), 2, "the desktop cards are not two columns")
	assert_eq(ys.size(), 2, "the desktop cards are not two rows")
	assert_almost_eq(float(wide["max_scroll"]), 0.0, 0.01, "the desktop grid overflowed")
	var tablet := DevExamplesSheet.build_layout(Vector2(900.0, 700.0), false)
	assert_eq(int(tablet["cols"]), 2, "a tablet viewport dropped the 2x2 grid")
	assert_almost_eq((tablet["panel"] as Rect2).size.x, 840.0, 0.01,
		"the tablet sheet width drifted")


func test_the_dialog_layout_stacks_four_cards_on_phones() -> void:
	var phone := DevExamplesSheet.build_layout(Vector2(411.0, 914.0), true)
	assert_true(bool(phone["compact"]), "a phone viewport read wide")
	assert_eq(int(phone["cols"]), 1, "the phone grid is not one column")
	var panel: Rect2 = phone["panel"]
	assert_almost_eq(panel.size.x, 411.0 - 24.0, 0.01, "the phone sheet width drifted")
	assert_lte(panel.size.y, 914.0 - 32.0, "the phone sheet ran past the viewport")
	var close_rect: Rect2 = phone["close"]
	assert_gte(close_rect.size.x, UiChrome.TAP_H, "the phone close button is under a finger")
	assert_gte(close_rect.size.y, UiChrome.TAP_H, "the phone close button is under a finger")
	var xs := {}
	var ys := {}
	for raw in phone["cards"]:
		var rect: Rect2 = raw
		xs[snappedf(rect.position.x, 0.01)] = true
		ys[snappedf(rect.position.y, 0.01)] = true
	assert_eq(xs.size(), 1, "the phone cards kept a grid column")
	assert_eq(ys.size(), 4, "the phone cards did not stack one per row")
	var short := DevExamplesSheet.build_layout(Vector2(914.0, 411.0), true)
	assert_true(bool(short["compact"]), "a landscape phone viewport read wide")
	assert_eq(int(short["cols"]), 1, "a landscape phone lost its single column")
	assert_gt(float(short["max_scroll"]), 0.0, "a short phone body did not overflow")
	assert_lte((short["panel"] as Rect2).size.y, 411.0 - 32.0,
		"the short phone sheet ran past the viewport")


func test_the_legend_shares_four_items_and_never_names_potential() -> void:
	var wide := DevExamplesSheet.legend_plan(808.0)
	var wide_labels: Array = []
	var wide_rows: Array = wide["rows"]
	for raw in wide_rows:
		for item in raw:
			wide_labels.append(str((item as Dictionary)["label"]))
	assert_eq(wide_labels, ["HISTORY", "PROJECTION", "NOW", "PEAK"],
		"the shared legend drifted")
	assert_eq(wide_rows.size(), 1, "a wide legend wrapped needlessly")
	assert_eq(float(wide["height"]), DevExamplesLayout.LEGEND_ROW_H,
		"the wide legend height drifted")
	var narrow := DevExamplesSheet.legend_plan(339.0)
	var rows: Array = narrow["rows"]
	assert_eq(rows.size(), 2, "a narrow legend did not wrap into two rows")
	assert_eq(str(((rows[0] as Array)[0] as Dictionary)["label"]), "HISTORY",
		"the first legend row drifted")
	assert_eq(str(((rows[0] as Array)[1] as Dictionary)["label"]), "PROJECTION",
		"the first legend row drifted")
	assert_eq(str(((rows[1] as Array)[0] as Dictionary)["label"]), "NOW",
		"the second legend row drifted")
	assert_eq(str(((rows[1] as Array)[1] as Dictionary)["label"]), "PEAK",
		"the second legend row drifted")
	assert_almost_eq(float(narrow["height"]), DevExamplesLayout.LEGEND_ROW_H * 2.0, 0.01,
		"the narrow legend height drifted")
	for raw in rows:
		for item in raw:
			var label := str((item as Dictionary)["label"])
			assert_false(label.contains("POT"), "the legend names a potential ceiling")


func test_the_dialog_reuses_the_four_cached_archetype_curves() -> void:
	var rows := DevExamplesSheet.curve_rows("#ffcc44")
	assert_eq(rows.size(), 4, "the dialog lost an archetype curve")
	assert_eq(_example_titles(rows), ["WONDERKID · EARLY RISE", "AVERAGE STARTER · PRIME",
		"LATE BLOOMER · LATE PEAK", "DECLINING VETERAN · PAST PEAK"],
		"the four example cards drifted")
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(str(row.get("k", "")), "curve", "an example card is not a curve")
		assert_true(bool(row.get("mini", false)), "an example card dropped the mini renderer")
		assert_eq(str(row.get("label", "x")), "", "an example card painted a potential label")
		assert_eq(str(row.get("accent", "")), "#ffcc44", "an example card ignored the page accent")


func test_the_sheet_opens_from_the_door_and_dismisses_every_way() -> void:
	_widen()
	wiki.open(WikiModel.TEAM, CLUB)
	await get_tree().process_frame
	assert_false(wiki.dev_examples.is_open(), "the dialog opened on its own")
	var depth: int = wiki.stack.size()
	wiki.click("dev_examples:open")
	assert_true(wiki.dev_examples.is_open(), "the examples door did not open the dialog")
	assert_true(wiki.dev_examples.visible, "the dialog node stayed hidden")
	var panel: Rect2 = wiki.dev_examples.panel_rect()
	assert_true(panel.size.x > 0.0 and panel.size.y > 0.0, "the dialog laid out no panel")
	assert_true(Rect2(Vector2.ZERO, wiki.design_vp()).encloses(panel),
		"the dialog left the viewport")
	assert_eq(wiki.button_at(wiki.dev_examples.close_rect().get_center()), "dev_examples:close",
		"the close button did not answer")
	assert_eq(wiki.button_at(panel.get_center()), "", "a press inside the sheet named a door")
	assert_eq(wiki.button_at(Vector2(4.0, 4.0)), "dev_examples:outside",
		"a press on the scrim named no dismissal")
	wiki.click("dev_examples:close")
	assert_false(wiki.dev_examples.is_open(), "the close button left the dialog open")

	wiki.click("dev_examples:open")
	wiki.click("dev_examples:outside")
	assert_false(wiki.dev_examples.is_open(), "an outside press left the dialog open")

	wiki.click("dev_examples:open")
	assert_true(wiki.key(KEY_ESCAPE), "escape did not own the open dialog")
	assert_false(wiki.dev_examples.is_open(), "escape left the dialog open")
	assert_eq(wiki.stack.size(), depth, "escape walked the page back behind the dialog")
	wiki.click("dev_examples:open")
	assert_true(wiki.key(KEY_BACKSPACE), "backspace did not own the open dialog")
	assert_false(wiki.dev_examples.is_open(), "backspace left the dialog open")
	assert_eq(wiki.stack.size(), depth, "backspace walked the page back behind the dialog")
	assert_true(wiki.is_open(), "dismissing the dialog closed the encyclopedia")

	wiki.push(WikiModel.PLAYER, TestSquad.id_of(CLUB, "B. Fernandes"))
	await get_tree().process_frame
	wiki.click("dev_examples:open")
	assert_true(wiki.dev_examples.is_open(), "the player examples door did not open the dialog")
	wiki.sync.set_tab("PROFILE")
	assert_false(wiki.dev_examples.is_open(), "a desktop tab switch left the dialog open")
	wiki.click("dev_examples:open")
	wiki.push(WikiModel.TEAM, CLUB)
	await get_tree().process_frame
	assert_false(wiki.dev_examples.is_open(), "a page switch left the dialog open")
	wiki.click("dev_examples:open")
	wiki.close()
	assert_false(wiki.dev_examples.is_open(), "closing the encyclopedia left the dialog open")
	wiki.open(WikiModel.LEAGUE, "")


func test_opening_the_dialog_dismisses_open_overlays() -> void:
	_widen()
	wiki.open(WikiModel.TEAM, CLUB)
	await get_tree().process_frame
	wiki.click("jump:open")
	assert_true(wiki.jump.is_open(), "the sections band did not open its list")
	wiki.click("dev_examples:open")
	assert_true(wiki.dev_examples.is_open(), "the examples door did not open the dialog")
	assert_false(wiki.jump.is_open(), "the dialog left the section list open")
	wiki.click("dev_examples:close")


func test_the_dialog_scrolls_only_its_stacked_body_and_keeps_the_page() -> void:
	_widen()
	wiki.ui_scale = SCROLLER_VP
	wiki.touch = true
	wiki.open(WikiModel.TEAM, CLUB)
	await get_tree().process_frame
	await get_tree().process_frame
	var vp: Vector2 = wiki.design_vp()
	assert_true(vp.x < 720.0, "the scroll fixture did not reach a compact viewport")
	assert_true(wiki.body.max_scroll() > 40.0, "the club page cannot scroll to prove blocking")
	var travel: float = minf(80.0, wiki.body.max_scroll())
	wiki.body.scroll_to(travel)
	var tab_before := str(wiki.current().get("tab", ""))
	var page_scroll: float = wiki.body.scroll
	var rows_before: int = wiki.body.rows().size()
	wiki.click("dev_examples:open")
	await get_tree().process_frame
	assert_true(wiki.dev_examples.is_open(), "the examples door did not open the dialog")
	var panel: Rect2 = wiki.dev_examples.panel_rect()
	assert_lte(panel.end.x, vp.x, "the compact sheet ran past the viewport")
	assert_gte(panel.size.y, 100.0, "the compact sheet collapsed its body")
	assert_true(wiki.dev_examples.body_rect().size.y > 0.0,
		"the compact sheet laid out no scrolling body")
	var cards: Array = wiki.dev_examples.card_rects()
	assert_eq(cards.size(), 4, "the compact sheet lost a card")
	var xs := {}
	var ys := {}
	for raw in cards:
		var rect: Rect2 = raw
		xs[snappedf(rect.position.x, 0.01)] = true
		ys[snappedf(rect.position.y, 0.01)] = true
	assert_eq(xs.size(), 1, "the compact sheet kept two columns")
	assert_eq(ys.size(), 4, "the compact sheet did not stack four cards")
	assert_true(WikiScreenFlows.wheel_blocked(wiki), "the dialog did not block wheel scrolling")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_LEFT
	wheel.pressed = true
	assert_false(wiki.wheel(wheel), "a horizontal wheel scrolled behind the dialog")
	assert_false(wiki.tap(Vector2(40.0, 200.0)),
		"a background tap fired through the dialog")
	wiki.scroll_by(90.0, 60.0)
	assert_almost_eq(wiki.body.scroll, page_scroll, 0.01,
		"a drag scrolled the page behind the dialog")
	assert_gt(wiki.dev_examples.scroll_position(), 0.0, "the dialog body did not scroll")
	var moved: float = wiki.dev_examples.scroll_position()
	assert_true(wiki.key(KEY_DOWN), "the down key did not own the open dialog")
	assert_gt(wiki.dev_examples.scroll_position(), moved, "the down key did not scroll the dialog")
	assert_almost_eq(wiki.body.scroll, page_scroll, 0.01,
		"a scroll key moved the page behind the dialog")
	wiki.key(KEY_END)
	assert_true(wiki.dev_examples.scroll_position() > 0.0, "END did not reach the dialog bottom")
	var bottom: float = wiki.dev_examples.scroll_position()
	var top_shift: float = float(DevExamplesSheet.build_layout(vp, true)["max_scroll"])
	assert_almost_eq(bottom, top_shift, 0.01, "END did not reach the last card")
	wiki.key(KEY_HOME)
	assert_almost_eq(wiki.dev_examples.scroll_position(), 0.0, 0.01,
		"HOME did not return to the first card")
	wiki.click("dev_examples:outside")
	assert_false(wiki.dev_examples.is_open(), "an outside press left the dialog open")
	assert_almost_eq(wiki.body.scroll, page_scroll, 0.01,
		"closing the dialog moved the page scroll")
	assert_eq(str(wiki.current().get("tab", "")), tab_before,
		"closing the dialog changed the active tab")
	assert_eq(wiki.body.rows().size(), rows_before, "closing the dialog rebuilt the page rows")
	_widen()
	wiki.open(WikiModel.LEAGUE, "")
