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

class FakeClubInterest extends RefCounted:
	var followed_ids: Array = []
	func _init(ids_in: Array = []) -> void:
		followed_ids = ids_in
	func interests() -> Array:
		return followed_ids
	func is_interested(club_id: String) -> bool:
		return followed_ids.has(club_id)


class FakeClubRecord extends RefCounted:
	var interest: FakeClubInterest = null
	var player_interest = null
	func _init(interest_in: FakeClubInterest) -> void:
		interest = interest_in


class FakeClubSeason extends RefCounted:
	var record: FakeClubRecord = null
	func _init(interest_in: FakeClubInterest) -> void:
		record = FakeClubRecord.new(interest_in)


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


func test_giant_killing_news_measures_its_title_and_clears_the_panel_at_density() -> void:
	var line := "Tier-3 Wrexham host Tier-1 Arsenal at Racecourse Ground — Arsenal sit 2 divisions higher."
	for density in [1.0, 2.0]:
		TestTypographyProbe.sync_view(DESKTOP, density)
		_open(DESKTOP)
		screen.view["news"] = {"title": "GIANT-KILLING", "line": line}
		screen.layout(DESKTOP)
		var rect: Rect2 = screen.screen._geo["news"]
		var title := screen.screen._news_title as Label
		var body := screen.screen._news_lines[0] as Label
		var title_w := PreMatchGeometry.news_title_w("GIANT-KILLING")
		assert_eq(title.text, "◈ GIANT-KILLING", "the giant-killing title drifted")
		assert_almost_eq(body.position.x,
			title.position.x + title_w + PreMatchGeometry.NEWS_TITLE_GAP, 0.01,
			"the inline body ignored the measured title width at %s" % density)
		assert_lte(title.position.x + title_w,
			body.position.x - PreMatchGeometry.NEWS_TITLE_GAP + 0.01,
			"the inline news body collides with the title at %s" % density)
		var line_box := PreMatchGeometry.news_line_box()
		for raw in screen.screen._news_lines:
			var line_label := raw as Label
			if line_label.visible:
				assert_lte(line_label.position.y + line_box, rect.end.y
					- PreMatchGeometry.NEWS_PAD_Y + 0.01,
					"a news line crosses the panel bottom at %s" % density)
		var narrow_vp := Vector2(340.0, 760.0)
		_open(narrow_vp, true)
		screen.view["news"] = {"title": "GIANT-KILLING", "line": line}
		screen.layout(narrow_vp)
		var narrow: Rect2 = screen.screen._geo["news"]
		assert_true(PreMatchGeometry.news_stacked(narrow, "GIANT-KILLING"),
			"a narrow news strip did not stack its title at %s" % density)
		var narrow_title := screen.screen._news_title as Label
		var narrow_body := screen.screen._news_lines[0] as Label
		assert_almost_eq(narrow_body.position.x,
			narrow.position.x + PreMatchGeometry.NEWS_PAD_X, 0.01,
			"a stacked body did not return to the left edge at %s" % density)
		assert_gte(narrow_body.position.y,
			narrow_title.position.y
			+ ChromeRhythm.box_h(UiTheme.bold(), &"caption")
			+ PreMatchGeometry.NEWS_STACK_GAP - 0.5,
			"a stacked body crowds the title at %s" % density)
		assert_lte(narrow_body.position.y + PreMatchGeometry.news_line_box(),
			narrow.end.y - PreMatchGeometry.NEWS_PAD_Y + 0.01,
			"a stacked news line clears nothing at %s" % density)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_long_giant_killing_body_wraps_inside_the_stacked_panel() -> void:
	var vp := Vector2(360.0, 640.0)
	var line := ("Tier-5 Tamworth visit Tier-3 Wycombe Wanderers at Adams Park — "
		+ "Wycombe Wanderers sit 2 divisions higher.")
	for density in [1.0, 2.0]:
		TestTypographyProbe.sync_view(vp, density)
		_open(vp, true)
		screen.view["news"] = {"title": "GIANT-KILLING", "line": line}
		screen.layout(vp)
		var rect: Rect2 = screen.screen._geo["news"]
		var shown: Array = []
		for raw in screen.screen._news_lines:
			var label := raw as Label
			if not label.visible:
				continue
			shown.append(label.text)
			assert_lte(label.position.y + PreMatchGeometry.news_line_box(),
				rect.end.y - PreMatchGeometry.NEWS_PAD_Y + 0.01,
				"a wrapped news line crosses the panel bottom at density %s" % density)
		assert_eq(" ".join(PackedStringArray(shown)), line,
			"the stacked phone news card dropped body copy at density %s" % density)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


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


