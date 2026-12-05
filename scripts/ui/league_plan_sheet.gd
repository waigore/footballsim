class_name LeaguePlanSheet
extends RefCounted


const HEAD_H := 18.0

var cache := {}


var names := InterestNames.new()


static func _place(vp: Vector2, touch: bool, left: float, right: float) -> Dictionary:
	if vp.x > 0.0:
		return LeagueReportCompact.grid(vp, touch)
	return {"cols": 1, "w": maxf(right - left, 0.0), "x": [left],
		"h": UiChrome.tap_h(LeagueReportCompact.COMPACT_H, touch), "gap": 0.0}


static func layout(plan: Array, interest: Dictionary, left: float, right: float,
		top: float, touch := false, vp := Vector2.ZERO) -> Array:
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
			items.append({"id": "", "kind": "league_head",
				"rect": Rect2(left, y, right - left, HEAD_H),
				"competition": comp, "matchday": int(fx.get("matchday", 1)),
				"stage": str(fx.get("stage", ""))})
			y += HEAD_H + gap
			row_top = y
		var played := str(fx.get("status", "")) == "played"
		var h: float = float(place["h"]) if compact and played \
			else maxf(row_h, LeagueBlock.height(fx))
		if col == 0:
			row_top = y
		var cell := Rect2(float(xs[col]), y, w, h)
		items.append({"id": "fixture:" + str(fx["id"]), "kind": "row", "rect": cell,
			"fixture": fx, "compact": compact and played,
			"home_ink": LeagueInterestMark.ink(interest, str(fx.get("home_club_id", ""))),
			"away_ink": LeagueInterestMark.ink(interest, str(fx.get("away_club_id", "")))})
		tallest = maxf(tallest, h)
		if not played:
			var chip := LeaguePlanRows.chip_rect(cell)
			var followed := LeagueInterestMark.follows(interest, fx)
			var live := bool(fx.get("live", false))
			var chip_id := "live:" + str(fx["id"]) if live \
				else ("" if followed else "toggle:" + str(fx["id"]))
			items.append({"id": chip_id, "kind": "chip",
				"rect": chip, "fixture": fx, "followed": followed})
		col += 1
		if col >= cols:
			y = row_top + tallest + gap
			col = 0
			tallest = 0.0
	if col > 0:
		y = row_top + tallest + gap
	return items