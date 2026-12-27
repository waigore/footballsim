extends GdToolsTest

const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const TABLET := Vector2(1024, 600)
const SMALL := Vector2(390, 780)
const VIEWPORTS := [DESKTOP, PHONE, TABLET, SMALL]
const LONG_QUOTE := (
	"We have trained all week for this one and every player in the "
	+ "building knows exactly what it means to the people in this city, so we will "
	+ "be ready when the whistle goes."
)

var screen: PreMatchScreen = null


func before_all() -> void:
	screen = PreMatchScreen.new()
	add_child(screen)
	screen.size = DESKTOP


func after_all() -> void:
	if is_instance_valid(screen):
		screen.queue_free()


func _open(vp: Vector2, touch: bool = false, watch: bool = false) -> void:
	screen.ui_scale = 1.0
	screen.size = vp
	screen.touch = touch
	screen.setup(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null))
	screen.view["skip"] = watch
	if watch:
		screen.view["kick"] = "CONTINUE"
	screen.layout(vp)


func test_every_expected_door_is_present_and_hittable_on_every_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var friendly: Array = []
		for item in screen.buttons:
			friendly.append(str(item["id"]))
		for want in ["back", "kick"]:
			assert_true(friendly.has(want), "%s is missing at %s" % [want, vp])
		assert_false(friendly.has("skip"), "a friendly zone offered SKIP at %s" % vp)
		_open(vp, vp.y < 620.0, true)
		var ids: Array = []
		for item in screen.buttons:
			ids.append(str(item["id"]))
		for want in ["back", "skip", "kick"]:
			assert_true(ids.has(want), "%s is missing at %s" % [want, vp])
		for item in screen.buttons:
			var rect: Rect2 = item["rect"]
			assert_gt(rect.size.x, 0.0, "%s has no width at %s" % [item["id"], vp])
			assert_eq(
				screen.button_at(rect.get_center()),
				str(item["id"]),
				"%s did not hit its own centre at %s" % [item["id"], vp]
			)


func test_the_doors_sit_inside_the_viewport_and_never_overlap() -> void:
	for vp in VIEWPORTS:
		for watch in [false, true]:
			_open(vp, vp.y < 620.0, watch)
			for item in screen.buttons:
				var rect: Rect2 = item["rect"]
				assert_gte(rect.position.x, -0.01, "%s starts off the left at %s" % [item["id"], vp])
				assert_lte(rect.end.x, vp.x + 0.01, "%s runs off the right at %s" % [item["id"], vp])
				assert_lte(rect.end.y, vp.y + 0.01, "%s runs off the bottom at %s" % [item["id"], vp])
			var kick: Rect2 = screen.rect_for("kick")
			var skip: Rect2 = screen.rect_for("skip")
			if watch:
				assert_false(kick.intersects(skip), "CONTINUE and SKIP overlap at %s" % vp)
			else:
				assert_eq(skip, Rect2(), "a friendly zone reported a SKIP door at %s" % vp)


func test_the_phone_doors_meet_the_tap_floor_and_back_keeps_its_lane() -> void:
	for vp in VIEWPORTS:
		for touch in [false, true]:
			_open(vp, touch)
			var back: Rect2 = screen.rect_for("back")
			var kick: Rect2 = screen.rect_for("kick")
			assert_eq(
				back,
				LeagueExtra.back_rect(touch),
				"BACK left the header lane at %s (touch %s)" % [vp, touch]
			)
			assert_almost_eq(kick.end.x, vp.x - 24.0, 0.5,
				"the kick is not top-right at %s (touch %s)" % [vp, touch])
			assert_lte(kick.end.y, PreMatchGeometry.HEADER + 0.01,
				"the kick left the header at %s (touch %s)" % [vp, touch])
			assert_gt(kick.position.x, back.end.x,
				"the kick sits on BACK at %s (touch %s)" % [vp, touch])
	for vp in [PHONE, SMALL]:
		_open(vp, true)
		for item in screen.buttons:
			assert_gte(
				(item["rect"] as Rect2).size.y,
				UiChrome.TAP_H,
				"%s is under a finger at %s" % [item["id"], vp]
			)