func _full_strip() -> void:
	screen.view["home_preferred"] = "4-3-3"
	screen.view["home_formation"] = "4-1-4-1"
	screen.view["home_position"] = 7
	screen.view["home_form"] = "W D L W W"
	screen.view["away_preferred"] = "4-2-3-1"
	screen.view["away_formation"] = "4-2-3-1"
	screen.view["away_position"] = 2
	screen.view["away_form"] = "W W D W W"


func _open_header(vp: Vector2, touch: bool) -> PreMatchSide:
	_open(vp, touch)
	_full_strip()
	screen.layout(vp)
	return screen.screen._sides[0] as PreMatchSide


func test_a_wide_club_header_leads_with_a_heading_flag_full_name_and_muted_code() -> void:
	var side := _open_header(DESKTOP, false)
	var pitch: Rect2 = screen.screen._geo["home_pitch"]
	var sizes := UiTypography.pair(&"section", &"label")
	assert_eq(side._name.text, "MANCHESTER UNITED", "the header lost the full club name")
	assert_eq(side._abbr.text, "MUN", "the header lost the muted 3-letter code")
	assert_true(side._abbr.visible, "the wide header hid the 3-letter code")
	assert_eq(side._name.get_theme_font_size("font_size"), sizes.x,
		"the club name left the primary heading role")
	assert_eq(side._abbr.get_theme_font_size("font_size"), sizes.y,
		"the club code left the secondary label role")
	var flag := side.get_node_or_null("Flag0") as TextureRect
	assert_not_null(flag, "the club header has no country flag")
	assert_true(flag.visible, "the club header hid its country flag")
	var box: Vector2 = EntityLabel.heading_flag_size(float(sizes.x))
	assert_almost_eq(flag.size.y, box.y, 0.001, "the header flag is not heading-sized")
	assert_almost_eq(flag.size.x / flag.size.y, 4.0 / 3.0, 0.001,
		"the header flag is not 4:3")
	assert_almost_eq(side._name.position.x - flag.position.x - flag.size.x,
		EntityLabel.heading_flag_gap(float(sizes.x)), 0.01,
		"the heading flag lost its 8-unit gap")
	var bold := UiTheme.bold()
	var name_w: float = bold.get_string_size(side._name.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, sizes.x).x
	assert_almost_eq(side._abbr.position.x - side._name.position.x, name_w + 8.0, 0.01,
		"the muted code lost its 8-unit gap")
	var door_h: float = PreMatchGeometry.club_door_h(false)
	var mid: float = pitch.position.y - door_h * 0.5
	assert_almost_eq(flag.position.y + flag.size.y * 0.5, mid, 0.01,
		"the flag is not centred in the header band")
	assert_almost_eq(side._accent.position.y + side._accent.size.y * 0.5, mid, 0.01,
		"the accent bar is not centred with the flag")
	assert_almost_eq(side._name.position.y + bold.get_ascent(sizes.x) * 0.5, mid, 0.01,
		"the club name is not centred with the flag")


func test_the_club_header_drops_the_code_then_promotes_it_on_narrow_widths() -> void:
	var medium := _open_header(Vector2(640.0, 480.0), true)
	assert_eq(medium._name.text, "MANCHESTER UNITED",
		"a medium header dropped the full name before the code")
	assert_false(medium._abbr.visible, "a medium header kept the muted code")
	assert_eq(medium._abbr.text, "", "a hidden code kept its text")
	var narrow := _open_header(SMALL, true)
	assert_eq(narrow._name.text, "MUN", "a portrait header did not promote the 3-letter code")
	assert_false(narrow._abbr.visible, "a promoted code was duplicated in the muted slot")
	assert_eq(narrow._abbr.text, "", "a promoted code stayed in the muted slot")
	var sizes := UiTypography.pair(&"section", &"label")
	assert_eq(narrow._name.get_theme_font_size("font_size"), sizes.x,
		"the promoted code left the primary heading role")


