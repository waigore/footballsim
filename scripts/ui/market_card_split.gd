class_name MarketCardSplit
extends RefCounted


const CLUB_LABEL := "CLUB"
const CLUB_SIZE := &"meta"
const CLUB_MIN_W := 44.0
const CLUB_GAP := 4.0
const TOGGLE_MIN_W := 44.0


static func club_width() -> float:
	return ChromeRhythm.plate_w(CLUB_LABEL, UiTypography.font(CLUB_SIZE), CLUB_SIZE,
		CLUB_MIN_W)


static func toggle_width(label: String) -> float:
	if label == "":
		return 0.0
	return ChromeRhythm.plate_w(label, UiTypography.font(&"meta"), &"meta", TOGGLE_MIN_W)


static func card_split(lane_x: float, lane_end: float, y: float, h: float, club_id: String,
		wanted_w: float = -1.0, toggle_label: String = "", toggle_w: float = -1.0) -> Dictionary:
	var has_club := club_id != ""
	var has_toggle := toggle_label != ""
	var club_w: float = club_width() if has_club else 0.0
	var t_w: float = toggle_w if toggle_w >= 0.0 else toggle_width(toggle_label)
	var buttons := int(has_club) + int(has_toggle)
	var reserve: float = (club_w if has_club else 0.0) + (t_w if has_toggle else 0.0) \
		+ CLUB_GAP * float(buttons)
	var room := maxf(lane_end - lane_x - reserve, 0.0)
	var w: float = room if wanted_w <= 0.0 else minf(wanted_w, room)
	var card := Rect2(lane_x, y, maxf(w, 0.0), h)
	var cursor := card.end.x
	var toggle := Rect2()
	if has_toggle:
		cursor += CLUB_GAP
		toggle = Rect2(cursor, y, t_w, h)
		cursor = toggle.end.x
	var club := Rect2()
	if has_club:
		cursor += CLUB_GAP
		club = Rect2(cursor, y, club_w, h)
	return {"card": card, "club": club, "toggle": toggle, "button": has_club,
		"toggle_button": has_toggle}


static func card_club(lane_x: float, lane_end: float, y: float, h: float, club_id: String,
		wanted_w: float = -1.0) -> Dictionary:
	return card_split(lane_x, lane_end, y, h, club_id, wanted_w)


static func club_item(club_id: String, rect: Rect2) -> Dictionary:
	return {"id": EntityLabel.club_door(club_id), "kind": "button", "label": CLUB_LABEL,
		"rect": rect}


static func toggle_item(bid_id: String, open: bool, wide: bool, rect: Rect2) -> Dictionary:
	var label := "SCOUTING" if wide else "SCOUTING BREAKDOWN"
	if open:
		label = "HIDE SCOUTING" if wide else "HIDE SCOUTING BREAKDOWN"
	return {"id": "war:rationale:" + bid_id, "kind": "button", "primary": false,
		"label": label, "rect": rect}