func test_no_two_doors_overlap_on_any_viewport() -> void:
	for vp in VIEWPORTS:
		for touch in [false, true]:
			_open(vp, touch, true)
			var items: Array = screen.buttons
			for i in range(items.size()):
				var a: Rect2 = items[i]["rect"]
				for j in range(i + 1, items.size()):
					var b: Rect2 = items[j]["rect"]
					var inter := a.intersection(b)
					assert_false(inter.size.x > 0.5 and inter.size.y > 0.5,
						"%s overlaps %s at %s (touch %s)" % [items[i]["id"], items[j]["id"], vp, touch])


func test_a_touch_pitch_paints_numbers_without_name_doors() -> void:
	_open(PHONE, true)
	for item in screen.buttons:
		assert_false(str(item["id"]).begins_with("player:"),
			"a touch pitch published a %s name door" % item["id"])
	_open(DESKTOP, false)
	var names := 0
	for item in screen.buttons:
		if str(item["id"]).begins_with("player:"):
			names += 1
	assert_gt(names, 0, "the desktop pitch lost its name doors")


func test_the_columns_stack_in_order_and_leave_a_gutter() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var geo := PreMatchGeometry.geometry(vp, screen.touch)
		for side in ["home", "away"]:
			var pitch: Rect2 = geo[side + "_pitch"]
			var out: Rect2 = geo[side + "_out"]
			var quote: Rect2 = geo[side + "_quote"]
			assert_gt(pitch.size.y, 40.0, "the %s pitch has no room at %s" % [side, vp])
			assert_lte(pitch.end.y, out.position.y, "the %s pitch runs into OUT at %s" % [side, vp])
			assert_lte(
				out.end.y, quote.position.y, "the %s OUT runs into the quote at %s" % [side, vp]
			)
			assert_lte(
				quote.end.y,
				(geo["news"] as Rect2).position.y + 0.01,
				"the %s quote runs into the news strip at %s" % [side, vp]
			)
		var home: Rect2 = geo["home_pitch"]
		var away: Rect2 = geo["away_pitch"]
		assert_almost_eq(
			home.position.x, PreMatchGeometry.GUTTER, 0.01, "the home column left its gutter at %s" % vp
		)
		assert_gte(
			away.position.x - home.end.x,
			PreMatchGeometry.GUTTER - 0.01,
			"the columns crowd each other at %s" % vp
		)


func test_a_press_on_empty_space_or_a_hidden_briefing_answers_nothing() -> void:
	_open(DESKTOP)
	assert_eq(screen.button_at(Vector2(4.0, 4.0)), "", "the corner answered a press")
	screen.visible = false
	assert_eq(
		screen.button_at(LeagueExtra.back_rect(false).get_center()),
		"",
		"a hidden briefing answered a press"
	)
	assert_eq(screen.rect_for("kick"), Rect2(), "a hidden briefing reported a door")
	screen.visible = true


func test_the_hover_lights_the_door_under_the_pointer() -> void:
	_open(DESKTOP)
	var door := screen.screen._doors["kick"] as PickerDoor
	screen.set_mouse(screen.rect_for("kick").get_center())
	assert_true(door.hover, "the kick door did not light")
	screen.set_mouse(Vector2(-50.0, -50.0))
	assert_false(door.hover, "the kick door stayed lit off the doors")


func test_skip_is_a_header_door_beside_the_gold_primary() -> void:
	_open(DESKTOP, false, true)
	var skipped := [0]
	screen.skipped.connect(func(): skipped[0] += 1)
	var skip := screen.rect_for("skip")
	var kick := screen.rect_for("kick")
	assert_false(skip.intersects(kick), "SKIP sits on the gold primary")
	assert_almost_eq(skip.end.x + 12.0, kick.position.x, 0.01, "SKIP left no gutter before CONTINUE")
	assert_lte(skip.end.y, PreMatchGeometry.HEADER + 0.01, "SKIP fell out of the header")
	assert_lte(kick.end.y, PreMatchGeometry.HEADER + 0.01, "CONTINUE fell out of the header")
	screen.click("skip")
	assert_eq(skipped[0], 1, "SKIP did not settle the watch once")
	screen.click("skip")
	assert_eq(skipped[0], 2, "a second SKIP never reached its door")
	assert_true(screen.key(KEY_S), "S did not reach the SKIP door")
	assert_eq(skipped[0], 3, "S did not settle the watch")