func test_a_header_without_a_distinct_code_never_duplicates_it() -> void:
	var side := _open_header(DESKTOP, false)
	var home: Dictionary = (screen.view["home"] as Dictionary).duplicate()
	screen.view["home"] = home
	home["abbr"] = str(home.get("name", "")).to_upper()
	screen.layout(DESKTOP)
	assert_eq(side._name.text, "MANCHESTER UNITED", "a same-text header lost its full name")
	assert_false(side._abbr.visible, "a same-text header duplicated its name as a code")
	home["abbr"] = ""
	screen.layout(DESKTOP)
	assert_false(side._abbr.visible, "a code-less header kept a muted code")


func test_a_portrait_header_keeps_both_formations_inside_the_column() -> void:
	for vp in [SMALL, Vector2(411.0, 914.0)]:
		var side := _open_header(vp, true)
		var strip := side._strip as Label
		assert_true(strip.text.contains("4-3-3") and strip.text.contains("4-1-4-1"),
			"a portrait strip dropped a formation: %s" % strip.text)
		var w: float = UiTheme.bold().get_string_size(strip.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, strip.get_theme_font_size("font_size")).x
		assert_lte(w, strip.size.x + 0.01, "a portrait strip was clipped: %s" % strip.text)
		assert_true(side._name.visible, "a portrait header hid the club identity")
		var flag := side.get_node_or_null("Flag0") as TextureRect
		assert_not_null(flag, "a portrait header lost its flag")
		var pitch: Rect2 = screen.screen._geo["home_pitch"]
		assert_lte(side._name.position.x + side._name.size.x, pitch.end.x + 0.01,
			"the portrait club identity runs past its column")


func test_an_ultra_narrow_column_steps_the_heading_down_to_keep_both_formations() -> void:
	var side := _open_header(Vector2(360.0, 780.0), true)
	var section_px: int = UiTypography.pair(&"section", &"label").x
	assert_lt(side._name.get_theme_font_size("font_size"), section_px,
		"an ultra-narrow column kept the section heading")
	var strip := side._strip as Label
	assert_true(strip.text.contains("4-3-3") and strip.text.contains("4-1-4-1"),
		"the stepped header dropped a formation: %s" % strip.text)
	var w: float = UiTheme.bold().get_string_size(strip.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, strip.get_theme_font_size("font_size")).x
	assert_lte(w, strip.size.x + 0.01, "the stepped header clipped the strip")
	assert_eq(side._name.text, "MUN", "the stepped header lost the club code")


func test_a_missing_flag_starts_the_club_name_at_the_inner_edge() -> void:
	var side := _open_header(DESKTOP, false)
	screen.view["home"] = {"id": "CUSTOM-1", "name": "Custom Club FC", "abbr": "CCF",
		"color": Color(0.8, 0.2, 0.2), "formation": "4-4-2"}
	screen.layout(DESKTOP)
	var pitch: Rect2 = screen.screen._geo["home_pitch"]
	var flag := side.get_node_or_null("Flag0") as TextureRect
	assert_true(flag == null or not flag.visible, "a missing flag node stayed visible")
	assert_eq(side._name.text, "CUSTOM CLUB FC", "the custom header lost its name")
	assert_almost_eq(side._name.position.x, pitch.position.x + 10.0, 0.01,
		"a missing flag left a blank gap before the name")


func test_a_narrow_club_without_a_code_ellipsizes_its_full_name() -> void:
	var side := _open_header(SMALL, true)
	screen.view["home"] = {"id": "CUSTOM-1", "name": "Custom Club FC", "abbr": "",
		"color": Color(0.8, 0.2, 0.2), "formation": "4-4-2"}
	screen.layout(SMALL)
	assert_true(side._name.text.ends_with("…"),
		"a narrow code-less club did not ellipsize its name: %s" % side._name.text)
	assert_false(side._abbr.visible, "a code-less narrow header painted a muted code")


