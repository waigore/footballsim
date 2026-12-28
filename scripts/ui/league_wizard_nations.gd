class_name LeagueWizardNations
extends RefCounted


const ROW_GAP := 4.0
const BLOCK_GAP := 4.0
const HEAD_GAP := 6.0
const CUPS_MIN := 96.0
const REASONS := {"uefa": "NEEDS A EUROPEAN NATION", "conmebol": "NEEDS A SOUTH AMERICAN NATION",
	"afc": "NEEDS AN ASIA-OCEANIA NATION"}


static func nation_groups(view: Dictionary) -> Array:
	var nations: Array = view.get("nations", [])
	if not nations.is_empty():
		return LeagueRegions.groups(nations)
	return LeagueRegions.groups(LeagueTiers.countries())


static func floors_of(view: Dictionary) -> Dictionary:
	var raw: Variant = view.get("floors", {})
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return (raw as Dictionary).duplicate()
	return LeagueFloors.floors_from(view.get("competitions", []))


static func region_continental_ready(floors: Dictionary, region_id: String) -> bool:
	if region_id == "europe" and not LeagueEurope.available():
		return false
	if region_id == "asia_oceania" and not LeagueAfc.available():
		return false
	return LeagueFloors.region_live(floors, region_id)


static func layout(view: Dictionary, x: float, y: float, room: float, touch: bool) -> Dictionary:
	var items: Array = []
	var toggle_h := LeagueWizardNationsMetrics.nation_row_h(touch)
	var pitch := toggle_h + ROW_GAP
	var floors := floors_of(view)
	var groups := nation_groups(view)
	var need := LeagueWizardNationsMetrics.row_need(groups)
	var cols := LeagueWizardNationsMetrics.columns(room, need)
	var cell_w := LeagueWizardNationsMetrics.row_width(room, cols)
	var name_w := minf(LeagueWizardNationsMetrics.name_column(groups), room * 0.4)
	var region_head := LeagueWizardNationsMetrics.region_head_h(touch)
	var tick_w := LeagueWizardNationsMetrics.region_tick_need()
	for group in groups:
		items.append_array(header(str(group["label"]).to_upper(), str(group.get("id", "")),
			floors, x, y, room, tick_w, region_head))
		y += region_head + HEAD_GAP
		var line := 0
		for country in (group.get("countries", []) as Array):
			var nation := str(country)
			if line > 0 and line % cols == 0:
				y += pitch
			items.append_array(_row(view, nation, floors,
				x + float(line % cols) * (cell_w + LeagueWizardNationsMetrics.GUTTER),
				y, name_w, cell_w, toggle_h))
			line += 1
		var continental: Dictionary = group.get("continental", {})
		var inline := LeagueWizardNationsMetrics.inline_x(line, cols, cell_w, room) \
			if not continental.is_empty() else -1.0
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
	var custom := LeagueWizardCustomUi.layout(view, x, y, room, touch,
		LeagueWizardNationsMetrics.head_h(), toggle_h)
	items.append_array(custom["items"])
	y = float(custom["y"])
	return {"items": items, "y": y}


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
	return ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) \
		- LeagueStartSheet.TAIL_LIP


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
			"rect": Rect2(x, y, room, LeagueWizardNationsMetrics.head_h())}]
	var label_w := maxf(room - tick_w - LeagueWizardNationsMetrics.GUTTER, 0.0)
	var state := LeagueWizardRegions.state(floors, LeagueRegions.countries_in(region_id))
	return [
		{"id": "", "kind": "country", "label": label,
			"rect": Rect2(x, y, label_w, tick_h)},
		{"id": "wregion:" + region_id, "kind": "region",
			"label": LeagueWizardNationsMetrics.SELECT_LABEL,
			"rect": Rect2(x + label_w + LeagueWizardNationsMetrics.GUTTER, y, tick_w, tick_h),
			"selected": state == LeagueWizardRegions.FULL,
			"partial": state == LeagueWizardRegions.PARTIAL},
	]


static func _row(view: Dictionary, nation: String, floors: Dictionary, x: float, y: float,
		name_w: float, cell_w: float, toggle_h: float) -> Array:
	var items: Array = []
	items.append({"id": "wname:" + nation, "kind": "nation", "label": nation.to_upper(),
		"rect": Rect2(x, y, name_w, toggle_h)})
	var control_x := x + name_w + LeagueWizardNationsMetrics.NAME_GAP
	var room_w := maxf(cell_w - name_w - LeagueWizardNationsMetrics.NAME_GAP, 0.0)
	var cups_w := minf(maxf(LeagueWizardNationsMetrics.cups_need(), CUPS_MIN), room_w)
	var select_w := maxf(room_w - cups_w, 0.0)
	var floor_id := str(floors.get(nation, LeagueFloors.OFF))
	items.append({"id": "wfloor:" + nation, "kind": "floor",
		"label": LeagueWizardCustom.floor_label(nation, floor_id),
		"rect": Rect2(control_x, y, select_w, toggle_h), "chosen": floor_id,
		"open": str(view.get("floor_open", "")) == nation,
		"options": LeagueWizardCustom.floor_choices(nation)})
	var ready := LeagueFloors.cups_eligible(nation, floors)
	var cups_off: Array = view.get("cups_off", [])
	items.append({"id": "wcups:" + nation, "kind": "tick",
		"label": LeagueFloors.cups_label(nation),
		"hint": LeagueFloors.SEP.join(PackedStringArray(LeagueFloors.cup_names(nation))),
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