func test_a_friendly_briefing_has_no_skip_and_s_is_inert() -> void:
	_open(DESKTOP)
	assert_eq(screen.rect_for("skip"), Rect2(), "a friendly offered a SKIP door")
	var skipped := [0]
	screen.skipped.connect(func(): skipped[0] += 1)
	assert_false(screen.key(KEY_S), "S was taken by a friendly briefing")
	assert_eq(skipped[0], 0, "S settled a friendly")


func test_the_bottom_bar_is_gone_and_the_news_strip_holds_the_bottom() -> void:
	_open(DESKTOP, false, true)
	assert_null(screen.screen.find_child("BarCaption", false, false),
		"the briefing kept its bar caption")
	assert_null(screen.screen.find_child("BarKeys", false, false),
		"the briefing kept its key line")
	var geo := PreMatchGeometry.geometry(DESKTOP, false, true)
	assert_almost_eq(
		(geo["news"] as Rect2).end.y,
		DESKTOP.y - 56.0 - DisplayCaps.safe_bottom(DESKTOP) - 12.0,
		0.01,
		"the news strip left the bottom inset"
	)


func test_the_kick_door_and_header_read_the_view() -> void:
	_open(DESKTOP)
	var kick := screen.screen._doors["kick"] as PickerDoor
	assert_true(kick._label.text == "KICK OFF", "a friendly's door is not KICK OFF")
	var caption := screen.screen._caption
	assert_true(caption.visible, "a league briefing has no header caption")
	assert_true(
		caption.text.contains("FRIENDLY"), "the header lost the competition: %s" % caption.text
	)
	screen.view["kick"] = "CONTINUE"
	screen.view["date_label"] = "15/AUG/2026"
	screen.view["time"] = "15:00"
	screen.layout(DESKTOP)
	assert_true(kick._label.text == "CONTINUE", "a league watch's door is not CONTINUE")
	assert_true(caption.text.contains("15/AUG/2026"), "the header lost its date: %s" % caption.text)
	assert_true(caption.text.contains("15:00"), "the header lost its kick-off time")


func test_the_out_list_shows_a_row_per_absence() -> void:
	_open(DESKTOP)
	screen.view["home_absences"] = [
		{"name": "A. Injured", "kind": "injury", "label": "3 WEEKS"},
		{"name": "B. Banned", "kind": "red", "label": "2 MATCHES"},
	]
	screen.layout(DESKTOP)
	var side := screen.screen._sides[0] as PreMatchSide
	assert_eq(side._out_head.text, "OUT · 2", "the OUT heading lost its count")
	var first := side._rows[0]["left"] as Label
	var second := side._rows[1]["left"] as Label
	assert_true(first.visible and second.visible, "an absence row was dropped")
	assert_true(first.text.begins_with("INJ"), "a knock is not tagged INJ: %s" % first.text)
	assert_true(second.text.begins_with("BAN"), "a red card is not tagged BAN: %s" % second.text)
	assert_false((side._rows[2]["left"] as Label).visible, "a spare OUT row stayed visible")


func test_an_empty_out_list_says_so() -> void:
	_open(DESKTOP)
	screen.view["home_absences"] = []
	screen.layout(DESKTOP)
	var side := screen.screen._sides[0] as PreMatchSide
	assert_eq(side._out_head.text, "OUT · 0", "an empty OUT list lost its zero")
	assert_true(side._more.visible, "an empty OUT list painted nothing")
	assert_eq(side._more.text, "NO ABSENCES", "an empty OUT list does not say so")


func test_a_short_side_shows_short_in_the_out_panel() -> void:
	_open(DESKTOP)
	screen.view["home_short_label"] = "SHORT · 9/11"
	screen.layout(DESKTOP)
	var side := screen.screen._sides[0] as PreMatchSide
	assert_true(side._out_head.text.contains("SHORT · 9/11"),
		"the OUT panel lost the short label: %s" % side._out_head.text)