func test_an_impossibly_narrow_header_falls_back_to_the_code() -> void:
	var side := _open_header(Vector2(300.0, 780.0), true)
	assert_eq(side._name.text, "MUN", "the narrowest header did not fall back to the code")
	assert_false(side._abbr.visible, "the narrowest header duplicated the code")
	assert_eq(side._name.get_theme_font_size("font_size"),
		UiTypography.pair(&"lead", &"label").x, "the narrowest header did not step to the lead role")


func test_a_dense_display_grows_the_club_header_band_and_keeps_its_clearance() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 4.0)
	var dense_h: float = PreMatchGeometry.club_door_h(false)
	assert_gt(dense_h, 26.0, "a dense display kept the 26-unit club band")
	_open(DESKTOP, false)
	var geo := screen.screen._geo
	var pitch: Rect2 = geo["home_pitch"]
	var kick: Rect2 = screen.rect_for("kick")
	var back: Rect2 = screen.rect_for("back")
	var club: Rect2 = screen.rect_for("club:ENG-MUN1")
	assert_almost_eq(club.end.y, pitch.position.y, 0.01,
		"the dense club band is not aligned with the pitch")
	assert_gte(club.position.y, maxf(kick.end.y, back.end.y) + 1.0 - 0.01,
		"the dense club band touches the header doors")
	assert_gte(club.position.y, PreMatchGeometry.HEADER - 8.0 + 1.0 - 0.01,
		"the dense club band touches the header rule")
	assert_gte(pitch.size.y, PreMatchGeometry.PITCH_MIN - 0.01,
		"the dense club band squeezed the pitch")
	var side := screen.screen._sides[0] as PreMatchSide
	var strip := side._strip as Label
	var w: float = UiTheme.bold().get_string_size(strip.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		strip.get_theme_font_size("font_size")).x
	assert_lte(w, strip.size.x + 0.01, "the dense header clipped the strip")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_club_header_is_a_band_tall_tap_and_hold_target_that_tints_when_followed() -> void:
	var interest := FakeClubInterest.new(["ENG-MUN1"])
	var fake_season := FakeClubSeason.new(interest)
	var prior := screen.interest.season_of
	screen.interest.season_of = func(): return fake_season
	for vp in [DESKTOP, PHONE]:
		var touch: bool = vp == PHONE
		_open(vp, touch)
		var geo := screen.screen._geo
		var door_h: float = PreMatchGeometry.club_door_h(touch)
		for key in ["home", "away"]:
			var pitch: Rect2 = geo[key + "_pitch"]
			var club := str((screen.view[key] as Dictionary).get("id", ""))
			var rect: Rect2 = screen.rect_for("club:" + club)
			assert_almost_eq(rect.end.y, pitch.position.y, 0.01,
				"the %s club door left the header band at %s" % [key, vp])
			assert_almost_eq(rect.size.y, door_h, 0.01,
				"the %s club door lost its band height at %s" % [key, vp])
			if touch:
				assert_gte(rect.size.y, UiTokens.TAP_H,
					"the %s club door is under a finger at %s" % [key, vp])
			var hit: Dictionary = screen.names.entity_at(rect.get_center())
			assert_eq(str(hit.get("kind", "")), InterestNames.CLUB,
				"the %s club header is not a hold target at %s" % [key, vp])
			assert_eq(str(hit.get("id", "")), club,
				"the %s club header lost its club id at %s" % [key, vp])
			assert_eq(screen.button_at(rect.get_center()), "club:" + club,
				"the %s club header is not a tap door at %s" % [key, vp])
	_open(DESKTOP)
	var side := screen.screen._sides[0] as PreMatchSide
	var home_club := str((screen.view["home"] as Dictionary).get("id", ""))
	assert_eq(home_club, "ENG-MUN1", "the fixture changed under the tint check")
	assert_eq(side._name.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"a followed club name is not gold")
	var away := screen.screen._sides[1] as PreMatchSide
	assert_eq(away._name.get_theme_color("font_color"), UiTheme.color(&"text"),
		"an unfollowed club name took the gold tint")
	interest.followed_ids = []
	screen.interest.on_changed.call()
	screen._sync()
	assert_eq(side._name.get_theme_color("font_color"), UiTheme.color(&"text"),
		"an unfollowed club kept the gold tint")
	screen.interest.season_of = prior


