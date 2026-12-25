class_name LeagueWizardNations
extends RefCounted


const HEAD_SIZE := 10
const LABEL_SIZE := 10
const REASON_SIZE := 8
const ROW_MIN := 320.0
const ROW_MAX_COLS := 3
const GUTTER := 12.0
const NAME_MIN := 64.0
const NAME_GAP := 10.0
const CUPS_MIN := 96.0
const SELECT_MIN := 96.0
const CUPS_REASON := "CUPS NEED A LEAGUE"
const SELECT_LABEL := "ALL"
const ROW_PAD := 8.0
const HEAD_GAP := 6.0
const ROW_GAP := 4.0
const BLOCK_GAP := 4.0
const INLINE_MIN := 360.0
const REASONS := {"uefa": "NEEDS A EUROPEAN NATION", "conmebol": "NEEDS A SOUTH AMERICAN NATION",
	"afc": "NEEDS AN ASIA-OCEANIA NATION"}


static func row_cols(room: float) -> int:
	return columns(room, ROW_MIN)


static func columns(room: float, need: float) -> int:
	return clampi(int(floor((room + GUTTER) / (maxf(need, ROW_MIN) + GUTTER))), 1, ROW_MAX_COLS)


static func select_need(nation: String, options_in: Array = []) -> float:
	var widest := 0.0
	var options := options_in if not options_in.is_empty() else LeagueFloors.floor_choices(nation)
	for option in options:
		widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
			str((option as Dictionary).get("label", "")), LABEL_SIZE))
	return maxf(widest + ROW_PAD * 2.0 + FloorSelect.CARET_W + 10.0, SELECT_MIN)


static func cups_need() -> float:
	var widest := maxf(UiChrome.text_width(UiTheme.bold(), CUPS_REASON, REASON_SIZE),
		UiChrome.text_width(UiTheme.bold(), "CUPS", LABEL_SIZE))
	return widest + TickButton.BOX + TickButton.PAD * 2.0 + 10.0


static func row_need(groups: Array, options_by: Dictionary = {}) -> float:
	var want := name_column(groups) + NAME_GAP + cups_need() + SELECT_MIN
	for group in groups:
		for country in (group.get("countries", []) as Array):
			var name := str(country)
			var options: Array = (options_by.get(name, []) as Array) if options_by is Dictionary else []
			if options.is_empty():
				options = LeagueFloors.floor_choices(name)
			want = maxf(want, name_column(groups) + NAME_GAP + cups_need()
				+ select_need(name, options))
	return want


static func row_width(room: float, cols: int) -> float:
	return (room - GUTTER * float(cols - 1)) / float(cols)


static func head_h() -> float:
	return float(ChromeDensity.read_size(HEAD_SIZE)) * 1.4


static func region_head_h(touch: bool) -> float:
	return maxf(head_h(), UiChrome.tap_h(TickButton.BOX + 8.0, touch))


static func region_tick_need() -> float:
	var widest: float = UiChrome.text_width(UiTheme.bold(), SELECT_LABEL, LABEL_SIZE)
	return TickButton.PAD * 2.0 + TickButton.BOX + 8.0 + widest


static func nation_row_h(touch: bool) -> float:
	return maxf(UiChrome.tap_h(LeagueStartSheet.TOGGLE_H, touch), TickButton.caption_height() + 4.0)


static func nation_groups(view: Dictionary) -> Array:
	var nations: Array = view.get("nations", [])
	if not nations.is_empty():
		return LeagueRegions.groups(nations)
	return LeagueRegions.groups(LeagueTiers.countries())


static func name_column(groups: Array) -> float:
	var widest := 0.0
	for group in groups:
		for country in (group.get("countries", []) as Array):
			widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
				str(country).to_upper(), HEAD_SIZE))
	return maxf(ceilf(widest) + 10.0, NAME_MIN)


