class_name LeaguePicker
extends RefCounted


const OTHER := "Other"
const PICKER_CAP := 10
const PICKER_CAP_TOUCH := 7
const PICKER_GAP := 2.0
const INDENT := 14.0


static func nations(comps: Array, docs: Dictionary = {}, ctx: Dictionary = {}) -> Array:
	var context := ctx
	var entries: Array = []
	var seen := {}
	for raw in comps:
		var cid := str(raw)
		if cid == "" or seen.has(cid):
			continue
		seen[cid] = true
		var own := CustomCompetitionSchema.custom_id(cid)
		if own == "":
			entries.append(_seeded(cid))
			continue
		if context.is_empty():
			context = CustomCompetitionSchema.context({"library": docs})
		entries.append(_custom(cid, own, docs, context))
	var authored := LeagueTiers.countries()
	var order := {}
	for i in range(authored.size()):
		order[str(authored[i])] = i
	for raw in entries:
		var entry: Dictionary = raw
		entry["nation_order"] = int(order.get(str(entry["nation"]), authored.size()))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var an := int((a as Dictionary).get("nation_order", 0))
		var bn := int((b as Dictionary).get("nation_order", 0))
		if an != bn:
			return an < bn
		var ap := int((a as Dictionary).get("position", 0))
		var bp := int((b as Dictionary).get("position", 0))
		if ap != bp:
			return ap < bp
		var ar := int((a as Dictionary).get("rank", 0))
		var br := int((b as Dictionary).get("rank", 0))
		if ar != br:
			return ar < br
		return str((a as Dictionary).get("label", "")).to_lower() \
			< str((b as Dictionary).get("label", "")).to_lower())
	var out: Array = []
	var by := {}
	for raw in entries:
		var entry: Dictionary = raw
		var nation := str(entry.get("nation", OTHER))
		var group: Dictionary = by.get(nation, {})
		if group.is_empty():
			group = {"nation": nation, "flag": entry.get("flag", null), "leagues": [],
				"order": int(entry.get("nation_order", authored.size()))}
			by[nation] = group
			if nation != OTHER:
				out.append(group)
		(group["leagues"] as Array).append(entry)
	if by.has(OTHER):
		out.append(by[OTHER])
	return out


static func _seeded(cid: String) -> Dictionary:
	var country := LeagueTiers.country_of(cid)
	var known := country != "" and LeagueRegions.region_id(country) != ""
	var row: Dictionary = PLRepository.shared().competition(cid)
	var label := str(row.get("name", "")).strip_edges()
	if label == "":
		var short := str(row.get("short_name", "")).strip_edges()
		label = title_case(short) if short != "" else cid.to_upper()
	if not known:
		return _other(cid, label)
	return {"id": cid, "label": label, "nation": title_case(country),
		"flag": flag_for(country), "position": maxi(LeagueTiers.tier_of(cid), 0), "rank": 0}


static func _custom(cid: String, own: String, docs: Dictionary, ctx: Dictionary) -> Dictionary:
	var raw_doc: Variant = docs.get(own)
	if not raw_doc is Dictionary or (raw_doc as Dictionary).is_empty():
		return _other(cid, own)
	var doc: Dictionary = raw_doc
	var label := _custom_label(doc, own)
	var raw_link: Variant = doc.get("link")
	var link: Dictionary = raw_link if raw_link is Dictionary else {}
	var mode := str(link.get("mode", ""))
	var country := ""
	var position := 0
	var rank := 2
	if mode == "replace_tier":
		var target := str(link.get("replaces", ""))
		country = LeagueTiers.country_of(target)
		position = LeagueTiers.tier_of(target)
		rank = 1
	elif mode == "attach_below":
		var anchor := CustomCompetitionLinks.anchor(doc, ctx)
		if anchor != "":
			country = LeagueTiers.country_of(anchor)
			position = LeagueTiers.chain(country).size() + _anchor_depth(own, docs)
	if country == "" or LeagueRegions.region_id(country) == "":
		return _other(cid, label)
	return {"id": cid, "label": label, "nation": title_case(country),
		"flag": flag_for(country), "position": maxi(position, 0), "rank": rank}