func test_the_news_strip_and_quote_read_the_view() -> void:
	_open(DESKTOP)
	screen.view["news"] = {"title": "DERBY DAY", "line": "The city holds its breath."}
	screen.view["home_quote"] = {"by": "THE BOSS", "line": "We are ready."}
	screen.layout(DESKTOP)
	assert_true(
		(screen.screen._news_title as Label).text.contains("DERBY DAY"),
		"the news strip lost its title"
	)
	assert_true((screen.screen._news_lines[0] as Label).visible, "the news strip painted no line")
	var side := screen.screen._sides[0] as PreMatchSide
	assert_eq((side._quote_by as Label).text, "THE BOSS", "the quote lost its author")
	assert_eq((side._quote_lines[0] as Label).text, "We are ready.", "the quote lost its line")


func test_a_long_quote_wraps_instead_of_running_out() -> void:
	_open(PHONE, true)
	screen.view["home_quote"] = {"by": "THE BOSS", "line": LONG_QUOTE}
	screen.layout(PHONE)
	var side := screen.screen._sides[0] as PreMatchSide
	var shown := 0
	for line in side._quote_lines:
		if (line as Label).visible:
			shown += 1
	assert_eq(shown, PreMatchSide.QUOTE_LINES, "a long quote did not fill its lines")
	var font := UiTheme.medium()
	var room: float = (PreMatchGeometry.geometry(PHONE, true)["home_quote"] as Rect2).size.x - 20.0
	for line in side._quote_lines:
		var text := (line as Label).text
		assert_lte(
			font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x,
			room + 0.01,
			"a wrapped quote line still runs out of its panel: %s" % text
		)


func test_the_strip_drops_preferred_on_a_narrow_window_and_keeps_both_shapes() -> void:
	_open(SMALL, true)
	screen.view["home_preferred"] = "4-3-3"
	screen.view["home_formation"] = "4-1-4-1"
	screen.view["home_position"] = 7
	screen.view["home_form"] = "W D L W W"
	screen.layout(SMALL)
	var side := screen.screen._sides[0] as PreMatchSide
	var strip := side._strip as Label
	assert_false(strip.text.contains("PREFERRED"),
		"a narrow strip kept the word PREFERRED: %s" % strip.text)
	assert_true(strip.text.contains("4-3-3") and strip.text.contains("4-1-4-1"),
		"a narrow strip dropped a shape: %s" % strip.text)
	assert_lte(
		UiTheme.bold().get_string_size(strip.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x,
		(PreMatchGeometry.geometry(SMALL, true)["home_pitch"] as Rect2).size.x + 0.01,
		"the narrow strip still runs past its lane: %s" % strip.text
	)


func test_a_wide_strip_names_the_preferred_shape_in_full() -> void:
	_open(DESKTOP)
	screen.view["home_preferred"] = "4-3-3"
	screen.view["home_formation"] = "4-1-4-1"
	screen.view["home_position"] = 7
	screen.view["home_form"] = "W D L W W"
	screen.layout(DESKTOP)
	var side := screen.screen._sides[0] as PreMatchSide
	assert_eq((side._strip as Label).text,
		"PREFERRED 4-3-3 · TODAY 4-1-4-1 · 7TH · W D L W W",
		"a desktop strip lost the full preferred-versus-today line")


func test_neither_the_screen_nor_the_view_paints_by_hand() -> void:
	var side := screen.screen._sides[0] as PreMatchSide
	assert_not_null(side._pitch, "the side built no pitch leaf")
	for path in [
		"res://scripts/ui/pre_match.gd",
		"res://scripts/ui/pre_match_view.gd",
		"res://scripts/ui/pre_match_side.gd"
	]:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("func _draw("), -1, "%s still owns a _draw" % path)
		assert_eq(text.find("draw_rect"), -1, "%s still draws rectangles" % path)
	var pitch := FileAccess.get_file_as_string("res://scripts/ui/pre_match_pitch.gd")
	assert_true(pitch.contains("draw_rect"), "the allowlisted pitch leaf lost its paint")


func test_the_briefing_never_advances_itself() -> void:
	_open(DESKTOP, false, true)
	var kicks := [0]
	screen.kick_off.connect(func(): kicks[0] += 1)
	screen._process(4.0)
	assert_eq(kicks[0], 0, "the briefing advanced early")
	screen._process(40.0)
	assert_eq(kicks[0], 0, "the briefing advanced on its own")
	assert_true(screen.is_open(), "the briefing closed itself")


