extends GdToolsTest

const DESK := Vector2(1600.0, 900.0)
const PHONE := Vector2(411.0, 914.0)


class FakeScreen extends Control:
	var touch := false
	var vp := Vector2(913.0, 411.0)

	func design_vp() -> Vector2:
		return vp


func _sync(density: float) -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, density)


func after_each() -> void:
	_sync(1.0)


func after_all() -> void:
	_sync(1.0)


func _arc() -> Dictionary:
	return {
		"family": "hot_seat",
		"badge": "HOT SEAT · PRESSURE",
		"tone": "soft",
		"earlier": 2,
		"club_id": "",
		"club_name": "Petrocub Hîncești",
		"competition_name": "UEFA EUROPA CONFERENCE LEAGUE",
		"manager_id": "M1",
		"manager_name": "Maximilian-Philippe Arnold",
		"headline": "Knockout tie decided on penalties after four goals",
		"subline": "Derby day · four goals · penalties decided it",
		"beats": [
			{"date": "2026-08-15", "text": "Board backs the manager · review after defeat"},
			{"date": "2026-08-22", "text": "Fourth straight league defeat · pressure builds"},
		],
	}


func _label_need(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	if font == null or px <= 0:
		return 0.0
	if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		return font.get_ascent(px) + font.get_descent(px)
	return font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
		maxf(label.size.x, 1.0), px).y


func _pulse_view(touch: bool) -> Dictionary:
	return {
		"touch": touch,
		"lens_chips": [{"id": "world", "label": "WORLD", "selected": true}],
		"category_chips": [{"id": "all", "label": "ALL", "selected": true}],
		"arcs": [],
		"empty": {"text": "NO ARCS FOR YOUR TEAMS · SWITCH TO WORLD TO BROWSE ALL LEAGUES",
			"action": {"id": "pulse:lens:world", "label": "SHOW WORLD"}},
	}


func test_pulse_cards_and_chips_scale_with_display_density() -> void:
	var heights := {}
	for density in [1.0, 2.0]:
		_sync(density)
		var arc := _arc()
		var width := 360.0
		var height := PulseArcCard.measure(arc, width, false)
		heights[density] = height
		var card := PulseArcCard.new()
		add_child(card)
		card.show_arc(arc, width, false)
		assert_almost_eq(card.size.y, height, 0.01,
			"the card size drifted from its measure at %s" % density)
		var painted := 0
		for raw in card.get_children():
			if not (raw is Label):
				continue
			var lbl := raw as Label
			if not lbl.visible or lbl.text == "":
				continue
			painted += 1
			assert_gte(lbl.size.y, _label_need(lbl) - 0.01,
				"label %s clipped its text at %s" % [str(lbl.name), density])
			assert_gte(lbl.position.y, -0.01,
				"label %s left the card top at %s" % [str(lbl.name), density])
			assert_lte(lbl.position.y + lbl.size.y, card.size.y + 0.01,
				"label %s left the card bottom at %s" % [str(lbl.name), density])
		assert_gte(painted, 6, "the card painted too few labels at %s" % density)
		card.free()
		var chip_h := LeaguePulseSheet.chip_height(true)
		var pill_font := UiTypography.font(PulsePill.SIZE)
		assert_gte(chip_h, UiChrome.TAP_H, "the touch chip fell under the tap floor")
		assert_gte(chip_h, ChromeRhythm.box_h(pill_font, PulsePill.SIZE) + 6.0 - 0.01,
			"the chip lost its inner border padding at %s" % density)
		var items := LeaguePulseSheet.new().layout(PHONE, _pulse_view(true))
		var chips := 0
		var buttons := 0
		for raw in items:
			var item: Dictionary = raw
			var rect: Rect2 = item["rect"]
			var kind := str(item.get("kind", ""))
			if kind == "pulse_chip":
				chips += 1
				assert_almost_eq(rect.size.y, chip_h, 0.01,
					"a chip ignored the scaled height at %s" % density)
			elif kind == "pulse_button":
				buttons += 1
				assert_almost_eq(rect.size.y, chip_h, 0.01,
					"the empty action ignored the scaled height at %s" % density)
			elif kind == "note":
				var need := LeaguePulseSheet.note_height(str(item.get("label", "")),
					rect.size.x, 0.0)
				assert_gte(rect.size.y, need - 0.01,
					"the empty note clipped its copy at %s" % density)
		assert_eq(chips, 2, "the sheet lost a filter chip at %s" % density)
		assert_eq(buttons, 1, "the sheet lost its empty action at %s" % density)
	assert_gt(float(heights[2.0]), float(heights[1.0]),
		"the pulse card did not grow at 2x density")


