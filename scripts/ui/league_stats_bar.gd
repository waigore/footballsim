class_name LeagueStatsBar
extends RefCounted


const TABS := [
	["overview", "OVERVIEW", "OVERVIEW"],
	["players", "PLAYERS", "PLAYERS"],
	["clubs", "CLUBS", "CLUBS"],
	["records", "MATCHDAYS & RECORDS", "RECORDS"],
	["explorer", "EXPLORER", "EXPLORER"],
]
const NARROW := 640.0
const WIDE := 960.0
const STEP_GAP := 4.0
const GAP := 8.0
const BAND_GAP := 8.0
const READ_MIN := 72.0
const READ_MAX := 320.0
const FIELD_MIN := 180.0
const FIELD_MAX := 420.0
const CHIP_PAD := 24.0


static func tab_h(touch: bool) -> float:
	var pitch: float = ChromeRhythm.pitch(30.0, UiTypography.font(StatsBoard.CHIP_SIZE),
		StatsBoard.CHIP_SIZE, 6.0)
	return UiChrome.tap_h(pitch, touch)


static func step_w() -> float:
	return ChromeRhythm.plate_w("<", UiTypography.font(StatsBoard.CHIP_SIZE),
		StatsBoard.CHIP_SIZE, 34.0)


static func tabs(items: Array, vp: Vector2, tab: String, touch: bool) -> float:
	var h: float = tab_h(touch)
	var y := LeagueExtra.HEADER + 10.0
	var width := vp.x - 48.0
	var narrow := vp.x < NARROW
	var rows: Array = [TABS] if not narrow else [TABS.slice(0, 3), TABS.slice(3, 5)]
	for raw_row in rows:
		var row: Array = raw_row
		var widths: Array = _tab_widths(row, width, narrow)
		var x := 24.0
		for i in range(row.size()):
			var entry: Array = row[i]
			var id := str(entry[0])
			var label := str(entry[2]) if narrow else str(entry[1])
			var w := float(widths[i])
			items.append({"id": "statstab:" + id, "kind": "choice", "label": label,
				"selected": LeagueStatsTabs.canonical(id) == tab,
				"rect": Rect2(x, y, w, h)})
			x += w + GAP
		y += h + BAND_GAP
	return y + 2.0


static func _tab_widths(row: Array, width: float, narrow: bool) -> Array:
	var font: Font = UiTheme.bold()
	var natural: Array = []
	var total := 0.0
	for raw in row:
		var entry: Array = raw
		var label := str(entry[2]) if narrow else str(entry[1])
		var w: float = maxf(UiChrome.text_width(font, label, StatsBoard.CHIP_SIZE) + CHIP_PAD,
			44.0)
		natural.append(w)
		total += w
	var gaps := GAP * float(maxi(row.size() - 1, 0))
	var out: Array = []
	if total + gaps <= width:
		var extra: float = (width - total - gaps) / float(maxi(row.size(), 1))
		for w in natural:
			out.append(float(w) + extra)
		return out
	var scale: float = maxf(width - gaps, 1.0) / maxf(total, 1.0)
	for w in natural:
		out.append(maxf(float(w) * scale, 1.0))
	return out