func _narr_player_item() -> Dictionary:
	return {"kind": "player", "category": "GOLDEN BOOT", "entity_id": "p-haaland",
		"club_id": "ENG-MCI1", "name": "Haaland", "fact": "22 goals, 1 clear at top"}


func _narr_club_item() -> Dictionary:
	return {"kind": "club", "category": "HOT SEAT", "entity_id": "ENG-ARS1",
		"club_id": "ENG-ARS1", "name": "Arsenal", "fact": "manager under pressure"}


func _narr_fixture_item() -> Dictionary:
	return {"kind": "fixture", "category": "AGGREGATE", "entity_id": "", "club_id": "",
		"name": "", "fact": "level at 1-1 from the first leg"}


func _narr_open_sub(vp: Vector2, touch: bool, items: Array) -> void:
	screen.ui_scale = 1.0
	screen.size = vp
	screen.touch = touch
	screen.setup(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null))
	screen.view["skip"] = true
	screen.view["kick"] = "CONTINUE"
	screen.view["narrative"] = {"subplots": items}
	screen.layout(vp)


func _narr_door_ids() -> Array:
	var out: Array = []
	for item in screen.buttons:
		out.append(str(item["id"]))
	return out


func test_the_strip_sits_above_news_with_its_gaps_on_desktop() -> void:
	_narr_open_sub(DESKTOP, false, [_narr_player_item(), _narr_club_item()])
	var geo := screen.screen._geo
	var sub: Rect2 = geo["subplots"]
	var news: Rect2 = geo["news"]
	var quote: Rect2 = geo["away_quote"]
	assert_eq(float(geo["subplot_h"]), 54.0, "a two-row desktop strip lost its height")
	assert_almost_eq(sub.position.x, 24.0, 0.01, "the strip left the page gutter")
	assert_almost_eq(sub.size.x, DESKTOP.x - 48.0, 0.01, "the strip is not the news width")
	assert_almost_eq(sub.end.y + 8.0, news.position.y, 0.01,
		"the strip does not leave eight units above the news strip")
	assert_gte(sub.position.y, quote.end.y + 8.0 - 0.01,
		"the strip crowds the manager quotes")
	assert_eq(int(geo["rows"]), 4, "the desktop OUT rows were squeezed for no reason")
	assert_lte(float((geo["home_pitch"] as Rect2).size.y), 268.0,
		"the pitch grew past its ceiling")
	var sub_view := screen.screen._sub
	assert_true(sub_view._panel.visible, "the strip stayed hidden with two hooks")
	assert_true(sub_view._cats[0].text.contains("GOLDEN BOOT"), "row one lost its category")
	assert_eq(sub_view._entities[0].text, "Haaland", "row one lost its player")
	assert_true(sub_view._facts[0].text.contains("22 goals"), "row one lost its fact")
	assert_true(sub_view._cats[1].text.contains("HOT SEAT"), "row two lost its category")
	assert_eq(sub_view._entities[1].text, "Arsenal", "row two lost its club")
	var zones: Array = sub_view.zones
	assert_eq(zones.size(), 2, "the strip published the wrong number of entity zones")
	assert_eq(str((zones[0] as Dictionary).get("kind", "")), "player",
		"the first row is not a player door")
	assert_eq(str((zones[1] as Dictionary).get("kind", "")), "club",
		"the second row is not a club door")
	var flag := sub_view.get_node_or_null("Flag1") as TextureRect
	assert_not_null(flag, "the club row lost its country flag")
	assert_true(flag != null and flag.visible, "the club row's flag is hidden")