func test_the_interest_marks_read_the_model_snapshot() -> void:
	screen.setup(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null))
	screen.view["followed_clubs"] = ["ENG-MUN1"]
	screen.view["starred_players"] = ["ENG-MUN1-P1"]
	assert_eq(screen.followed_clubs(), {"ENG-MUN1": true},
		"the followed clubs snapshot was not honoured")
	assert_eq(screen.starred(), {"ENG-MUN1-P1": true},
		"the starred players snapshot was not honoured")


func _label_width(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	if font == null:
		return 0.0
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x


func _ink_top(label: Label) -> float:
	return label.position.y


func _ink_bottom(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	return label.position.y + ChromeRhythm.box_h(font, px)


func _long_subplot_item() -> Dictionary:
	return {"kind": "player", "category": "GOLDEN BOOT", "entity_id": "p-long",
		"club_id": "ENG-MUN1", "name": "Alexandros Papadopoulos",
		"fact": "22 goals, 1 clear at the top of the scoring race"}


func test_the_strip_resolves_typography_once_for_measure_fit_and_render() -> void:
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		_narr_open_sub(DESKTOP, false, [_narr_player_item(), _narr_club_item()])
		var cap_px: int = UiTypography.size(&"caption")
		var lab_px: int = UiTypography.size(&"label")
		var sub := screen.screen._sub
		assert_eq(sub._eyebrow.get_theme_font_size("font_size"), cap_px,
			"the eyebrow left the resolved caption size at %s" % density)
		for i in range(2):
			assert_eq(sub._cats[i].get_theme_font_size("font_size"), cap_px,
				"category %d left the resolved caption size at %s" % [i, density])
			assert_eq(sub._entities[i].get_theme_font_size("font_size"), lab_px,
				"entity %d left the resolved label size at %s" % [i, density])
			assert_eq(sub._facts[i].get_theme_font_size("font_size"), lab_px,
				"fact %d left the resolved label size at %s" % [i, density])
		if density > 1.0:
			assert_gt(float(cap_px), 10.0, "a dense caption kept the raw 10 size")
			assert_gt(float(lab_px), 11.0, "a dense label kept the raw 11 size")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_dense_display_shows_the_full_entity_and_fact_without_truncation() -> void:
	for density in [2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		_narr_open_sub(DESKTOP, false, [_narr_player_item(), _narr_club_item()])
		var sub := screen.screen._sub
		var strip: Rect2 = screen.screen._geo["subplots"]
		var lane_end: float = strip.end.x - 12.0
		assert_eq(sub._entities[0].text, "Haaland",
			"a dense display truncated the player name at %s" % density)
		assert_eq(sub._facts[0].text, "— 22 goals, 1 clear at top",
			"a dense display truncated the player fact at %s" % density)
		assert_eq(sub._entities[1].text, "Arsenal",
			"a dense display truncated the club name at %s" % density)
		assert_eq(sub._facts[1].text, "— manager under pressure",
			"a dense display truncated the club fact at %s" % density)
		for i in range(2):
			var entity := sub._entities[i] as Label
			var fact := sub._facts[i] as Label
			var entity_end: float = entity.position.x + _label_width(entity)
			var fact_end: float = fact.position.x + _label_width(fact)
			assert_lte(entity_end, lane_end + 0.01,
				"row %d entity ran past the lane at %s" % [i, density])
			assert_lte(fact_end, lane_end + 0.01,
				"row %d fact ran past the lane at %s" % [i, density])
			assert_gte(fact.position.x, entity_end + 4.0,
				"row %d left no gap before the em-dash at %s" % [i, density])
			assert_gte(_ink_top(entity), strip.position.y - 0.01,
				"row %d entity escaped the strip top at %s" % [i, density])
			assert_lte(_ink_bottom(entity), strip.end.y + 0.01,
				"row %d entity escaped the strip bottom at %s" % [i, density])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_the_strip_height_and_row_height_grow_with_display_density() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var bold := UiTheme.bold()
	var px1: int = UiTypography.size(&"label")
	var h1: float = PreMatchSubplots.row_height()
	assert_eq(h1, maxf(22.0, ceilf(bold.get_height(px1)) + 4.0),
		"the 1x row height ignored the label line height")
	assert_eq(PreMatchSubplots.height(DESKTOP, false, [_narr_player_item()]),
		PreMatchSubplots.ONE_ROW, "a 1x single row lost its 30-unit floor")
	assert_eq(PreMatchSubplots.height(DESKTOP, false,
		[_narr_player_item(), _narr_club_item()]), PreMatchSubplots.TWO_ROWS,
		"a 1x two-row strip lost its 54-unit floor")
	assert_eq(PreMatchSubplots.height(PHONE, true, [_narr_player_item()]),
		UiTokens.TAP_H, "a 1x touch row lost its 44-unit tap floor")
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.5)
	var px2: int = UiTypography.size(&"label")
	var h2: float = PreMatchSubplots.row_height()
	assert_gt(h2, h1, "a dense display kept the 1x row height")
	assert_eq(h2, maxf(22.0, ceilf(bold.get_height(px2)) + 4.0),
		"the dense row height ignored the scaled label line height")
	var one: float = PreMatchSubplots.height(DESKTOP, false, [_narr_player_item()])
	var two: float = PreMatchSubplots.height(DESKTOP, false,
		[_narr_player_item(), _narr_club_item()])
	assert_gte(one, h2 + 2.0 * PreMatchSubplots.PAD_Y - 0.01,
		"the dense single-row strip is shorter than its scaled row")
	assert_gte(two, 2.0 * h2 + PreMatchSubplots.ROW_GAP
		+ 2.0 * PreMatchSubplots.PAD_Y - 0.01,
		"the dense two-row strip is shorter than its scaled rows")
	_narr_open_sub(DESKTOP, false, [_narr_player_item(), _narr_club_item()])
	var sub := screen.screen._sub
	var strip: Rect2 = screen.screen._geo["subplots"]
	for i in range(2):
		var entity := sub._entities[i] as Label
		var cat := sub._cats[i] as Label
		for label in [entity, cat]:
			assert_gte(_ink_top(label as Label), strip.position.y - 0.01,
				"row %d ink escaped the strip top" % i)
			assert_lte(_ink_bottom(label as Label), strip.end.y + 0.01,
				"row %d ink escaped the strip bottom" % i)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_narrow_touch_strip_shows_the_short_eyebrow_and_keeps_the_full_name() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	_narr_open_sub(SMALL, true, [_narr_player_item()])
	var geo: Dictionary = screen.screen._geo
	var strip: Rect2 = geo["subplots"]
	var sub := screen.screen._sub
	assert_eq(sub._eyebrow.text, "WATCH", "a narrow phone kept the long eyebrow")
	assert_eq(float(geo["subplot_h"]), UiTokens.TAP_H,
		"a narrow touch strip lost its tap floor")
	assert_eq(sub._entities[0].text, "Haaland",
		"a narrow phone truncated a name that fits")
	var cat := sub._cats[0] as Label
	var eyebrow := sub._eyebrow as Label
	var eyebrow_end: float = eyebrow.position.x + _label_width(eyebrow)
	assert_gte(cat.position.x, eyebrow_end + 8.0,
		"the narrowed eyebrow collided with the category")
	assert_gte(_label_width(eyebrow), 0.0, "the eyebrow lost its text")
	var entity := sub._entities[0] as Label
	assert_lte(entity.position.x + _label_width(entity), strip.end.x - 12.0 + 0.01,
		"a narrow phone let the name run past the panel")
	assert_gte(_ink_top(entity), strip.position.y - 0.01,
		"the touch row ink escaped the strip top")
	assert_lte(_ink_bottom(entity), strip.end.y + 0.01,
		"the touch row ink escaped the strip bottom")


func test_a_dense_touch_strip_keeps_the_tap_floor_and_full_name() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	_narr_open_sub(SMALL, true, [_narr_player_item()])
	var geo: Dictionary = screen.screen._geo
	var strip: Rect2 = geo["subplots"]
	var sub := screen.screen._sub
	assert_gte(float(geo["subplot_h"]), UiTokens.TAP_H,
		"a dense touch strip dropped below the tap floor")
	assert_eq(sub._entities[0].text, "Haaland",
		"a dense narrow phone truncated a name that fits")
	var entity := sub._entities[0] as Label
	assert_lte(entity.position.x + _label_width(entity), strip.end.x - 12.0 + 0.01,
		"a dense narrow phone let the name run past the panel")
	assert_gte(_ink_top(entity), strip.position.y - 0.01,
		"the dense touch row ink escaped the strip top")
	assert_lte(_ink_bottom(entity), strip.end.y + 0.01,
		"the dense touch row ink escaped the strip bottom")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_long_name_truncates_only_when_the_lane_is_too_narrow() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	_narr_open_sub(DESKTOP, false, [_long_subplot_item()])
	var wide := screen.screen._sub
	assert_eq(wide._entities[0].text, "Alexandros Papadopoulos",
		"a wide desktop truncated a long name that fits")
	assert_eq(wide._facts[0].text, "— 22 goals, 1 clear at the top of the scoring race",
		"a wide desktop truncated a long fact that fits")
	_narr_open_sub(SMALL, true, [_long_subplot_item()])
	var narrow := screen.screen._sub
	var strip: Rect2 = screen.screen._geo["subplots"]
	var lane_end: float = strip.end.x - 12.0
	var entity := narrow._entities[0] as Label
	var fact := narrow._facts[0] as Label
	assert_true(entity.text != "Alexandros Papadopoulos",
		"a narrow lane kept a long name untruncated")
	assert_true(entity.text.ends_with("…"), "the truncated name lost its ellipsis")
	assert_true(entity.text.length() > 2,
		"the narrow lane collapsed the name to a fragment")
	assert_true(fact.visible and fact.text.begins_with("— "),
		"the truncated row lost its fact")
	var entity_end: float = entity.position.x + _label_width(entity)
	assert_lte(entity_end, lane_end + 0.01, "the narrow entity ran past the lane")
	assert_lte(fact.position.x + _label_width(fact), lane_end + 0.01,
		"the narrow fact ran past the lane")
	assert_gte(fact.position.x, entity_end + 4.0,
		"the narrow row left no gap before the em-dash")


func _no_fact_long_item() -> Dictionary:
	return {"kind": "player", "category": "GOLDEN BOOT", "entity_id": "p-long",
		"club_id": "ENG-MUN1", "name": "Alexandros Papadopoulos-Constantinou",
		"fact": ""}


func test_a_row_without_a_fact_gives_the_entity_the_whole_remaining_lane() -> void:
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var item := _no_fact_long_item()
		_narr_open_sub(SMALL, true, [item])
		var sub := screen.screen._sub
		var strip: Rect2 = screen.screen._geo["subplots"]
		var lane_end: float = strip.end.x - 12.0
		var cat := sub._cats[0] as Label
		var entity := sub._entities[0] as Label
		var fact := sub._facts[0] as Label
		var lab_px: int = UiTypography.size(&"label")
		var bold: Font = entity.get_theme_font("font")
		var name := str(item["name"])
		var x: float = cat.position.x + _label_width(cat) + PreMatchSubplots.CAT_GAP
		var remaining: float = lane_end - x
		var natural: float = bold.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, lab_px).x
		assert_gt(natural,
			maxf(remaining * PreMatchSubplots.ENTITY_SHARE, PreMatchSubplots.ENTITY_FLOOR),
			"the no-fact fixture name did not exceed the half-lane cap at %s" % density)
		assert_eq(entity.text, LeagueColumns.fit_name(name, bold, lab_px, remaining),
			"a no-fact row did not fit its entity to the whole remaining lane at %s" % density)
		assert_lte(entity.position.x + _label_width(entity), lane_end + 0.01,
			"a no-fact entity ran past the lane at %s" % density)
		assert_false(fact.visible, "a no-fact row drew a fact at %s" % density)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)

