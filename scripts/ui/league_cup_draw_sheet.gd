class_name LeagueCupDrawSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER

const REVEAL := 0.28
const ROW_H := 34.0
const ROW_GAP := 4.0
const POT_H := 20.0
const POT_GAP := 6.0
const SKIP_W := 120.0

var hints := DateHints.new()

var names := InterestNames.new()

var cache := {}

var board := CupDrawBoard.new()

var _settled := ""

var _pairs := 0


func settle(items: Array, vp: Vector2) -> void:
	hints.clear()
	names.clear()
	board.settle(items, vp, _settled)


func body_board() -> Control:
	return board


static func reveals(screen: LeagueScreen) -> int:
	return int((screen.state.draw_state as Dictionary).get("shown", 0))


static func settled(screen: LeagueScreen, view: Dictionary) -> bool:
	return reveals(screen) >= (view.get("pairs", []) as Array).size()


static func tick(screen: LeagueScreen, delta: float) -> bool:
	var state: Dictionary = screen.state.draw_state
	var pairs: int = screen.sheets.cup_draw._pairs
	if int(state.get("shown", 0)) >= pairs:
		return false
	state["clock"] = float(state.get("clock", 0.0)) + delta
	if float(state["clock"]) < REVEAL:
		return false
	state["clock"] = 0.0
	state["shown"] = int(state.get("shown", 0)) + 1
	return true


static func settle_all(screen: LeagueScreen) -> void:
	screen.state.draw_state["shown"] = screen.sheets.cup_draw._pairs
	screen.state.draw_state["clock"] = 0.0


static func pots(view: Dictionary, shown: int) -> Array:
	var out: Array = []
	for i in range(mini(shown, (view.get("pairs", []) as Array).size())):
		var pot := str(((view["pairs"] as Array)[i] as Dictionary).get("pot", ""))
		if not out.has(pot):
			out.append(pot)
	return out


static func caption(view: Dictionary) -> String:
	if (view.get("pairs", []) as Array).is_empty():
		return "NOTHING TO DRAW"
	return "%s  ·  %s" % [str(view.get("round_name", "")),
		FixtureCalendar.day_label(str(view.get("date", "")))]


static func regional_note(view: Dictionary) -> String:
	if bool(view.get("regional", false)):
		return "TWO POTS  ·  NORTH AND SOUTH BY THE CLUB'S OWN BAND"
	var venue := str(view.get("venue", ""))
	if venue != "":
		return "%s  ·  NO HOME ADVANTAGE" % venue.to_upper()
	return "ONE OPEN POT"


func draw_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var shown := int(view.get("shown", 0))
	var items: Array = []
	var w := vp.x - 48.0
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	var pairs: Array = view.get("pairs", [])
	_pairs = pairs.size()
	var pot_row: Array = pots(view, shown)
	var y := HEADER + 44.0
	var pot_rect := Rect2(24.0, HEADER + 12.0, w, POT_H)
	items.append({"id": "", "kind": "pots", "pots": pot_row, "rect": pot_rect})
	if pairs.is_empty():
		items.append({"id": "", "kind": "note", "label": "This round has no draw.",
			"rect": Rect2(24.0, y, w, 24.0)})
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		if i >= shown:
			continue
		items.append({"id": "cupdraw:row:%d" % i, "kind": "pair", "pair": pair, "revealed": i,
			"rect": Rect2(24.0, y + float(i) * (row_h + ROW_GAP), w, row_h)})
	_settled = ""
	if not pairs.is_empty() and shown >= pairs.size():
		_settled = "THE DRAW IS SETTLED  ·  BACK RETURNS TO THE CUP"
	var bottom: float = y + float(mini(shown, pairs.size())) * (row_h + ROW_GAP) + 10.0
	items.append({"id": "", "kind": "extent", "rect": Rect2(24.0, bottom, w, 1.0)})
	var pot_w := CupDrawBoard._pot_column(items)
	for i in range(mini(shown, pairs.size())):
		var pair_rect := Rect2(24.0, y + float(i) * (row_h + ROW_GAP), w, row_h)
		items.append_array(EntityLabel.club_doors(CupDrawBoard.zones(pair_rect,
			pairs[i] as Dictionary, pot_w)))
	items.append(LeagueExtra.back_item(touch))
	items.append({"id": "skiptodraw", "kind": "button", "label": "SKIP", "primary": false,
		"pinned": true, "rect": Rect2(vp.x - 24.0 - SKIP_W, 12.0, SKIP_W, 32.0)})
	return items

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var bold: Font = fonts["bold"]
	var right: float = SKIP_W + 12.0
	var band := LeagueExtra.header(c, vp, fonts, "%s DRAW" % str(view.get("name", "CUP")),
		caption(view), right, true, bool(view.get("touch", false)))
	UiChrome.panel(c, cache, Rect2(vp.x - 24.0 - SKIP_W, 12.0, SKIP_W, 32.0),
		UiChrome.C_PANEL_LIGHT, 7, UiChrome.C_GOLD, 1)
	UiChrome.text_c(c, vp.x - 24.0 - SKIP_W * 0.5, 32.0, "SKIP", 12, UiChrome.C_GOLD, bold)
	UiChrome.text(c, Vector2(24.0, HEADER - 24.0), regional_note(view), 9, UiChrome.C_DIM, bold)
	if str(view.get("date", "")) != "" and str(band.get("caption", "")) != "":
		var rect: Rect2 = band["caption_rect"]
		hints_out.add(Rect2(rect.position.x, 24.0, 110.0, 14.0), str(view["date"]))

# gd-tools: no cover end