func test_the_doors_reach_their_entities_and_browse_pages() -> void:
	_narr_open_sub(DESKTOP, false, [_narr_player_item(), _narr_club_item()])
	var ids := _narr_door_ids()
	assert_true(ids.has("player:p-haaland"), "the player subplot has no player door")
	assert_true(ids.has("club:ENG-ARS1"), "the club subplot has no club door")
	for item in screen.buttons:
		var id := str(item["id"])
		if id != "player:p-haaland" and id != "club:ENG-ARS1":
			continue
		var at: Vector2 = (item["rect"] as Rect2).get_center()
		assert_eq(screen.button_at(at), id, "%s did not hit its own centre" % id)
		var entity: Dictionary = screen.names.entity_at(at)
		if id.begins_with("player:"):
			assert_eq(str(entity.get("kind", "")), InterestNames.PLAYER,
				"holding a player subplot did not read a player")
			assert_eq(str(entity.get("id", "")), "p-haaland",
				"holding a player subplot lost the player id")
		else:
			assert_eq(str(entity.get("kind", "")), InterestNames.CLUB,
				"holding a club subplot did not read a club")
			assert_eq(str(entity.get("id", "")), "ENG-ARS1",
				"holding a club subplot lost the club id")
	var pages: Array = []
	screen.browse.connect(func(page: String, id: String): pages.append([page, id]))
	screen.click("player:p-haaland")
	screen.click("club:ENG-ARS1")
	assert_eq(pages.size(), 2, "the subplot doors did not browse")
	assert_eq(pages[0], [WikiModel.PLAYER, "p-haaland"], "the player door opened the wrong page")
	assert_eq(pages[1], [WikiModel.TEAM, "ENG-ARS1"], "the club door opened the wrong page")


func test_a_touch_phone_shows_one_row_and_meets_the_tap_floor() -> void:
	_narr_open_sub(PHONE, true, [_narr_club_item(), _narr_player_item()])
	var geo := screen.screen._geo
	var sub: Rect2 = geo["subplots"]
	var sub_view := screen.screen._sub
	assert_eq(float(geo["subplot_h"]), UiTokens.TAP_H, "a touch entity row is under 44 units")
	assert_false(sub_view._cats[1].visible, "a touch phone showed a second row")
	assert_false(sub_view._entities[1].visible, "a touch phone showed a second entity")
	assert_eq(sub_view.zones.size(), 1, "a touch phone published two zones")
	var zone: Dictionary = sub_view.zones[0]
	assert_gte((zone["rect"] as Rect2).size.y, UiTokens.TAP_H,
		"a touch subplot door is under a finger")
	var news: Rect2 = geo["news"]
	var quote: Rect2 = geo["home_quote"]
	assert_almost_eq(sub.end.y + 8.0, news.position.y, 0.01,
		"the phone strip left its news gap")
	assert_gte(sub.position.y, quote.end.y + 8.0 - 0.01,
		"the phone strip crowds the quotes")
	var ids := _narr_door_ids()
	assert_true(ids.has("club:ENG-ARS1"), "the phone strip lost its club door")
	assert_false(ids.has("player:p-haaland"), "the phone strip kept a hidden player door")
	var at: Vector2 = (zone["rect"] as Rect2).get_center()
	assert_eq(screen.button_at(at), "club:ENG-ARS1", "the touch club row did not hit its door")
	var door: Rect2 = screen.rect_for("club:ENG-ARS1")
	assert_gte(door.size.y, UiTokens.TAP_H, "the club door rect is under a finger")


func test_a_compact_non_touch_strip_is_one_thirty_unit_row() -> void:
	_narr_open_sub(TABLET, false, [_narr_player_item(), _narr_club_item()])
	var geo := screen.screen._geo
	assert_eq(float(geo["subplot_h"]), PreMatchSubplots.ONE_ROW,
		"a compact non-touch strip grew a second row")
	var sub_view := screen.screen._sub
	assert_true(sub_view._entities[0].visible, "the single compact row stayed hidden")
	assert_false(sub_view._entities[1].visible, "the compact strip kept a second row")
	assert_false(_narr_door_ids().has("club:ENG-ARS1"), "the compact strip kept a hidden door")


