class_name LeagueAfcView
extends RefCounted


const TABLE := "table"
const BRACKET := "bracket"
const SECTION_LABELS := {"west": "WEST ZONE", "east": "EAST ZONE"}


static func hub(screen: Object) -> Dictionary:
	var season = screen.season
	var save: LeagueSave = season.save if season != null else null
	var ids: Array = LeagueAfc.active_ids(save) if save != null else []
	var date: String = save.current_date() if save != null else ""
	var plan: Array = []
	if season != null:
		for fx in season.plan():
			if ids.has(str(fx.get("competition_id", ""))):
				plan.append(fx)
	var cards: Array = []
	var has_fast := false
	for cid in ids:
		var card := LeagueAfc.card(save, str(cid))
		card["detail"] = LeagueContinental.detail_of(save, str(cid))
		if str(card["detail"]) == "fast":
			has_fast = true
		cards.append(card)
	return {"date": date, "day": FixtureCalendar.day_label(date) if date != "" else "",
		"cards": cards, "tonight": plan, "fast_notice": has_fast,
		"interests": season.record.interest.interests() if season != null else [],
		"touch": bool(screen.touch)}


static func stage(screen: Object) -> Dictionary:
	var save: LeagueSave = screen.season.save if screen.season != null else null
	var ids: Array = LeagueAfc.active_ids(save) if save != null else []
	var comp := str(screen.state.europe.get("comp", ""))
	if comp == "" or not ids.has(comp):
		comp = str(ids[0]) if not ids.is_empty() else ""
	var tab := str(screen.state.europe.get("tab", ""))
	if tab != BRACKET:
		tab = TABLE
	var interests: Array = screen.season.record.interest.interests() if screen.season != null \
		else []
	var comps: Array = []
	for cid in ids:
		comps.append({"id": str(cid), "short": short(str(cid))})
	var detail := LeagueContinental.detail_of(save, comp)
	return {"comp": comp, "short": short(comp), "stage": LeagueAfc.stage_label(comp) \
			if comp != "" else "",
		"detail": detail, "fast_notice": detail == "fast",
		"comps": comps, "tab": tab, "tabs": [
			{"id": TABLE, "label": LeagueAfc.badge(LeagueAfc.table_stage(comp)) \
				if comp != "" else "TABLES"},
			{"id": BRACKET, "label": "KNOCKOUT"}],
		"zones": zones(comp, interests) if tab == TABLE else [],
		"sections": sections(comp, interests) if tab == BRACKET else [],
		"touch": bool(screen.touch), "interests": interests}


static func zones(competition_id: String, interests: Array) -> Array:
	var out: Array = []
	if competition_id == "" or not LeagueAfc.has_stage(competition_id,
			LeagueAfc.table_stage(competition_id)):
		return out
	var followed := LeagueInterestMark.set_of(interests)
	for zone in LeagueAfc.ZONES:
		var blocks: Array = []
		if competition_id == LeagueAfc.ELITE:
			blocks.append({"caption": "LEAGUE STAGE · TOP %d TO THE ROUND OF 16"
				% LeagueAfcLeaguePhase.ADVANCE,
				"rows": _rows(LeagueAfcLeaguePhase.table(str(zone)),
					LeagueAfcLeaguePhase.ADVANCE, "acle", followed)})
		else:
			for letter in LeagueAfcGroups.letters(str(zone)):
				blocks.append({"caption": "GROUP " + str(letter),
					"rows": _rows(LeagueAfcGroups.table(str(letter)), 2, "r16", followed)})
		out.append({"id": str(zone), "label": str(SECTION_LABELS[zone]), "blocks": blocks})
	return out


static func sections(competition_id: String, interests: Array) -> Array:
	var out: Array = []
	if competition_id == "":
		return out
	for section in LeagueAfcTies.sections(competition_id, interests):
		var row: Dictionary = (section as Dictionary).duplicate()
		var id := str(row["id"])
		row["label"] = str(SECTION_LABELS.get(id, "FINALS · WEST v EAST" \
			if competition_id == LeagueAfc.ELITE else "FINAL · WEST v EAST"))
		out.append(row)
	return out


static func _rows(table: Array, advance: int, band: String, followed: Dictionary) -> Array:
	var out: Array = []
	for source in table:
		var row: Dictionary = (source as Dictionary).duplicate()
		var club := str(row.get("club_id", ""))
		row["club_name"] = LeagueUefa.club_name(club)
		row["band"] = band if int(row.get("position", 99)) <= advance else "out"
		row["interested"] = followed.has(club)
		out.append(row)
	return out


static func short(competition_id: String) -> String:
	if competition_id == "":
		return "AFC"
	return str(PLRepository.shared().competition(competition_id).get("short_name",
		competition_id))