static func compact(items: Array, vp: Vector2, top: float, view: Dictionary,
		tab: String, touch: bool) -> float:
	var right := vp.x - 24.0
	var h: float = tab_h(touch)
	var x := 24.0
	var row_y := top
	var wrapped := false
	for raw in view.get("hub_scopes", []):
		var option: Dictionary = raw
		var label := str(option.get("label", ""))
		var w: float = clampf(UiChrome.text_width(UiTheme.bold(), label,
			StatsBoard.CHIP_SIZE) + CHIP_PAD, 44.0, maxf(right - 24.0, 44.0))
		if x > 24.0 and x + w > right + 0.01:
			x = 24.0
			row_y += h + GAP
			wrapped = true
		items.append({"id": "statsscope:" + str(option.get("id", "")), "kind": "chip",
			"label": label, "selected": bool(option.get("selected", false)),
			"rect": Rect2(x, row_y, w, h)})
		x += w + GAP
	var pills_end := x - GAP
	var pills_y := row_y
	var y := row_y + h + GAP
	var inline_step := false
	var step_end := 24.0
	if str(view.get("hub_scope", StatMetrics.LEAGUE)) != StatMetrics.WORLD:
		var label := str(view.get("hub_scope_label", ""))
		var arrow: float = step_w()
		var read_w: float = clampf(UiChrome.text_width(UiTheme.bold(), label,
			StatsBoard.CHIP_SIZE) + 20.0, READ_MIN, READ_MAX)
		var need := arrow * 2.0 + STEP_GAP * 2.0 + read_w
		var step_x := 24.0
		var step_y := y
		if vp.x >= NARROW and not wrapped and pills_end + GAP + need <= right + 0.01:
			inline_step = true
			step_x = pills_end + GAP
			step_y = pills_y
		else:
			y += h + GAP
		step_end = step_x + need
		var disabled: bool = (view.get("hub_scope_ids", []) as Array).size() <= 1
		items.append({"id": "statscycle:-1", "kind": "chip", "label": "<",
			"disabled": disabled, "rect": Rect2(step_x, step_y, arrow, h)})
		items.append({"id": "", "kind": "stepper", "label": label,
			"rect": Rect2(step_x + arrow + STEP_GAP, step_y, read_w, h)})
		items.append({"id": "statscycle:1", "kind": "chip", "label": ">",
			"disabled": disabled,
			"rect": Rect2(step_x + arrow * 2.0 + STEP_GAP * 2.0 + read_w, step_y, arrow, h)})
	if tab == LeagueStatsTabs.OVERVIEW:
		return _status(items, vp, view, pills_y, pills_end, inline_step, step_end, y, h)
	var placeholder := _placeholder(view, tab)
	if inline_step:
		return _search(items, vp, placeholder, view, pills_y, step_end + GAP, y, touch, true)
	return _search(items, vp, placeholder, view, y, 24.0, y, touch, false)


static func _placeholder(view: Dictionary, tab: String) -> String:
	var label := str(view.get("hub_search_label", ""))
	if label != "":
		return label
	if tab == LeagueStatsTabs.PLAYERS:
		return "SEARCH PLAYERS"
	if tab == LeagueStatsTabs.CLUBS:
		return "SEARCH CLUBS"
	if tab == LeagueStatsTabs.EXPLORER:
		return "SEARCH PLAYERS" if str(view.get("hub_kind", "clubs")) == "players" \
			else "SEARCH CLUBS"
	return ""


static func _status(items: Array, vp: Vector2, view: Dictionary, pills_y: float,
		pills_end: float, inline_step: bool, step_end: float, y: float, h: float) -> float:
	var right := vp.x - 24.0
	var status := str(view.get("hub_status", ""))
	if status == "":
		return y + 4.0
	var w: float = UiChrome.text_width(UiTheme.medium(), status, &"meta") + 4.0
	var row_end: float = step_end if inline_step else pills_end
	var status_y := pills_y
	if right - w < row_end + GAP:
		status_y = y
		y += h + GAP
	items.append({"id": "", "kind": "status", "label": status,
		"rect": Rect2(right - w, status_y, w, h)})
	return y + 4.0


static func _search(items: Array, vp: Vector2, placeholder: String,
		view: Dictionary, row_y: float, row_x: float, y: float, touch: bool,
		inline: bool) -> float:
	if placeholder == "":
		return y + 4.0
	var right := vp.x - 24.0
	var field_h: float = UiChrome.tap_h(LeagueExtra.FIELD_H, touch)
	var box := Rect2(24.0, y, right - 24.0, field_h)
	if inline and vp.x >= WIDE:
		var avail := right - row_x
		if avail >= FIELD_MIN:
			var w: float = minf(avail, FIELD_MAX)
			box = Rect2(right - w, row_y, w, field_h)
	items.append({"id": "statsquery", "kind": "field", "value": str(view.get("hub_query", "")),
		"placeholder": placeholder, "rect": box})
	return maxf(y, box.end.y + GAP) + 4.0
