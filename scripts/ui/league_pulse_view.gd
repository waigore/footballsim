class_name LeaguePulseView
extends RefCounted


static func build(screen: Object, _state: Dictionary, season: LeagueSeasonCore) -> Dictionary:
	var touch := bool(screen.touch) if screen != null else false
	var lens := _lens(screen)
	var category := _category(screen)
	if season == null or season.save == null:
		return _empty_view(touch, lens, category)
	var trip := WorldPulse.view(season.save, lens, category)
	var arcs: Array = trip.get("arcs", [])
	var counts: Dictionary = trip.get("counts", {})
	var lens_counts: Dictionary = counts.get("lens", {})
	var category_counts: Dictionary = counts.get("category", {})
	var lens_chips: Array = []
	for value in [WorldPulse.LENS_WORLD, WorldPulse.LENS_MY_TEAMS]:
		lens_chips.append({
			"id": "pulse:lens:" + value,
			"label": "%s %d" % [WorldPulseCopy.lens_label(value),
				int(lens_counts.get(value, 0))],
			"selected": value == lens,
		})
	var category_chips: Array = []
	for value in WorldPulse.CATEGORIES:
		category_chips.append({
			"id": "pulse:cat:" + value,
			"label": "%s %d" % [WorldPulseCopy.category_label(value),
				int(category_counts.get(value, 0))],
			"selected": value == category,
		})
	var empty: Dictionary = {}
	if arcs.is_empty():
		empty = WorldPulseCopy.empty_view(lens, category,
			bool(trip.get("has_followed", false)), int(trip.get("lens_total", 0)))
	var out := trip.duplicate(true)
	out["touch"] = touch
	out["lens_chips"] = lens_chips
	out["category_chips"] = category_chips
	out["empty"] = empty
	out["caption"] = _caption(str(trip.get("date", "")), arcs.size())
	out["footer"] = WorldPulseCopy.footer_text(int(trip.get("total", 0)),
		int(trip.get("cap", WorldPulse.CAP))) if bool(trip.get("capped", false)) else ""
	return out


static func _lens(screen: Object) -> String:
	var value := WorldPulse.LENS_WORLD
	if screen != null:
		value = str(screen.get_meta("pulse_lens", WorldPulse.LENS_WORLD))
	if value != WorldPulse.LENS_MY_TEAMS and value != WorldPulse.LENS_WORLD:
		return WorldPulse.LENS_WORLD
	return value


static func _category(screen: Object) -> String:
	var value := WorldPulse.CATEGORY_ALL
	if screen != null:
		value = str(screen.get_meta("pulse_category", WorldPulse.CATEGORY_ALL))
	return value if WorldPulse.CATEGORIES.has(value) else WorldPulse.CATEGORY_ALL


static func page(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return build(screen, ctx["state"], ctx["season"])


static func _caption(date: String, shown: int) -> String:
	var stamp := WorldPulseCopy.short_date(date)
	var count_text := "QUIET" if shown == 0 else "%d ARCS" % shown
	if stamp == "":
		return count_text
	return "%s · %s" % [stamp, count_text]


static func _empty_view(touch: bool, lens: String, category: String) -> Dictionary:
	var lens_chips: Array = []
	for value in [WorldPulse.LENS_WORLD, WorldPulse.LENS_MY_TEAMS]:
		lens_chips.append({"id": "pulse:lens:" + value,
			"label": "%s 0" % WorldPulseCopy.lens_label(value),
			"selected": value == lens})
	var category_chips: Array = []
	for value in WorldPulse.CATEGORIES:
		category_chips.append({"id": "pulse:cat:" + value,
			"label": "%s 0" % WorldPulseCopy.category_label(value),
			"selected": value == category})
	return {
		"date": "", "season": 0, "lens": lens, "category": category, "arcs": [],
		"total": 0, "cap": WorldPulse.CAP, "capped": false, "lens_total": 0,
		"counts": {"lens": {"world": 0, "my_teams": 0},
			"category": {"all": 0, "hot_seat": 0, "clubs": 0, "players": 0}},
		"my_clubs": [], "has_followed": false, "touch": touch,
		"lens_chips": lens_chips, "category_chips": category_chips,
		"empty": WorldPulseCopy.empty_view(lens, category, false, 0),
		"caption": "QUIET", "footer": "",
	}
