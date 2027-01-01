class_name LeagueWizardNations
extends RefCounted


const ROW_GAP := 4.0
const HEAD_GAP := 12.0
const CONTINENTAL_GAP := 12.0
const SECTION_GAP := 24.0
const COMPACT_ROOM := 512.0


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
	var continental_h := LeagueWizardNationsMetrics.continental_row_h(touch)
	var pitch := toggle_h + ROW_GAP
	var floors := floors_of(view)
	var groups := nation_groups(view)
	var cols := LeagueWizardNationsMetrics.columns(room)
	var cell_w := ResponsiveGrid.cell_width(room, cols)
	var region_head := LeagueWizardNationsMetrics.region_head_h(touch)
	var tick_w := LeagueWizardNationsMetrics.region_tick_need()
	var raw_closed: Variant = view.get("regions_closed", [])
	var closed: Array = raw_closed if raw_closed is Array else []
	var compact_mode := NationLabel.compact(room)
	var name_w := minf(LeagueWizardNationsMetrics.name_column(groups, compact_mode, touch),
		minf(room * 0.4, cell_w * 0.4))
	for group in groups:
		var region_id := str(group.get("id", ""))
		var collapsed := _collapsed(region_id, closed)
		items.append_array(header(view, group, floors, x, y, room, tick_w, region_head,
			collapsed))
		if collapsed:
			y += region_head + SECTION_GAP
			continue
		y += region_head + HEAD_GAP
		var continental: Dictionary = group.get("continental", {})
		if not continental.is_empty():
			items.append(_continental(view, floors, continental, region_id, x, y, room,
				continental_h))
			y += continental_h + CONTINENTAL_GAP
		var line := 0
		for country in (group.get("countries", []) as Array):
			var nation := str(country)
			if line > 0 and line % cols == 0:
				y += pitch
			items.append_array(_row(view, nation, floors,
				ResponsiveGrid.cell_x(line, cols, cell_w, ResponsiveGrid.GUTTER, x),
				y, name_w, cell_w, toggle_h, compact_mode))
			line += 1
		if line > 0:
			y += toggle_h
		y += SECTION_GAP
	var custom := LeagueWizardCustomUi.layout(view, x, y, room, touch,
		LeagueWizardNationsMetrics.head_h(), toggle_h)
	items.append_array(custom["items"])
	y = float(custom["y"])
	return {"items": items, "y": y}


static func _collapsed(region_id: String, closed: Array) -> bool:
	if region_id == "" or region_id == LeagueRegions.UNGROUPED:
		return false
	return closed.has(region_id)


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


static func header(view: Dictionary, group: Dictionary, floors: Dictionary, x: float, y: float,
		room: float, tick_w: float, tick_h: float, collapsed: bool) -> Array:
	var region_id := str(group.get("id", ""))
	var label := str(group.get("label", "")).to_upper()
	if region_id == "" or region_id == LeagueRegions.UNGROUPED:
		return [{"id": "", "kind": "country", "label": label,
			"rect": Rect2(x, y, room, LeagueWizardNationsMetrics.head_h())}]
	var label_w := maxf(room - tick_w - ResponsiveGrid.GUTTER, 0.0)
	var countries := LeagueRegions.countries_in(region_id)
	var state := LeagueWizardRegions.state(floors, countries)
	var continental: Dictionary = group.get("continental", {})
	var key := LeagueWizardRegions.continental_key(region_id)
	if key == "":
		key = "uefa"
	var summary := LeagueWizardRegions.summary(floors, countries, continental, region_id,
		bool(view.get(key, false)))
	return [
		{"id": "wfold:" + region_id, "kind": "region_head", "label": label,
			"summary": summary, "expanded": not collapsed, "rule_w": room,
			"rect": Rect2(x, y, label_w, tick_h)},
		{"id": "wregion:" + region_id, "kind": "region",
			"label": LeagueWizardNationsMetrics.SELECT_LABEL,
			"rect": Rect2(x + label_w + ResponsiveGrid.GUTTER, y, tick_w, tick_h),
			"selected": state == LeagueWizardRegions.FULL,
			"partial": state == LeagueWizardRegions.PARTIAL},
	]


