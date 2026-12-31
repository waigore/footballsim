class_name LeagueHubFilters
extends RefCounted


const ALL_CHIP := "hubleague:"
const INTEREST_CHIP := "hubinterest"
const SCOPE_CHIP := "hubscope:"

const CHIP_H := LeagueReportFilters.CHIP_H
const CHIP_GAP := LeagueReportFilters.CHIP_GAP
const CHIP_TOP := LeagueReportFilters.CHIP_TOP
const CHIP_MIN_W := 44.0
const CHIP_MAX_W := 150.0
const CHIP_PAD := 16.0
const CHIP_SIZE := 12
const SHORT_W := 60.0


static func reset(state: Object) -> void:
	state.hub_filter = {"league": "", "interest": false}
	state.hub_filter_date = ""
	state.set_meta("hub_scope", "")


static func sync(state: Object, date: String) -> bool:
	if date == "":
		return false
	var seen := str(state.hub_filter_date)
	state.hub_filter_date = date
	if seen == "" or seen == date:
		return false
	state.hub_filter = {"league": "", "interest": false}
	state.set_meta("hub_scope", "")
	state.hub_scroll = 0.0
	return true


static func is_full_fixture(fx: Dictionary) -> bool:
	if str(fx.get("detail", "full")) != "fast":
		return true
	return bool(fx.get("auto_full", false)) or int(fx.get("watched", 0)) == 1


static func day_competitions(plan: Array) -> Array:
	var out: Array = []
	for fx in plan:
		var cid := str((fx as Dictionary).get("competition_id", ""))
		if cid != "" and not out.has(cid):
			out.append(cid)
	return out


static func flags(view: Dictionary, plan: Array) -> Dictionary:
	var raw: Dictionary = view.get("filters", {})
	var day_comps := day_competitions(plan)
	var comp_detail := {}
	var full_rows := 0
	for fx in plan:
		var row: Dictionary = fx
		var cid := str(row.get("competition_id", ""))
		if cid != "" and not comp_detail.has(cid):
			comp_detail[cid] = str(row.get("detail", "full"))
		if is_full_fixture(row):
			full_rows += 1
	var comps: Array = []
	for cid in day_comps:
		if str(comp_detail.get(cid, "full")) != "fast":
			comps.append(cid)
	for cid in day_comps:
		if str(comp_detail.get(cid, "full")) == "fast":
			comps.append(cid)
	var league := str(raw.get("league", ""))
	if comps.size() < 2 or not comps.has(league):
		league = ""
	var marks := LeagueInterestMark.set_of(view.get("interests", []))
	var followed := 0
	for fx in plan:
		if LeagueInterestMark.follows(marks, fx):
			followed += 1
	var has_full := full_rows > 0
	var has_fast := plan.size() - full_rows > 0
	var mixed_detail := has_full and has_fast
	var scope := ""
	if mixed_detail:
		scope = "all" if str(view.get("scope", "")) == "all" else "full"
		if league != "" and str(comp_detail.get(league, "full")) == "fast":
			scope = "all"
	return {"mixed": comps.size() > 1, "league": league, "comps": comps, "marks": marks,
		"followed": followed, "interest": followed > 0 and bool(raw.get("interest", false)),
		"total": plan.size(), "comp_fast": comp_detail, "has_full": has_full,
		"has_fast": has_fast, "mixed_detail": mixed_detail, "scope": scope,
		"full_rows": full_rows}


static func select_league(state: Object, save: LeagueSave, league: String) -> void:
	var filter: Dictionary = state.hub_filter
	var next := "" if str(filter.get("league", "")) == league else league
	filter["league"] = next
	if next != "" and save != null and save.is_fast(next):
		state.set_meta("hub_scope", "all")
	state.hub_scroll = 0.0


static func select_scope(state: Object, save: LeagueSave, scope: String) -> void:
	var resolved := "all" if scope == "all" else "full"
	state.set_meta("hub_scope", resolved)
	if resolved == "full":
		var filter: Dictionary = state.hub_filter
		var league := str(filter.get("league", ""))
		if league != "" and save != null and save.is_fast(league):
			filter["league"] = ""
	state.hub_scroll = 0.0


static func shown(plan: Array, flags: Dictionary) -> Array:
	var out: Array = []
	var league := str(flags["league"])
	for fx in plan:
		var row: Dictionary = fx
		if league != "":
			if str(row.get("competition_id", "")) != league:
				continue
		elif str(flags.get("scope", "")) == "full" and not is_full_fixture(row):
			continue
		if bool(flags["interest"]) and not LeagueInterestMark.follows(flags["marks"], row):
			continue
		out.append(row)
	return out


static func filtered(flags: Dictionary) -> bool:
	return str(flags["league"]) != "" or bool(flags["interest"]) \
		or str(flags.get("scope", "")) == "full"


static func summary(count: int, total: int) -> String:
	return "SHOWING %d OF %d TODAY · CONTINUE PLAYS ALL" % [count, total]


static func strip_height(touch: bool) -> float:
	return LeagueReportFilters.strip_height(touch)


