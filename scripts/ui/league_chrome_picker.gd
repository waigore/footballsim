class_name LeagueChromePicker
extends RefCounted


const WINNER_MODES: Array = [["draw", "ALLOW DRAW"], ["extra", "EXTRA TIME & PENS"]]

const WINNER_H := 24.0
const WINNER_GAP := 14.0

const PICKER_CHIP_H := 24.0
const TAP_POSE_MIN_H := 340.0
const PICKER_CHIP_GAP := 8.0
const PICKER_CHIP_MIN_W := 44.0
const PICKER_PAGE_MIN_W := 56.0
const PICKER_STEP_W := 44.0

const DOOR_H := 50.0
const DOOR_ROLE := &"lead"
const DOOR_HINT_ROLE := &"caption"
const CONTROL_GAP := 8.0
const CARD_MAX_H := 250.0
const CARD_MIN_H := 90.0
const CARD_GAP := 6.0
const CARD_W_FACTOR := 0.30
const CARD_W_MAX := 460.0
const CARD_H_FACTOR := 0.32
const CARD_TOP_FACTOR := 0.42
const CARD_GAP_FACTOR := 0.14
const CARD_GAP_MIN := 130.0
const CARD_GAP_MAX := 220.0
const ARROW := 46.0
const ARROW_GAP := 12.0
const ARROW_PAIR_GAP := 8.0
const ARROW_BELOW := 6.0
const COUNT_SIZE := &"caption"
const COUNT_MIN_ROOM := 80.0
const COUNT_PAD := 16.0
const BACK_X := 24.0
const BACK_W := 116.0
const LEAGUE_W := 138.0
const HEADER_H := 44.0
const HEADER_Y := 12.0


static func winner_rects(vp: Vector2, card_bottom: float, touch := false) -> Array:
	var w: float = minf(150.0, (vp.x - 48.0) * 0.5)
	var h: float = UiChrome.tap_h(WINNER_H, touch)
	var out: Array = []
	for i in range(WINNER_MODES.size()):
		out.append({"id": str(WINNER_MODES[i][0]), "label": str(WINNER_MODES[i][1]),
			"rect": Rect2(vp.x * 0.5 - w - 4.0 + float(i) * (w + 8.0),
				card_bottom + WINNER_GAP, w, h)})
	return out


static func winner_bottom(card_bottom: float, touch := false) -> float:
	return card_bottom + WINNER_GAP + UiChrome.tap_h(WINNER_H, touch)


static func tap_pose(vp: Vector2, touch: bool) -> bool:
	return touch and vp.y >= TAP_POSE_MIN_H


static func picker_chip_h(vp: Vector2, touch: bool) -> float:
	return UiChrome.tap_h(PICKER_CHIP_H, tap_pose(vp, touch))


static func picker_header(vp: Vector2, touch := false) -> Dictionary:
	var compact: bool = vp.y < LeagueChrome.COMPACT_H
	var chip_h: float = picker_chip_h(vp, touch)
	var tap: bool = tap_pose(vp, touch)
	var tight: bool = tap or compact
	if tight:
		var chips_y: float = LeagueChrome.HEADER + 2.0
		var rule_y: float = chips_y + chip_h + 8.0
		return {
			"compact": compact,
			"title": not compact,
			"tap": tap,
			"tight": tight,
			"chip_h": chip_h,
			"wordmark_y": 14.0,
			"rule_y": rule_y,
			"chips_y": chips_y,
			"title_y": rule_y + 26.0,
			"title_size": &"headline" if compact else &"hero",
			"rule_w": 48.0 if compact else 54.0,
		}
	var rule_y: float = vp.y * 0.185
	return {
		"compact": compact,
		"title": true,
		"tap": tap,
		"tight": tight,
		"chip_h": chip_h,
		"wordmark_y": vp.y * 0.105,
		"rule_y": rule_y,
		"chips_y": rule_y - chip_h - 6.0,
		"title_y": vp.y * 0.235,
		"title_size": &"hero",
		"rule_w": 54.0,
	}


static func picker_chips_band(vp: Vector2, touch := false) -> Rect2:
	var head: Dictionary = picker_header(vp, touch)
	return Rect2(24.0, float(head["chips_y"]), vp.x - 48.0, float(head["chip_h"]))