static func floors_of(view: Dictionary) -> Dictionary:
	var raw: Variant = view.get("floors", {})
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return (raw as Dictionary).duplicate()
	return LeagueFloors.floors_from(view.get("competitions", []))


static func uefa_ready(floors: Dictionary) -> bool:
	return region_continental_ready(floors, "europe")


static func region_continental_ready(floors: Dictionary, region_id: String) -> bool:
	if region_id == "europe" and not LeagueEurope.available():
		return false
	if region_id == "asia_oceania" and not LeagueAfc.available():
		return false
	return LeagueFloors.region_live(floors, region_id)


static func layout(view: Dictionary, x: float, y: float, room: float, touch: bool) -> Dictionary:
	var items: Array = []
	var toggle_h := nation_row_h(touch)
	var pitch := toggle_h + ROW_GAP
	var floors := floors_of(view)
	var groups := nation_groups(view)
	var options_by: Dictionary = view.get("floor_options", {}) \
		if view.get("floor_options", {}) is Dictionary else {}
	var need := row_need(groups, options_by)
	var cols := columns(room, need)
	var cell_w := row_width(room, cols)
	var name_w := minf(name_column(groups), room * 0.4)
	var region_head := region_head_h(touch)
	var tick_w := region_tick_need()
	for group in groups:
		items.append_array(header(str(group["label"]).to_upper(), str(group.get("id", "")),
			floors, x, y, room, tick_w, region_head))
		y += region_head + HEAD_GAP
		var line := 0
		for country in (group.get("countries", []) as Array):
			var nation := str(country)
			if line > 0 and line % cols == 0:
				y += pitch
			items.append_array(_row(view, nation, floors, x + float(line % cols) * (cell_w + GUTTER),
				y, name_w, cell_w, toggle_h))
			line += 1
		var continental: Dictionary = group.get("continental", {})
		var inline := inline_x(line, cols, cell_w, room) if not continental.is_empty() else -1.0
		if inline >= 0.0:
			items.append(_continental(view, floors, continental, str(group.get("id", "")),
				x + inline, y, room - inline, toggle_h))
		if line > 0:
			y += pitch
		if not continental.is_empty() and inline < 0.0:
			items.append(_continental(view, floors, continental, str(group.get("id", "")),
				x, y, room, toggle_h))
			y += pitch
		y += BLOCK_GAP
	return {"items": items, "y": y}


static func inline_x(line: int, cols: int, cell_w: float, room: float) -> float:
	var used := line % cols
	if line == 0 or used == 0:
		return -1.0
	var at := float(used) * (cell_w + GUTTER)
	return at if room - at >= INLINE_MIN else -1.0


static func open_list(items: Array, view: Dictionary, touch: bool, vp: Vector2) -> Dictionary:
	var nation := str(view.get("floor_open", ""))
	if nation == "":
		return {}
	var anchor := Rect2()
	var options: Array = []
	var chosen := 0
	for item in items:
		if str(item.get("kind", "")) != "floor" or str(item.get("id", "")) != "wfloor:" + nation:
			continue
		anchor = item["rect"]
		options = item.get("options", [])
		for i in range(options.size()):
			if str((options[i] as Dictionary).get("id", "")) == str(item.get("chosen", "")):
				chosen = i
	if anchor.size.y <= 0.0 or options.is_empty():
		return {}
	var panel := FloorListMetrics.place_for(anchor, vp, fold_for(vp), options.size(), touch)
	return {"id": "wlist:" + nation, "kind": "floor_list", "label": "", "overlay": true,
		"pinned": true, "anchor": anchor, "options": options, "touch": touch,
		"labels": labels_of(options), "ids": ids_of(options), "rect": panel,
		"nation": nation, "chosen": chosen}


static func fold_for(vp: Vector2) -> float:
	return vp.y - LeagueStartSheet.TAIL_LIP


static func ids_of(options: Array) -> Array:
	var out: Array = []
	for option in options:
		out.append(str((option as Dictionary).get("id", "")))
	return out