func test_reason_layer_rows_and_pill_scale_with_density() -> void:
	var row_heights := {}
	for density in [1.0, 2.0]:
		_sync(density)
		var row_h := LeagueReasonLayer.row_height()
		row_heights[density] = row_h
		var px := UiTypography.size(&"caption")
		assert_gte(row_h, ChromeRhythm.box_h(UiTypography.font(&"caption"), &"caption") - 0.01,
			"the tray row lost its line box at %s" % density)
		assert_gte(row_h, float(px) * 1.4 - 0.01,
			"the tray row could overlap its labels at %s" % density)
		var pill := LeagueReasonLayer.pill_height(true)
		assert_gte(pill, UiChrome.TAP_H, "the touch pill fell under the tap floor")
		assert_gte(pill,
			ChromeRhythm.box_h(UiTypography.font(&"label"), &"label") + 6.0 - 0.01,
			"the pill lost its inner border padding at %s" % density)
		var layer := LeagueReasonLayer.new()
		add_child(layer)
		layer._paint_rows(Rect2(0.0, 0.0, 420.0, 160.0), [],
			["FIRST LINE", "SECOND LINE"])
		var labels: Array = []
		for raw in layer.get_children():
			if raw is Label and (raw as Label).visible:
				labels.append(raw)
		assert_eq(labels.size(), 2, "the tray painted the wrong line count")
		var first := labels[0] as Label
		var second := labels[1] as Label
		assert_gte(first.position.y, -0.01, "the first tray line left the tray")
		assert_lte(first.position.y + first.size.y, second.position.y + 0.01,
			"the tray rows overlapped at %s" % density)
		assert_lte(second.position.y + second.size.y, 160.0 - 0.01,
			"the second tray line left the tray at %s" % density)
		layer.free()
	assert_gt(float(row_heights[2.0]), float(row_heights[1.0]),
		"the tray rows did not grow at 2x density")


func test_watch_confirm_grows_and_keeps_tap_floors_at_every_scale() -> void:
	var heights := {}
	for density in [1.0, 2.0]:
		_sync(density)
		var stub := FakeScreen.new()
		add_child(stub)
		stub.touch = true
		var sheet := LeagueWatchConfirm.new()
		add_child(sheet)
		sheet.ask(stub, {"id": "gw01-A-B", "home_abbr": "A", "away_abbr": "B"},
			[{"id": "A", "abbr": "A", "watch": true},
				{"id": "B", "abbr": "B", "watch": true}])
		var row_h := LeagueWatchConfirmView.row_height(true)
		for raw in sheet._options:
			var option := raw as TickButton
			if not option.visible:
				continue
			assert_gte(option.size.y, UiChrome.TAP_H,
				"an option fell under the tap floor at %s" % density)
			assert_gte(option.size.y, row_h - 0.01,
				"an option ignored its scaled row at %s" % density)
			var text := option.get_node("Text") as Label
			assert_gte(option.size.y, _label_need(text) + 6.0 - 0.01,
				"an option lost its border clearance at %s" % density)
		assert_gte(sheet._ok.size.y, UiChrome.TAP_H,
			"confirm fell under the tap floor at %s" % density)
		assert_gte(sheet._no.size.y, UiChrome.TAP_H,
			"cancel fell under the tap floor at %s" % density)
		assert_gte(sheet._ok.size.y, LeagueWatchConfirmView.door_height(true) - 0.01,
			"confirm ignored its scaled door at %s" % density)
		assert_gte(sheet._title_label.custom_minimum_size.y,
			LeagueWatchConfirmView.title_min_height() - 0.01,
			"the title lost its scaled floor at %s" % density)
		assert_gte(sheet._body_label.custom_minimum_size.y,
			LeagueWatchConfirmView.body_min_height() - 0.01,
			"the body lost its scaled floor at %s" % density)
		heights[density] = sheet._panel.custom_minimum_size.y
		sheet.free()
		stub.free()
	assert_gt(float(heights[2.0]), float(heights[1.0]),
		"the confirm sheet did not grow at 2x density")


