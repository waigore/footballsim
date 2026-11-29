class_name LeaguePlanSheet
extends RefCounted


var cache := {}


var names := InterestNames.new()


static func layout(plan: Array, interest: Dictionary, left: float, right: float,
		top: float, touch := false) -> Array:
	var items: Array = []
	var y := top
	var last_comp := ""
	var row_h: float = LeagueChrome.plan_row_h(touch)
	var gap: float = LeagueChrome.plan_row_gap(touch)
	for fx in plan:


		var comp := str(fx.get("competition_id", ""))


		if comp != "" and comp != last_comp:
			last_comp = comp
			items.append({"id": "", "kind": "league_head",
				"rect": Rect2(left, y, right - left, 18.0),
				"competition": comp, "matchday": int(fx.get("matchday", 1)),
				"stage": str(fx.get("stage", ""))})
			y += 18.0 + gap


		var h: float = maxf(row_h, LeagueBlock.height(fx))
		var row := Rect2(left, y, right - left, h)
		items.append({"id": "fixture:" + str(fx["id"]), "kind": "row", "rect": row,
			"fixture": fx,
			"home_ink": LeagueInterestMark.ink(interest, str(fx.get("home_club_id", ""))),
			"away_ink": LeagueInterestMark.ink(interest, str(fx.get("away_club_id", "")))})


		if str(fx.get("status", "")) != "played" and not LeagueCup.is_cup_fixture(fx):
			var chip := Rect2(row.end.x - 72.0, y + 2.0, 68.0, h - 4.0)


			var followed := LeagueInterestMark.follows(interest, fx)
			items.append({"id": "" if followed else "toggle:" + str(fx["id"]), "kind": "chip",
				"rect": chip, "fixture": fx, "followed": followed})
		y += h + gap
	return items
