class_name LeagueConmebolView
extends RefCounted


static func hub(screen: Object) -> Dictionary:
	var season = screen.season
	var save: LeagueSave = season.save if season != null else null
	var ids: Array = LeagueConmebol.active_ids(save) if save != null else []
	var date: String = save.current_date() if save != null else ""
	var plan: Array = []
	if season != null:
		for fx in season.plan():
			if ids.has(str(fx.get("competition_id", ""))):
				plan.append(fx)
	var cards: Array = []
	for cid in ids:
		cards.append(LeagueConmebol.card(save, str(cid)))
	return {"date": date, "day": FixtureCalendar.day_label(date) if date != "" else "",
		"cards": cards, "tonight": plan,
		"interests": season.record.interest.interests() if season != null else [],
		"touch": bool(screen.touch)}


static func stage(screen: Object) -> Dictionary:
	var save: LeagueSave = screen.season.save if screen.season != null else null
	var ids: Array = LeagueConmebol.active_ids(save) if save != null else []
	var comp := str(screen.state.europe.get("comp", ""))
	if comp == "" or not ids.has(comp):
		comp = "LIB" if ids.has("LIB") else (str(ids[0]) if not ids.is_empty() else "")
	var groups: Array = []
	if comp != "" and LeagueConmebol.has_stage(comp, LeagueConmebol.GROUP_STAGE):
		for group_id in LeagueGroupFixtures.groups(comp):
			groups.append({"id": str(group_id),
				"rows": LeagueGroupFixtures.table(comp, str(group_id))})
	var tabs: Array = [
		{"id": "groups", "label": "GROUP STAGE"},
		{"id": "bracket", "label": "BRACKET"},
	]
	return {"comp": comp, "short": _short(comp), "stage": LeagueConmebol.stage_label(comp),
		"tab": "groups", "tabs": tabs, "groups": groups,
		"touch": bool(screen.touch),
		"interests": screen.season.record.interest.interests() if screen.season != null else []}


static func _short(competition_id: String) -> String:
	return str(PLRepository.shared().competition(competition_id).get("short_name",
		competition_id))