static func picker_chip_page(vp: Vector2, count: int) -> int:
	var room := vp.x - 48.0
	if PICKER_CHIP_MIN_W * float(count) + PICKER_CHIP_GAP * float(count - 1) <= room:
		return count
	var inner := room - 2.0 * (PICKER_STEP_W + PICKER_CHIP_GAP)
	return maxi(1, int((inner + PICKER_CHIP_GAP) / (PICKER_PAGE_MIN_W + PICKER_CHIP_GAP)))


static func picker_chip_first(first: int, page: int, count: int, index := -1) -> int:
	var out := first
	if index >= 0 and index < out:
		out = index
	elif index >= 0 and index >= out + page:
		out = index - page + 1
	return clampi(out, 0, maxi(0, count - page))


static func picker_step_rects(vp: Vector2, touch := false) -> Array:
	var band := picker_chips_band(vp, touch)
	return [Rect2(band.position.x, band.position.y, PICKER_STEP_W, band.size.y),
		Rect2(band.end.x - PICKER_STEP_W, band.position.y, PICKER_STEP_W, band.size.y)]


static func picker_chip_rects(vp: Vector2, count: int, touch := false, first := 0) -> Array:
	var out: Array = []
	if count <= 0:
		return out
	var band := picker_chips_band(vp, touch)
	var page := picker_chip_page(vp, count)
	if page >= count:
		var w: float = minf(150.0, (band.size.x - PICKER_CHIP_GAP * float(count - 1)) / float(count))
		var total := w * float(count) + PICKER_CHIP_GAP * float(count - 1)
		var x := band.position.x + maxf(0.0, (band.size.x - total) * 0.5)
		for i in range(count):
			out.append(Rect2(x, band.position.y, w, band.size.y))
			x += w + PICKER_CHIP_GAP
		return out
	var start := picker_chip_first(first, page, count)
	var left := band.position.x + PICKER_STEP_W + PICKER_CHIP_GAP
	var inner := band.size.x - 2.0 * (PICKER_STEP_W + PICKER_CHIP_GAP)
	var pw := (inner - PICKER_CHIP_GAP * float(page - 1)) / float(page)
	for i in range(count):
		if i < start or i >= start + page:
			out.append(Rect2())
			continue
		var x := left + float(i - start) * (pw + PICKER_CHIP_GAP)
		out.append(Rect2(x, band.position.y, pw, band.size.y))
	return out


static func card_width(vp: Vector2) -> float:
	return minf(vp.x * CARD_W_FACTOR, CARD_W_MAX)


static func picker_side_gap(vp: Vector2, touch: bool, header_bottom: float) -> float:
	var font: Font = UiTypography.font(&"caption")
	var px: int = UiTypography.size(&"caption")
	var h: float = font.get_height(px) if font != null else float(px)
	var band := picker_chips_band(vp, touch)
	return maxf(CARD_GAP, band.end.y + h + 2.0 - header_bottom)


static func card_gap(vp: Vector2) -> float:
	return clampf(vp.x * CARD_GAP_FACTOR, CARD_GAP_MIN, CARD_GAP_MAX)


static func card_xs(vp: Vector2) -> Array:
	var w := card_width(vp)
	var g := card_gap(vp)
	return [vp.x * 0.5 - g * 0.5 - w, vp.x * 0.5 + g * 0.5]


static func arrows_under(vp: Vector2) -> bool:
	var xs := card_xs(vp)
	var w := card_width(vp)
	return float(xs[0]) - ARROW - ARROW_GAP < 0.0 \
		or float(xs[1]) + w + ARROW + ARROW_GAP > vp.x


static func door_height(touch := false) -> float:
	var sizes: Vector2i = UiTypography.pair(DOOR_ROLE, DOOR_HINT_ROLE)
	var span: float = ChromeRhythm.box_h(UiTypography.font(DOOR_ROLE), sizes.x)
	if not touch:
		span += ChromeRhythm.ROW_PAD \
			+ ChromeRhythm.box_h(UiTypography.font(DOOR_HINT_ROLE), sizes.y)
	return UiChrome.tap_h(maxf(DOOR_H, span + ChromeRhythm.INSET_Y * 2.0), touch)