func test_a_touch_phone_squeezes_out_rows_before_hiding_the_strip() -> void:
	_narr_open_sub(PHONE, true, [_narr_club_item()])
	var geo := screen.screen._geo
	var sub: Rect2 = geo["subplots"]
	var pitch: Rect2 = geo["home_pitch"]
	assert_eq(int(geo["rows"]), 1, "the phone did not trim OUT rows to keep the strip")
	assert_eq(float(geo["subplot_h"]), UiTokens.TAP_H, "the squeezed phone lost the strip")
	assert_gte(pitch.size.y, PreMatchGeometry.PITCH_MIN_COMPACT,
		"the squeezed pitch dropped under its floor")
	assert_gte(sub.position.y, (geo["home_quote"] as Rect2).end.y + 8.0 - 0.01,
		"the squeezed strip crowds the quotes")
	assert_almost_eq(sub.end.y + 8.0, (geo["news"] as Rect2).position.y, 0.01,
		"the squeezed strip left its news gap")
	assert_true(screen.screen._sub._panel.visible, "the squeezed strip did not show")


func test_an_ultra_short_phone_hides_the_strip_cleanly() -> void:
	_narr_open_sub(Vector2(640, 340), true, [_narr_club_item()])
	var geo := screen.screen._geo
	assert_eq(float(geo["subplot_h"]), 0.0, "an ultra-short phone kept the strip")
	assert_false(screen.screen._sub._panel.visible, "the hidden strip still showed")
	assert_gte(float((geo["home_pitch"] as Rect2).size.y), PreMatchGeometry.PITCH_MIN_COMPACT,
		"the ultra-short pitch dropped under its floor")
	assert_lte((geo["home_quote"] as Rect2).end.y, (geo["news"] as Rect2).position.y,
		"the ultra-short quote ran into the news strip")
	assert_false(_narr_door_ids().has("club:ENG-ARS1"), "a hidden strip published a door")


func test_a_short_touch_phone_keeps_its_news_strip_above_the_band() -> void:
	_narr_open_sub(Vector2(844, 390), true, [_narr_club_item()])
	var geo := screen.screen._geo
	assert_lte((geo["news"] as Rect2).end.y,
		390.0 - 56.0 - DisplayCaps.safe_bottom(Vector2(844, 390)),
		"the news strip entered the reserved bottom band")
	assert_eq(float(geo["subplot_h"]), 0.0, "a 390-tall phone kept the strip it cannot hold")


func test_touch_interactive_and_plain_rows_size_from_their_kind() -> void:
	_narr_open_sub(PHONE, true, [_narr_fixture_item()])
	assert_eq(float(screen.screen._geo["subplot_h"]), PreMatchSubplots.ONE_ROW,
		"a non-interactive fixture row took the 44-unit tap floor")
	assert_true(screen.screen._sub.zones.is_empty(), "a fixture row grew a club door")
	_narr_open_sub(PHONE, true, [_narr_player_item()])
	assert_eq(float(screen.screen._geo["subplot_h"]), UiTokens.TAP_H,
		"a touch player row lost the 44-unit tap floor")


func test_an_empty_strip_leaves_no_gap_and_no_doors() -> void:
	_narr_open_sub(DESKTOP, false, [])
	var geo := screen.screen._geo
	assert_eq(float(geo["subplot_h"]), 0.0, "an empty strip kept a height")
	assert_false(screen.screen._sub._panel.visible, "an empty strip painted a panel")
	var ids := _narr_door_ids()
	assert_false(ids.has("player:p-haaland"), "an empty strip published the player door")
	assert_false(ids.has("club:ENG-ARS1"), "an empty strip published the club door")
	var empty_count := screen.buttons.size()
	screen.view.erase("narrative")
	screen.layout(DESKTOP)
	assert_eq(screen.buttons.size(), empty_count, "an empty strip changed the doors")
	_narr_open_sub(DESKTOP, false, [_narr_player_item()])
	screen.view["narrative"] = {"subplots": []}
	screen.layout(DESKTOP)
	assert_false(screen.screen._sub._panel.visible, "clearing the hooks left the panel up")
	assert_false(_narr_door_ids().has("player:p-haaland"), "clearing the hooks left its door")

func test_the_strip_is_controls_only() -> void:
	var text := FileAccess.get_file_as_string("res://scripts/ui/pre_match_subplots.gd")
	assert_false(text.is_empty(), "the subplots strip did not load")
	assert_eq(text.find("func _draw("), -1, "the strip grew a canvas paint")
	assert_eq(text.find("draw_rect"), -1, "the strip draws rectangles by hand")

