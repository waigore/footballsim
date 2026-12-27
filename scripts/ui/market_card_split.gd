class_name MarketCardSplit
extends RefCounted


const CLUB_LABEL := "CLUB"
const CLUB_SIZE := 12
const CLUB_MIN_W := 44.0
const CLUB_GAP := 4.0


static func club_width() -> float:
	return ChromeRhythm.plate_w(CLUB_LABEL, UiTheme.bold(), CLUB_SIZE, CLUB_MIN_W)


static func card_club(lane_x: float, lane_end: float, y: float, h: float, club_id: String,
		wanted_w: float = -1.0) -> Dictionary:
	var button := club_id != ""
	var gap: float = CLUB_GAP if button else 0.0
	var button_w: float = club_width() if button else 0.0
	var room: float = maxf(lane_end - lane_x - gap - button_w, 0.0)
	var w: float = room if wanted_w <= 0.0 else minf(wanted_w, room)
	var card := Rect2(lane_x, y, maxf(w, 0.0), h)
	var club := Rect2(card.end.x + gap, y, button_w, h) if button else Rect2()
	return {"card": card, "club": club, "button": button}


static func club_item(club_id: String, rect: Rect2) -> Dictionary:
	return {"id": EntityLabel.club_door(club_id), "kind": "button", "label": CLUB_LABEL,
		"rect": rect}