static func _other(cid: String, label: String) -> Dictionary:
	return {"id": cid, "label": label, "nation": OTHER, "flag": null,
		"position": 0, "rank": 0}


static func _custom_label(doc: Dictionary, own: String) -> String:
	var raw_identity: Variant = doc.get("identity")
	var identity: Dictionary = raw_identity if raw_identity is Dictionary else {}
	for key in ["name", "short", "code"]:
		var text := str(identity.get(key, "")).strip_edges()
		if text != "":
			return text
	return own


static func _anchor_depth(own: String, docs: Dictionary) -> int:
	var depth := 0
	var cursor := own
	var seen := {}
	while cursor != "" and docs.has(cursor) and not seen.has(cursor):
		seen[cursor] = true
		depth += 1
		var raw_doc: Variant = docs.get(cursor)
		var doc: Dictionary = raw_doc if raw_doc is Dictionary else {}
		var raw_link: Variant = doc.get("link")
		var link: Dictionary = raw_link if raw_link is Dictionary else {}
		cursor = CustomCompetitionSchema.custom_id(str(link.get("parent", "")))
	return depth


static func flat(groups: Array) -> Array:
	var out: Array = []
	for raw in groups:
		for entry in ((raw as Dictionary).get("leagues", []) as Array):
			out.append(entry)
	return out


static func find(entries: Array, league: String) -> Dictionary:
	if league == "":
		return {}
	for raw in entries:
		var entry: Dictionary = raw
		if str(entry.get("id", "")) == league:
			return entry
	return {}


static func label(entry: Dictionary) -> String:
	var text := "%s · %s" % [str(entry.get("nation", "")), str(entry.get("label", ""))]
	if bool(entry.get("full_only", false)):
		return text + " (FULL)"
	if str(entry.get("detail", "")) == "fast":
		return text + LeagueFloors.SEP + "FAST"
	return text


static func title_case(raw: String) -> String:
	var words := raw.strip_edges().split(" ", false)
	var out: Array = []
	for word in words:
		out.append(str(word).to_lower().capitalize())
	return " ".join(PackedStringArray(out))


static func flag_for(country: String) -> Texture2D:
	if country == "":
		return null
	var flag: Texture2D = EntityLabel.flag(country)
	if flag == null:
		flag = EntityLabel.flag(MarketNationalities.code_of(country))
	return flag


static func rows(groups: Array, selected: String, mark_id: String) -> Dictionary:
	var entries: Array = []
	var chosen := -1
	var marked := -1
	for raw in groups:
		var group: Dictionary = raw
		entries.append({"label": title_case(str(group.get("nation", ""))), "heading": true,
			"flag": group.get("flag", null)})
		for raw_lg in (group.get("leagues", []) as Array):
			var lg: Dictionary = raw_lg
			var lid := str(lg.get("id", ""))
			entries.append({"label": str(lg.get("label", "")), "id": lid, "indent": INDENT})
			if lid == selected:
				chosen = entries.size() - 1
			if mark_id != "" and lid == mark_id:
				marked = entries.size() - 1
	if chosen < 0:
		chosen = 0
	if marked < 0:
		marked = chosen
	return {"entries": entries, "chosen": chosen, "marked": marked}