static func picker_doors(vp: Vector2, card_bottom: float, touch := false,
		floor_y := -1.0) -> Array:
	var bw: float = minf(190.0, (vp.x - 32.0) * 0.5 - 4.0)
	var bh: float = door_height(touch)
	var lowest: float = winner_bottom(card_bottom, touch) + 10.0
	var base: float = floor_y if floor_y >= 0.0 \
		else ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 8.0
	var highest: float = maxf(base - bh, 0.0)
	var by: float = clampf(card_bottom + 54.0, lowest, highest)
	return [
		{"id": "confirm", "rect": Rect2(vp.x * 0.5 - bw - 8.0, by, bw, bh)},
		{"id": "random", "rect": Rect2(vp.x * 0.5 + 8.0, by, bw, bh)},
	]


static func picker_tip(touch: bool, has_save: bool) -> Array:
	if not has_save:
		return ["", ""]
	if touch:
		return ["LONG-PRESS A CLUB CARD TO FOLLOW", "LONG-PRESS A CLUB TO FOLLOW"]
	return ["HOLD A CLUB CARD TO FOLLOW", "HOLD A CLUB TO FOLLOW"]


static func picker_count_place(vp: Vector2, line: String, head: Dictionary) -> Dictionary:
	var font := UiTheme.medium()
	var text_w: float = font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.size(COUNT_SIZE)).x
	var back_end: float = BACK_X + BACK_W
	var league_x: float = vp.x - BACK_X - LEAGUE_W
	var room: float = league_x - back_end - COUNT_PAD * 2.0
	var under: bool = room < COUNT_MIN_ROOM or text_w > room
	var line_h: float = ChromeRhythm.box_h(font, COUNT_SIZE) + 4.0
	if under:
		var y: float = float(head["rule_y"]) + 6.0
		if bool(head["title"]):
			var bold := UiTheme.bold()
			var size: int = UiTypography.size(head["title_size"])
			var top: float = float(head["title_y"]) - bold.get_ascent(size)
			y = top + float(size) * 1.3 + 4.0
		return {"under": true, "rect": Rect2(BACK_X, y, maxf(vp.x - BACK_X * 2.0, 1.0),
			line_h)}
	var cy: float = HEADER_Y + HEADER_H * 0.5
	return {"under": false, "rect": Rect2(back_end + COUNT_PAD, cy - line_h * 0.5,
		maxf(room, 1.0), line_h)}


static func picker_header_bottom(vp: Vector2, touch: bool, head: Dictionary,
		count: Dictionary) -> float:
	var band := picker_chips_band(vp, touch)
	var bottom: float = maxf(band.end.y, float(head["rule_y"]))
	if bool(head["title"]):
		var bold := UiTheme.bold()
		var size: int = UiTypography.size(head["title_size"])
		bottom = maxf(bottom, float(head["title_y"]) - bold.get_ascent(size)
			+ float(size) * 1.3)
	var rect: Rect2 = count["rect"]
	bottom = maxf(bottom, rect.end.y + 4.0)
	return bottom


static func picker_vertical(vp: Vector2, touch: bool, header_bottom: float, floor_y: float,
		under: bool) -> Dictionary:
	var want: float = minf(vp.y * CARD_H_FACTOR, CARD_MAX_H)
	var winner_h: float = UiChrome.tap_h(WINNER_H, touch)
	var door_h: float = door_height(touch)
	var arrows: float = ARROW + ARROW_BELOW if under else 0.0
	var extra_two: float = arrows + WINNER_GAP + winner_h + 10.0 + door_h
	var extra_one: float = arrows + CONTROL_GAP + door_h
	var top: float = header_bottom + picker_side_gap(vp, touch, header_bottom)
	var avail_two: float = floor_y - extra_two - top
	var one_row: bool = avail_two < minf(want, CARD_MIN_H)
	var extra: float = extra_one if one_row else extra_two
	var avail: float = maxf(floor_y - extra - top, 0.0)
	var card_h: float = clampf(minf(want, avail), 0.0, CARD_MAX_H)
	var card_y: float = clampf(vp.y * CARD_TOP_FACTOR - card_h * 0.5, top,
		maxf(floor_y - extra - card_h, top))
	var card_bottom: float = card_y + card_h
	var anchor: float = card_bottom + arrows
	var xs := card_xs(vp)
	var cards: Array = [Rect2(float(xs[0]), card_y, card_width(vp), card_h),
		Rect2(float(xs[1]), card_y, card_width(vp), card_h)]
	var winner_specs: Array = []
	var door_specs: Array = []
	if one_row:
		var w: float = (vp.x - 48.0 - 3.0 * CONTROL_GAP) / 4.0
		var y: float = floor_y - door_h
		var labels: Array = [["win", "draw", "ALLOW DRAW"],
			["win", "extra", "EXTRA TIME & PENS"], ["door", "confirm", "KICK OFF"],
			["door", "random", "RANDOM"]]
		for i in range(4):
			var r := Rect2(24.0 + float(i) * (w + CONTROL_GAP), y, w, door_h)
			if str(labels[i][0]) == "win":
				winner_specs.append({"id": str(labels[i][1]), "label": str(labels[i][2]),
					"rect": r})
			else:
				door_specs.append({"id": str(labels[i][1]), "rect": r})
	else:
		winner_specs = winner_rects(vp, anchor, touch)
		door_specs = picker_doors(vp, anchor, touch, floor_y)
	return {"one_row": one_row, "cards": cards, "card_h": card_h, "card_y": card_y,
		"card_bottom": card_bottom, "avail": avail, "winner_specs": winner_specs,
		"door_specs": door_specs}


