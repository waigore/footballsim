class_name LeaguePlanSheet
extends RefCounted


const HEAD_H := 18.0

const HEAD_SIZE := &"caption"


var cache := {}


var names := InterestNames.new()


static func head_height() -> float:
	return maxf(HEAD_H, ceilf(ChromeRhythm.box_h(UiTheme.bold(), HEAD_SIZE)))


static func _place(vp: Vector2, touch: bool, left: float, right: float) -> Dictionary:
	if vp.x > 0.0:
		var grid := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, ResponsiveGrid.MAX_COLS,
			ResponsiveGrid.GUTTER)
		return {"cols": int(grid["cols"]), "w": float(grid["cell_w"]), "x": grid["xs"],
			"h": LeagueReportCompact.row_h(touch), "gap": float(grid["gutter"])}
	return {"cols": 1, "w": maxf(right - left, 0.0), "x": [left],
		"h": LeagueReportCompact.row_h(touch), "gap": 0.0}


static func auto_tag(fx: Dictionary) -> String:
	if str(fx.get("detail", "full")) != "fast":
		return ""
	if int(fx.get("watched", 0)) == 1:
		return "FULL · WATCH"
	if bool(fx.get("auto_full", false)):
		return "FULL · FOLLOWED"
	return ""


static func layout(plan: Array, interest: Dictionary, left: float, right: float,
		top: float, touch := false, vp := Vector2.ZERO, doors: Dictionary = {}) -> Array:
	var items: Array = []
	var place := _place(vp, touch, left, right)
	var cols := int(place["cols"])
	var xs: Array = place["x"]
	var w := float(place["w"])
	var compact := vp.x > 0.0
	var y := top
	var last_comp := ""
	var row_h: float = LeagueChrome.plan_row_h(touch)
	var gap: float = LeagueChrome.plan_row_gap(touch)
	var col := 0
	var row_top := y
	var tallest := 0.0
	for fx in plan:
		var comp := str(fx.get("competition_id", ""))
		if comp != "" and comp != last_comp:
			if col > 0:
				y = row_top + tallest + gap
				col = 0
				tallest = 0.0
			last_comp = comp
			var door := str(fx.get("comp_door", doors.get(comp, "")))
			var head_h := head_height()
			if door != "" and touch:
				head_h = maxf(head_h, UiChrome.TAP_H)
			items.append({"id": door, "kind": "league_head", "clickable": door != "",
				"fast": str(fx.get("detail", "")) == "fast",
				"rect": Rect2(left, y, right - left, head_h),
				"competition": comp, "matchday": int(fx.get("matchday", 1)),
				"stage": str(fx.get("stage", ""))})
			y += head_h + gap
			row_top = y
		var played := str(fx.get("status", "")) == "played"
		var auto := auto_tag(fx)
		var base_h: float = float(place["h"]) if compact and played \
			else maxf(row_h, LeagueBlock.height(fx))
		var tagged := str(fx.get("storyline_tag", "")) != "" or auto != ""
		var has_sub := tagged or str(fx.get("storyline_cue", "")) != ""
		var extra := 0.0
		if has_sub:
			var sub_y := 0.0
			if compact and played:
				sub_y = StoryCue.subline_y(base_h, base_h, true, UiTheme.bold(),
					LeagueReportCompact.NAME_SIZE)
			else:
				var line_h := minf(base_h, LeagueBlock.BASE) if played else base_h
				sub_y = StoryCue.subline_y(base_h, line_h, played,
					UiTypography.font(PlanRow.NAME_SIZE), PlanRow.NAME_SIZE)
			extra = maxf(0.0, sub_y + StoryPill.height_for() + StoryCue.BOTTOM_PAD - base_h)
		var h: float = base_h + extra
		if col == 0:
			row_top = y
		var cell := Rect2(float(xs[col]), y, w, h)
		items.append({"id": "fixture:" + str(fx["id"]), "kind": "row", "rect": cell,
			"fixture": fx, "compact": compact and played, "base_h": base_h,
			"auto_tag": auto,
			"home_ink": LeagueInterestMark.ink(interest, str(fx.get("home_club_id", ""))),
			"away_ink": LeagueInterestMark.ink(interest, str(fx.get("away_club_id", "")))})
		tallest = maxf(tallest, h)
		if not played:
			var chip_cell := Rect2(cell.position, Vector2(cell.size.x, minf(cell.size.y, base_h)))
			var chip := LeaguePlanRows.chip_rect(chip_cell)
			items.append({"id": "toggle:" + str(fx["id"]), "kind": "chip",
				"rect": chip, "fixture": fx})
		col += 1
		if col >= cols:
			y = row_top + tallest + gap
			col = 0
			tallest = 0.0
	if col > 0:
		y = row_top + tallest + gap
	return items