static func picker_panel(items: Array, view: Dictionary, x: float, y: float, w: float,
		touch: bool, vp: Vector2, prefix: String, fold: float = -1.0) -> float:
	var leagues: Array = view.get("leagues", [])
	if leagues.is_empty():
		return y
	var selected := str(view.get("league", ""))
	var entry := find(leagues, selected)
	if entry.is_empty():
		entry = leagues[0] as Dictionary
	var picker_h: float = UiChrome.tap_h(FloorSelect.HEIGHT, touch)
	var anchor := Rect2(x, y, w, picker_h)
	var open := bool(view.get("picker_open", false)) and leagues.size() > 1
	items.append({"id": prefix + "picker", "kind": "floor", "label": label(entry),
		"flag": entry.get("flag", null), "disabled": leagues.size() <= 1,
		"open": open, "rect": anchor})
	if not open:
		return y + picker_h + PICKER_GAP
	var built := rows(view.get("nations", []), selected, str(view.get("picker_mark", "")))
	var cap := PICKER_CAP_TOUCH if touch else PICKER_CAP
	var count := (built["entries"] as Array).size()
	var limit := vp.y if fold < 0.0 else minf(vp.y, fold)
	var shown := FloorListMetrics.cap_below(anchor, vp, limit, count, touch, cap)
	var rect := FloorListMetrics.place_below(anchor, vp, limit, count, touch, cap, shown)
	items.append({"id": prefix + "list", "kind": "floor_list", "entries": built["entries"],
		"chosen": int(built["chosen"]), "marked": int(built["marked"]),
		"visible_cap": shown, "touch": touch, "rect": rect})
	return y + picker_h + PICKER_GAP


static func _list(sheet: Object) -> FloorList:
	if sheet == null:
		return null
	var strip = sheet.strip
	if strip == null:
		return null
	return strip.pick_list() as FloorList


static func active(sheet: Object) -> bool:
	return sheet != null and bool(sheet.picker_open) and _list(sheet) != null


static func close(sheet: Object) -> void:
	if sheet == null:
		return
	sheet.picker_open = false
	sheet.picker_mark = ""


static func toggle(screen: Object, sheet: Object, eligible: int) -> void:
	if sheet == null:
		return
	if bool(sheet.picker_open):
		close(sheet)
	elif eligible > 1 and str(sheet.query) == "":
		sheet.picker_open = true
		sheet.picker_mark = str(sheet.league)
	else:
		return
	screen.refresh()


static func select(screen: Object, sheet: Object, competition_id: String) -> void:
	if sheet == null:
		return
	sheet.league = competition_id
	close(sheet)
	screen.refresh()


static func hit(screen: Object, sheet: Object, p: Vector2, prefix: String) -> String:
	if sheet == null:
		return ""
	var list := _list(sheet)
	if list == null:
		return ""
	var body = screen.body
	var content: Vector2 = p if body == null else p + Vector2(body.hscroll, body.scroll)
	if list.owns(content):
		var index := list.row_at(content)
		if index >= 0 and list.is_selectable(index):
			return prefix + "league:" + list.option_at(index)
		return ""
	var hit_id: String = screen.body.hit(p) if screen.body != null else ""
	if hit_id == prefix + "picker" or hit_id.begins_with(prefix + "tab:"):
		return hit_id
	return prefix + "picker:close"


static func scroll(sheet: Object, delta: float) -> void:
	var list := _list(sheet)
	if list != null:
		list.scroll_by(delta)


static func key(screen: Object, sheet: Object, code: int) -> bool:
	var list := _list(sheet)
	if list == null or sheet == null:
		return false
	var action := ""
	match code:
		KEY_ESCAPE, KEY_BACKSPACE:
			action = "close"
		KEY_UP, KEY_W:
			list.move_mark(-1)
			action = "move"
		KEY_DOWN, KEY_S:
			list.move_mark(1)
			action = "move"
		KEY_HOME:
			list.mark_first()
			action = "move"
		KEY_END:
			list.mark_last()
			action = "move"
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			action = "pick"
		_:
			return false
	match action:
		"close":
			close(sheet)
		"move":
			sheet.picker_mark = list.option_at(list.mark)
		"pick":
			if list.is_selectable(list.mark):
				sheet.league = list.option_at(list.mark)
			close(sheet)
	screen.refresh()
	return true