static func picker_arrow_specs(vp: Vector2, cards: Array, under: bool) -> Array:
	var out: Array = []
	if under:
		var card0: Rect2 = cards[0]
		var card1: Rect2 = cards[1]
		var pair: float = ARROW * 2.0 + ARROW_PAIR_GAP
		var y: float = card0.end.y + ARROW_BELOW
		var keys: Array = [["home_prev", "home_next"], ["away_prev", "away_next"]]
		for side in range(2):
			var card: Rect2 = card0 if side == 0 else card1
			var left: float = clampf(card.position.x + card.size.x * 0.5 - pair * 0.5,
				0.0, maxf(vp.x - pair, 0.0))
			for i in range(2):
				out.append({"id": str(keys[side][i]), "rect": Rect2(
					left + float(i) * (ARROW + ARROW_PAIR_GAP), y, ARROW, ARROW)})
		return out
	var card0: Rect2 = cards[0]
	var card1: Rect2 = cards[1]
	var ay: float = card0.position.y + card0.size.y * 0.5 - ARROW * 0.5
	out.append({"id": "home_prev", "rect": Rect2(card0.position.x - ARROW - ARROW_GAP,
		ay, ARROW, ARROW)})
	out.append({"id": "home_next", "rect": Rect2(card0.end.x + ARROW_GAP, ay,
		ARROW, ARROW)})
	out.append({"id": "away_prev", "rect": Rect2(card1.position.x - ARROW - ARROW_GAP,
		ay, ARROW, ARROW)})
	out.append({"id": "away_next", "rect": Rect2(card1.end.x + ARROW_GAP, ay,
		ARROW, ARROW)})
	return out


static func picker_plan(vp: Vector2, touch: bool, line: String, has_save: bool,
		has_context: bool) -> Dictionary:
	var head := picker_header(vp, touch)
	var count := picker_count_place(vp, line, head)
	var header_bottom := picker_header_bottom(vp, touch, head, count)
	var tip := picker_tip(touch, has_save)
	var bar_ready := StatusBarLayout.shows(vp, false, has_context, str(tip[0]) != "")
	var safe: float = DisplayCaps.safe_bottom(vp)
	var floor_bar: float = StatusBarLayout.content_bottom(vp, safe, UiTheme.medium(),
		bar_ready)
	var floor_plain: float = ChromeRhythm.usable_bottom(vp, safe)
	var under := arrows_under(vp)
	var want: float = minf(vp.y * CARD_H_FACTOR, CARD_MAX_H)
	var plan := picker_vertical(vp, touch, header_bottom,
		floor_bar if bar_ready else floor_plain, under)
	var bar_shown := bar_ready
	if bar_ready and float(plan["avail"]) < minf(want, CARD_MIN_H):
		bar_shown = false
		plan = picker_vertical(vp, touch, header_bottom, floor_plain, under)
	plan["head"] = head
	plan["count"] = count
	plan["line"] = line
	plan["header_bottom"] = header_bottom
	plan["bar_ready"] = bar_ready
	plan["bar_shown"] = bar_shown
	plan["tip"] = tip
	plan["under"] = under
	plan["floor"] = floor_bar if bar_shown else floor_plain
	plan["floor_bar"] = floor_bar
	plan["floor_plain"] = floor_plain
	plan["arrow_specs"] = picker_arrow_specs(vp, plan["cards"], under)
	return plan