func test_dev_examples_scales_rows_cards_and_legend_rows() -> void:
	var cards := {}
	var intros := {}
	for density in [1.0, 2.0]:
		_sync(density)
		var desk := DevExamplesLayout.build_layout(DESK, false)
		var phone := DevExamplesLayout.build_layout(PHONE, true)
		var short := DevExamplesLayout.build_layout(Vector2(914.0, 411.0), true)
		cards[density] = float(desk["card_h"])
		intros[density] = (desk["intro"] as Rect2).size.y
		assert_gte(float(desk["card_h"]), DevExamplesLayout.CARD_H - 0.01,
			"the desktop card fell under its floor at %s" % density)
		for raw in desk["cards"]:
			var rect: Rect2 = raw
			assert_almost_eq(rect.size.y, float(desk["card_h"]), 0.01,
				"a card left its row height at %s" % density)
		assert_gte((desk["close"] as Rect2).size.y,
			DevExamplesLayout.CLOSE_DESK - 0.01,
			"the desktop close button lost its target at %s" % density)
		assert_gte((phone["close"] as Rect2).size.y, UiChrome.TAP_H - 0.01,
			"the phone close button fell under the tap floor at %s" % density)
		assert_lte((phone["panel"] as Rect2).size.y, PHONE.y - 32.0 + 0.01,
			"the phone sheet ran past the viewport at %s" % density)
		assert_lte((short["panel"] as Rect2).size.y, 411.0 - 32.0 + 0.01,
			"the short phone sheet ran past the viewport at %s" % density)
		assert_gt(float(short["max_scroll"]), 0.0,
			"the short phone body did not overflow at %s" % density)
		var row_h := DevExamplesLayout.legend_row_h()
		var px := UiTypography.size(&"caption")
		assert_gte(row_h, float(px) * 1.4 - 0.01,
			"a legend row could overlap its labels at %s" % density)
		var plan := DevExamplesLayout.legend_plan(339.0)
		var rows: Array = plan["rows"]
		assert_almost_eq(float(plan["height"]), row_h * float(rows.size()), 0.01,
			"the legend height drifted at %s" % density)
		var font := UiTypography.font(&"caption")
		var inner_w := 840.0 - 2.0 * DevExamplesLayout.PAD
		var need := font.get_multiline_string_size(DevExamplesLayout.INTRO_TEXT,
			HORIZONTAL_ALIGNMENT_LEFT, inner_w, px).y
		assert_gte((desk["intro"] as Rect2).size.y, ceilf(need) - 0.01,
			"the intro clipped its copy at %s" % density)
		var sheet := DevExamplesSheet.new()
		add_child(sheet)
		sheet._build_legend(plan)
		for raw in sheet._legend.get_children():
			if not (raw is Label):
				continue
			var lbl := raw as Label
			assert_gte(lbl.position.y, -0.01,
				"a legend label left its row top at %s" % density)
			assert_lte(lbl.position.y + lbl.size.y, row_h * float(rows.size()) + 0.01,
				"a legend label left the legend box at %s" % density)
		sheet.free()
	assert_gt(float(cards[2.0]), float(cards[1.0]),
		"the example cards did not grow at 2x density")
	assert_gt(float(intros[2.0]), float(intros[1.0]),
		"the intro line did not grow at 2x density")
