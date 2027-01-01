class_name InterestNewsGeometry
extends RefCounted


const BADGE_SIZE := &"caption"
const DATE_SIZE := &"caption"
const CLUB_SIZE := &"caption"
const HEAD_SIZE := &"body"
const DETAIL_SIZE := &"caption"
const STAGE_SIZE := &"caption"
const STRIPE_W := 3.0
const INSET := 14.0
const EDGE := 12.0
const CLEAR_AIR := 8.0
const FLAT_TOP := 8.0
const FLAT_BOTTOM := 16.0
const FLAT_FLAG_H := 11.0
const FLAT_FLAG_GAP := 6.0
const SAGA_TOP := 8.0
const RATIONALE_LINE := 14.0
const RULE_BLOCK := 12.0
const STAGE_LINE := 14.0
const STAGE_GAP := 2.0
const SAGA_BOTTOM := 10.0


static func caption_px() -> int:
	return UiTypography.size(BADGE_SIZE)


static func caption_font() -> Font:
	return UiTypography.font(BADGE_SIZE)


static func pair_sizes() -> Vector2i:
	return UiTypography.pair(HEAD_SIZE, DETAIL_SIZE)


static func flag_h() -> float:
	return maxf(FLAT_FLAG_H, float(caption_px()))


static func _line_h(floor: float, role: StringName) -> float:
	return maxf(floor, ChromeRhythm.box_h(UiTypography.font(role),
		UiTypography.size(role)) + 2.0)


static func rationale_line() -> float:
	return _line_h(RATIONALE_LINE, DETAIL_SIZE)


static func stage_line() -> float:
	return _line_h(STAGE_LINE, STAGE_SIZE)


static func flat_baselines() -> Array:
	var px := caption_px()
	var pair := pair_sizes()
	var font := caption_font()
	var badge_y := FLAT_TOP + ChromeRhythm.ascent(font, px)
	var club_y := ChromeRhythm.stack_y(badge_y, font, px, px, CLEAR_AIR)
	var head_y := ChromeRhythm.stack_y(club_y, font, px, pair.x, CLEAR_AIR)
	var detail_y := ChromeRhythm.stack_y(head_y, font, pair.x, pair.y, CLEAR_AIR)
	return [badge_y, club_y, head_y, detail_y]


static func flat_height(design_h: float) -> float:
	var bases := flat_baselines()
	var pair := pair_sizes()
	var used := float(bases[3]) + ChromeRhythm.descent(caption_font(), pair.y) \
		+ FLAT_BOTTOM
	return maxf(design_h, used)


static func measure_saga(event: Dictionary, width: float) -> float:
	return float(saga_layout(event, width)["height"])


static func stacked(event: Dictionary, width: float) -> bool:
	var seller := str(event.get("seller_name", "")).to_upper()
	var buyer := str(event.get("buyer_name", "")).to_upper()
	if seller == "" or buyer == "":
		return false
	var px := caption_px()
	var font := caption_font()
	var flag_w: float = EntityLabel.flag_box(flag_h()).x
	var span: float = flag_w + FLAT_FLAG_GAP + ChromeRhythm.width(font, seller, px) \
		+ CLEAR_AIR + ChromeRhythm.width(font, "→", px) + CLEAR_AIR + flag_w \
		+ FLAT_FLAG_GAP + ChromeRhythm.width(font, buyer, px)
	return span > maxf(width - EDGE - INSET, 80.0)


static func _stage_lines(text: String, width: float) -> int:
	return WikiWrap.lines(caption_font(), text, caption_px(), width)


static func _rationale_lines(text: String, width: float) -> int:
	return WikiWrap.lines(UiTypography.font(DETAIL_SIZE), text,
		UiTypography.size(DETAIL_SIZE), width)


static func _stage_rows(event: Dictionary, avail: float, top: float) -> Dictionary:
	var line_h := stage_line()
	var rows: Array = []
	var cursor := top
	for raw in event.get("stages", []):
		var stage: Dictionary = raw
		var text := "%s  %s" % [str(stage.get("date_label", "")),
			str(stage.get("text", ""))]
		var lines := _stage_lines(text, avail)
		var height := float(lines) * line_h
		rows.append({"top": cursor, "height": height})
		cursor += height + STAGE_GAP
	return {"rows": rows, "end": cursor}