static func strip(vp: Vector2, flags: Dictionary, plan: Array, touch: bool,
		header: float, scroll: float) -> Dictionary:
	var wanted := _wanted(flags, plan)
	var h: float = UiChrome.tap_h(CHIP_H, touch)
	var band_h: float = strip_height(touch)
	if wanted.is_empty():
		return {"items": [], "content": 0.0, "scroll": 0.0, "max_scroll": 0.0,
			"view": Rect2(24.0, header, maxf(vp.x - 48.0, 1.0), band_h)}
	var y := header + CHIP_TOP
	var x := 24.0
	var chips: Array = []
	var width := 0.0
	for chip in wanted:
		var sized := _label_for(chip)
		var w: float = float(sized["w"])
		chips.append({"id": str(chip["id"]), "kind": "choice", "label": str(sized["label"]),
			"selected": bool(chip["selected"]), "pinned": true, "in_band": true,
			"rect": Rect2(x, y, w, h)})
		x += w + CHIP_GAP
		width = w
	var content: float = x - CHIP_GAP - 24.0
	var view_w: float = maxf(vp.x - 48.0, 1.0)
	var max_scroll: float = maxf(content - view_w, 0.0)
	var at: float = clampf(scroll, 0.0, max_scroll)
	var view := Rect2(24.0, header, view_w, band_h)
	var items: Array = [{"id": "", "kind": "band", "pinned": true,
		"rect": Rect2(0.0, header, vp.x, band_h), "view": view}]
	for chip in chips:
		var rect: Rect2 = chip["rect"]
		chip["rect"] = Rect2(rect.position.x - at, rect.position.y, rect.size.x, rect.size.y)
		chip["clip"] = view
		items.append(chip)
	return {"items": items, "content": content, "scroll": at, "max_scroll": max_scroll,
		"view": view, "chip_w": width}


static func _wanted(flags: Dictionary, plan: Array) -> Array:
	var wanted: Array = []
	if bool(flags.get("mixed_detail", false)):
		wanted.append({"id": SCOPE_CHIP + "full", "base": "FULL",
			"count": int(flags.get("full_rows", 0)),
			"selected": str(flags["scope"]) == "full"})
		wanted.append({"id": SCOPE_CHIP + "all", "base": "ALL",
			"count": int(flags["total"]),
			"selected": str(flags["scope"]) != "full"})
	if bool(flags["mixed"]):
		var base := "ALL LEAGUES" if bool(flags.get("mixed_detail", false)) else "ALL"
		wanted.append({"id": ALL_CHIP, "base": base, "count": int(flags["total"]),
			"selected": str(flags["league"]) == ""})
		for comp in flags["comps"]:
			var cid := str(comp)
			var fast := str((flags.get("comp_fast", {}) as Dictionary).get(cid, "full")) == "fast"
			wanted.append({"id": ALL_CHIP + cid, "comp": cid, "fast": fast,
				"count": _count_of(plan, cid),
				"selected": str(flags["league"]) == cid})
	if int(flags["followed"]) > 0:
		wanted.append({"id": INTEREST_CHIP, "base": "FOLLOWED",
			"count": int(flags["followed"]), "selected": bool(flags["interest"])})
	return wanted


static func _count_of(plan: Array, competition_id: String) -> int:
	var n := 0
	for fx in plan:
		if str((fx as Dictionary).get("competition_id", "")) == competition_id:
			n += 1
	return n


static func _base_label(item: Dictionary) -> String:
	if not item.has("comp"):
		return str(item.get("base", ""))
	var row := PLRepository.shared().competition(str(item["comp"]))
	var label := str(item["comp"])
	if not row.is_empty():
		label = str(row.get("short_name", row.get("name", item["comp"])))
	if bool(item.get("fast", false)):
		label += LeagueFloors.SEP + "FAST"
	return label


static func _short_label(item: Dictionary) -> String:
	if not item.has("comp"):
		return str(item.get("base", ""))
	var row := PLRepository.shared().competition(str(item["comp"]))
	var label := str(item["comp"]).substr(0, 6) if row.is_empty() \
		else LeagueCompetitionLabels.competition_chip_label(row, SHORT_W)
	if bool(item.get("fast", false)):
		label += LeagueFloors.SEP + "FAST"
	return label


static func _label_for(item: Dictionary) -> Dictionary:
	var bold := UiTheme.bold()
	var count := int(item.get("count", -1))
	for label in [_with_count(_base_label(item), count),
			_with_count(_short_label(item), count), _short_label(item)]:
		var w: float = ChromeRhythm.width(bold, label, CHIP_SIZE) + CHIP_PAD
		if w <= CHIP_MAX_W:
			return {"label": label, "w": maxf(CHIP_MIN_W, w)}
	return {"label": ChromeRhythm.fit(_short_label(item), bold, CHIP_SIZE,
		CHIP_MAX_W - CHIP_PAD), "w": CHIP_MAX_W}


static func _with_count(label: String, count: int) -> String:
	return label if count < 0 else "%s (%d)" % [label, count]
