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
			assert_eq(
				screen.rect_for("back"),
				LeagueExtra.back_rect(touch),
				"BACK left the header lane at %s (touch %s)" % [vp, touch]
			)
	for vp in [PHONE, SMALL]:
		_open(vp, true)
		for item in screen.buttons:
			if str(item["id"]).begins_with("player:"):
				continue
			assert_gte(
				(item["rect"] as Rect2).size.y,
				UiChrome.TAP_H,
				"%s is under a finger at %s" % [item["id"], vp]
			)


func test_the_columns_stack_in_order_and_leave_a_gutter() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var geo := PreMatchView.geometry(vp, screen.touch)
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
			home.position.x, PreMatchView.GUTTER, 0.01, "the home column left its gutter at %s" % vp
		)
		assert_gte(
			away.position.x - home.end.x,
			PreMatchView.GUTTER - 0.01,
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
	assert_lte(skip.end.y, PreMatchView.HEADER + 0.01, "SKIP fell out of the header")
	assert_lte(kick.end.y, PreMatchView.HEADER + 0.01, "CONTINUE fell out of the header")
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
	var geo := PreMatchView.geometry(DESKTOP, false, true)
	assert_almost_eq(
		(geo["news"] as Rect2).end.y,
		DESKTOP.y - 12.0,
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
	var room: float = (PreMatchView.geometry(PHONE, true)["home_quote"] as Rect2).size.x - 20.0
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
		(PreMatchView.geometry(SMALL, true)["home_pitch"] as Rect2).size.x + 0.01,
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