static func saga_layout(event: Dictionary, width: float) -> Dictionary:
	var px := caption_px()
	var pair := pair_sizes()
	var font := caption_font()
	var avail := maxf(width - EDGE - INSET, 80.0)
	var badge_y := SAGA_TOP + ChromeRhythm.ascent(font, px)
	var new_y := ChromeRhythm.stack_y(badge_y, font, px, px, CLEAR_AIR)
	var head_y := ChromeRhythm.stack_y(new_y, font, px, pair.x, CLEAR_AIR)
	var stacked_move := stacked(event, width)
	var move_top := head_y + ChromeRhythm.descent(UiTypography.font(HEAD_SIZE), pair.x) \
		+ CLEAR_AIR
	var seller_y := move_top + ChromeRhythm.ascent(font, px)
	var arrow_y := seller_y
	var buyer_y := seller_y
	if stacked_move:
		arrow_y = ChromeRhythm.stack_y(seller_y, font, px, px, CLEAR_AIR)
		buyer_y = ChromeRhythm.stack_y(arrow_y, font, px, px, CLEAR_AIR)
	var last_y := buyer_y if stacked_move else seller_y
	var outcome_y := ChromeRhythm.stack_y(last_y, font, px, pair.y, CLEAR_AIR)
	var cursor := outcome_y + ChromeRhythm.descent(font, pair.y)
	var rationale_text := str(event.get("rationale", ""))
	var rationale_lines := 0
	var rationale_top := 0.0
	var rline := rationale_line()
	if rationale_text != "":
		rationale_top = cursor + CLEAR_AIR
		rationale_lines = _rationale_lines(rationale_text, avail)
		cursor = rationale_top + float(rationale_lines) * rline
	var rule_y := cursor + CLEAR_AIR
	var stage_top := rule_y + maxf(RULE_BLOCK, 1.0 + CLEAR_AIR)
	var stage_block := _stage_rows(event, avail, stage_top)
	var stage_rows: Array = stage_block["rows"]
	cursor = float(stage_block["end"])
	var earlier_baseline := 0.0
	if int(event.get("earlier", 0)) > 0:
		earlier_baseline = cursor + ChromeRhythm.ascent(font, px)
		cursor = earlier_baseline + ChromeRhythm.descent(font, px)
	var seller := str(event.get("seller_name", "")).to_upper()
	var buyer := str(event.get("buyer_name", "")).to_upper()
	var flag_height := flag_h()
	var flag_w: float = EntityLabel.flag_box(flag_height).x
	var seller_text_x := INSET + flag_w + FLAT_FLAG_GAP
	var seller_w: float = ChromeRhythm.width(font, seller, px)
	var arrow_w: float = ChromeRhythm.width(font, "→", px)
	var arrow_x := seller_text_x
	var buyer_x := seller_text_x
	var buyer_flag_x := INSET
	if not stacked_move:
		arrow_x = seller_text_x + seller_w + CLEAR_AIR
		buyer_flag_x = arrow_x + arrow_w + CLEAR_AIR
		buyer_x = buyer_flag_x + flag_w + FLAT_FLAG_GAP
	return {
		"badge_y": badge_y,
		"date_y": badge_y,
		"new_y": new_y,
		"head_y": head_y,
		"move_top": move_top,
		"seller_y": seller_y,
		"arrow_y": arrow_y,
		"buyer_y": buyer_y,
		"outcome_y": outcome_y,
		"rationale_top": rationale_top,
		"rationale_lines": rationale_lines,
		"rule_y": rule_y,
		"stage_rows": stage_rows,
		"earlier_y": earlier_baseline,
		"height": cursor + SAGA_BOTTOM,
		"stacked": stacked_move,
		"seller_text_x": seller_text_x,
		"arrow_x": arrow_x,
		"buyer_x": buyer_x,
		"buyer_flag_x": buyer_flag_x,
		"flag_h": flag_height,
		"flag_w": flag_w,
		"avail": avail}