static func _row(view: Dictionary, nation: String, floors: Dictionary, x: float, y: float,
		name_w: float, cell_w: float, toggle_h: float, compact_mode: bool) -> Array:
	var items: Array = []
	var flag := NationLabel.flag_for(nation)
	var lead := 0.0
	if flag != null:
		lead = EntityLabel.icon_size(toggle_h).x + NationLabel.FLAG_GAP
	var shown := LeagueColumns.fit_name(NationLabel.text_for(nation, compact_mode),
		UiTheme.bold(), LeagueWizardNationsMetrics.HEAD_SIZE, maxf(name_w - lead, 0.0))
	items.append({"id": "wname:" + nation, "kind": "nation", "label": shown,
		"country": nation, "compact": compact_mode, "flag": flag,
		"rect": Rect2(x, y, name_w, toggle_h)})
	var control_x := x + name_w + LeagueWizardNationsMetrics.NAME_GAP
	var room_w := maxf(cell_w - name_w - LeagueWizardNationsMetrics.NAME_GAP, 0.0)
	var cups_w := minf(LeagueWizardNationsMetrics.CUPS_W, room_w)
	var select_w := maxf(room_w - cups_w, 0.0)
	var floor_id := str(floors.get(nation, LeagueFloors.OFF))
	items.append({"id": "wfloor:" + nation, "kind": "floor",
		"label": LeagueWizardCustom.floor_label(nation, floor_id),
		"rect": Rect2(control_x, y, select_w, toggle_h), "chosen": floor_id,
		"open": str(view.get("floor_open", "")) == nation,
		"options": LeagueWizardCustom.floor_choices(nation)})
	var ready := LeagueFloors.cups_eligible(nation, floors)
	var cups_off: Array = view.get("cups_off", [])
	var cups_on := ready and not cups_off.has(nation)
	items.append({"id": "wcups:" + nation, "kind": "tick",
		"label": LeagueFloors.cups_label(nation),
		"hint": LeagueFloors.SEP.join(PackedStringArray(LeagueFloors.cup_names(nation))),
		"rect": Rect2(control_x + select_w, y, cups_w, toggle_h),
		"selected": cups_on, "disabled": not ready,
		"reason": "" if cups_on else "FAST SIM"})
	return items


static func _continental(view: Dictionary, floors: Dictionary, continental: Dictionary,
		region_id: String, x: float, y: float, room: float, row_h: float) -> Dictionary:
	var live := region_continental_ready(floors, region_id)
	var key := LeagueWizardRegions.continental_key(region_id)
	if key == "":
		key = "uefa"
	var narrow := room < COMPACT_ROOM
	var codes := str(continental.get("adds", "")).trim_prefix("ADDS ")
	var chosen := live and bool(view.get(key, false))
	var label := str(continental.get("label", ""))
	var sub := ""
	var reason := ""
	if not live:
		reason = "FAST SIM" if narrow else "FAST SIM · PICK A FULL NATION FOR FULL"
		if narrow:
			label = "%s (%s)" % [str(continental.get("id", "")), codes]
		else:
			label = "%s (%s)" % [label, codes]
	elif chosen:
		sub = ("FULL · " + codes) if narrow \
			else ("FULL · " + codes + " · untick for Fast Sim")
	else:
		sub = ("FAST SIM · " + codes) if narrow \
			else ("FAST SIM · " + codes + " · tick for Full")
	return {"id": "w" + key, "kind": "continental", "region": region_id,
		"label": label, "sub": sub, "rect": Rect2(x, y, room, row_h),
		"selected": chosen, "disabled": not live, "reason": reason}