static func labels_of(options: Array) -> Array:
	var out: Array = []
	for option in options:
		out.append(str((option as Dictionary).get("label", "")))
	return out


static func scrolling(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if not bool(item.get("pinned", false)) and not bool(item.get("overlay", false)):
			out.append(item)
	return out


static func header(label: String, region_id: String, floors: Dictionary, x: float, y: float,
		room: float, tick_w: float, tick_h: float) -> Array:
	if region_id == "" or region_id == LeagueRegions.UNGROUPED:
		return [{"id": "", "kind": "country", "label": label,
			"rect": Rect2(x, y, room, head_h())}]
	var label_w := maxf(room - tick_w - GUTTER, 0.0)
	var state := LeagueWizardRegions.state(floors, LeagueRegions.countries_in(region_id))
	return [
		{"id": "", "kind": "country", "label": label,
			"rect": Rect2(x, y, label_w, tick_h)},
		{"id": "wregion:" + region_id, "kind": "region", "label": SELECT_LABEL,
			"rect": Rect2(x + label_w + GUTTER, y, tick_w, tick_h),
			"selected": state == LeagueWizardRegions.FULL,
			"partial": state == LeagueWizardRegions.PARTIAL},
	]


static func _row(view: Dictionary, nation: String, floors: Dictionary, x: float, y: float,
		name_w: float, cell_w: float, toggle_h: float) -> Array:
	var items: Array = []
	items.append({"id": "wname:" + nation, "kind": "nation", "label": nation.to_upper(),
		"rect": Rect2(x, y, name_w, toggle_h)})
	var control_x := x + name_w + NAME_GAP
	var room_w := maxf(cell_w - name_w - NAME_GAP, 0.0)
	var cups_w := minf(maxf(cups_need(), CUPS_MIN), room_w)
	var select_w := maxf(room_w - cups_w, 0.0)
	var floor_id := str(floors.get(nation, LeagueFloors.OFF))
	var raw_options: Variant = view.get("floor_options", {})
	var options: Array = (raw_options as Dictionary).get(nation, []) \
		if raw_options is Dictionary else []
	if options.is_empty():
		options = LeagueFloors.floor_choices(nation)
	var label := LeagueFloors.floor_label(nation, floor_id)
	for option in options:
		if str((option as Dictionary).get("id", "")) == floor_id:
			label = str((option as Dictionary).get("label", ""))
			break
	items.append({"id": "wfloor:" + nation, "kind": "floor",
		"label": label,
		"rect": Rect2(control_x, y, select_w, toggle_h), "chosen": floor_id,
		"open": str(view.get("floor_open", "")) == nation,
		"options": options})
	var ready := LeagueFloors.cups_eligible(nation, floors)
	var cups_off: Array = view.get("cups_off", [])
	items.append({"id": "wcups:" + nation, "kind": "tick", "label": "CUPS",
		"rect": Rect2(control_x + select_w, y, cups_w, toggle_h),
		"selected": ready and not cups_off.has(nation), "disabled": not ready,
		"reason": "" if ready else "CUPS NEED A LEAGUE"})
	return items


static func _continental(view: Dictionary, floors: Dictionary, continental: Dictionary,
		region_id: String, x: float, y: float, room: float, toggle_h: float) -> Dictionary:
	var live := region_continental_ready(floors, region_id)
	var key := LeagueWizardRegions.continental_key(region_id)
	if key == "":
		key = "uefa"
	var reason := str(REASONS.get(key, REASONS["uefa"]))
	return {"id": "w" + key, "kind": "continental", "region": region_id,
		"label": str(continental.get("label", "")), "sub": str(continental.get("adds", "")),
		"rect": Rect2(x, y, room, toggle_h),
		"selected": live and bool(view.get(key, false)), "disabled": not live,
		"reason": "" if live else reason}
