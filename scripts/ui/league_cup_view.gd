class_name LeagueCupView
extends RefCounted


const SEEN_KEY := "cup_draw_seen"
const BYES_LISTED := 8


static func stage_name(competition_id: String, round_id: String) -> String:
	if round_id == "":
		return ""
	var rule := LeagueCup.round_rule(competition_id, round_id)
	var label := str(rule.get("name", round_id))
	return label.to_upper() if label != "" else round_id.to_upper()


static func short_name(competition_id: String) -> String:
	var comp := PLRepository.shared().competition(competition_id)
	return str(comp.get("short_name", comp.get("name", competition_id)))


static func long_name(competition_id: String) -> String:
	var comp := PLRepository.shared().competition(competition_id)
	return str(comp.get("name", competition_id))


static func qualification_line(competition_id: String) -> String:
	var europe: Variant = LeagueCup.rules(competition_id).get("europe", {})
	if not europe is Dictionary or (europe as Dictionary).is_empty():
		return ""
	var comp := str((europe as Dictionary).get("competition", ""))
	var round_id := str((europe as Dictionary).get("round", ""))
	if comp == "" or round_id == "":
		return ""
	return "WINNER QUALIFIES FOR · %s · %s" % [comp, LeagueEurope.badge(round_id)]


static func next_date(competition_id: String) -> String:
	return LeagueCupState.next_date(competition_id)


static func clubs_left(competition_id: String) -> int:
	return LeagueCupState.clubs_left(competition_id)


static func draw_seen(save: LeagueSave, competition_id: String, round_id: String) -> bool:
	if save == null or round_id == "":
		return true
	return ("," + str(save.meta.get(SEEN_KEY, "")) + ",").find(
		",%s|%s," % [competition_id, round_id]) >= 0


static func mark_draw_seen(season: LeagueSeason, competition_id: String, round_id: String) -> void:
	if season == null or season.save == null or round_id == "":
		return
	if draw_seen(season.save, competition_id, round_id):
		return
	var seen := str(season.save.meta.get(SEEN_KEY, ""))
	var entry := "%s|%s" % [competition_id, round_id]
	season.save.put_meta(SEEN_KEY, entry if seen == "" else seen + "," + entry)


static func pending_draw(season: LeagueSeason, competition_id: String, round_id: String) -> bool:
	if season == null or round_id == "" or LeagueCupState.winner(competition_id) != "":
		return false
	if not LeagueCup.has_round(competition_id, round_id):
		return false
	return not draw_seen(season.save, competition_id, round_id)


static func card(season: LeagueSeason, competition_id: String) -> Dictionary:
	var stage := LeagueCupState.stage(competition_id)
	var honour := LeagueCupState.honours(competition_id)
	return {
		"id": competition_id, "name": short_name(competition_id),
		"full": long_name(competition_id), "kind": LeagueCup.kind(competition_id),
		"stage": stage, "stage_name": stage_name(competition_id, stage),
		"next_date": next_date(competition_id), "clubs": clubs_left(competition_id),
		"winner": str(honour.get("winner_name", "")),
		"winner_id": str(honour.get("winner", "")),
		"complete": not honour.is_empty(),
		"detail": LeagueCup.detail_of(season.save, competition_id),
		"pending_draw": pending_draw(season, competition_id, stage),
	}


static func cups(season: LeagueSeason) -> Array:
	var full_rows: Array = []
	var fast_rows: Array = []
	if season == null or season.save == null:
		return full_rows
	for cid in LeagueCupActive.ids(season.save):
		var row := card(season, str(cid))
		if str(row.get("detail", "full")) == "fast":
			fast_rows.append(row)
		else:
			full_rows.append(row)
	full_rows.append_array(fast_rows)
	return full_rows


static func cup(season: LeagueSeason, competition_id: String, round_id: String) -> Dictionary:
	var base := {
		"id": competition_id, "name": short_name(competition_id),
		"full": long_name(competition_id), "rounds": [], "ties": [], "chosen": "",
		"stage": "", "stage_name": "", "next_date": "", "clubs": 0, "winner": "",
		"pending_draw": false, "inactive": true, "draw": {}, "field": "",
		"detail": LeagueCup.detail_of(season.save if season != null else null, competition_id),
	}
	var active := LeagueCupActive.ids(season.save) if season != null and season.save != null else []
	var finals := not active.has(competition_id) and LeagueFinalsRules.has_finals(competition_id)
	if not active.has(competition_id) and not finals:
		return base
	var rounds := LeagueFinalsSeries.bracket(competition_id) if finals \
		else LeagueCupState.bracket(competition_id)
	var stage := "" if finals else LeagueCupState.stage(competition_id)
	var interest := LeagueInterestMark.set_of(
		season.record.interest.interests() if season != null and season.record != null else [])
	var chosen := round_id
	if chosen == "" or LeagueCup.round_index(competition_id, chosen) < 0:
		chosen = stage
	if chosen == "" and not rounds.is_empty():
		chosen = str((rounds[0] as Dictionary).get("id", ""))
	var rail: Array = []
	var ties: Array = []
	for row in rounds:
		var rid := str(row.get("id", ""))
		var legs := fixtures_of(competition_id, rid)
		var decorated: Array = []
		for i in range((row.get("ties", []) as Array).size()):
			var tie: Dictionary = (row["ties"] as Array)[i]
			var slots: Dictionary = legs.get(i, {})
			var copy: Dictionary = tie.duplicate(true)
			copy["index"] = i
			copy["legs"] = int(row.get("legs", 1))
			copy["played_fixture"] = str(slots.get("played", ""))
			copy["open_fixture"] = str(slots.get("open", ""))
			copy["followed"] = interest.has(str(tie.get("home", ""))) \
				or interest.has(str(tie.get("away", "")))
			decorated.append(copy)
		rail.append({
			"id": rid, "name": str(row.get("name", "")) if finals else stage_name(competition_id, rid),
			"date": str(row.get("date", "")), "venue": CupHosting.venue_for(competition_id, rid),
			"count": decorated.size(), "complete": bool(row.get("complete", false)),
			"selected": rid == chosen, "legs": int(row.get("legs", 1)),
			"drawn": LeagueCup.has_round(competition_id, rid), "ties": decorated,
		})
		if rid == chosen:
			ties = decorated
	base["rounds"] = rail
	base["ties"] = ties
	base["chosen"] = chosen
	if finals:
		return finals_view(season, competition_id, base)
	base["stage"] = stage
	base["stage_name"] = stage_name(competition_id, chosen)
	base["next_date"] = next_date(competition_id)
	base["clubs"] = clubs_left(competition_id)
	base["winner"] = str(LeagueCupState.honours(competition_id).get("winner_name", ""))
	base["pending_draw"] = pending_draw(season, competition_id, chosen)
	base["field"] = LeagueCupPools.field_line(season.save, competition_id)
	if str(base["field"]) == "":
		base["field"] = byes_line(season.save, competition_id)
	if competition_id == "SC" and season != null and season.save != null:
		var swiss := SwissCrossBorder.cup_lines(season.save)
		if not swiss.is_empty():
			base["field"] = str(swiss[0])
			base["notes"] = swiss.slice(1)
		base["qualification"] = qualification_line(competition_id)
	if competition_id == "SVC" and season != null and season.save != null:
		base["qualification"] = qualification_line(competition_id)
	if competition_id == "ISC" and season != null and season.save != null:
		base["qualification"] = qualification_line(competition_id)
	if competition_id == "ISSC":
		base["notes"] = ["SEASON OPENER · AT THE IPL CHAMPION'S GROUND"]
	base["inactive"] = false
	base["draw"] = draw(season, competition_id, chosen)
	base["interests"] = season.record.interest.interests() if season != null \
		and season.record != null else []
	return base


static func byes_line(save: LeagueSave, competition_id: String) -> String:
	var rounds := LeagueCup.rounds(competition_id)
	var sources := LeagueCupPools.reading(save, competition_id)
	for i in range(1, rounds.size()):
		var round_id := str((rounds[i] as Dictionary).get("id", ""))
		var late := LeagueCup.entrants(competition_id, round_id)
		if late.is_empty():
			continue
		if late.size() > BYES_LISTED:
			return ""
		var round_name := stage_name(competition_id, round_id)
		var parts: Array = []
		for club_id in late:
			var cell: Variant = sources.get(str(club_id), {})
			var source := str((cell as Dictionary).get("source", "")) if cell is Dictionary else ""
			var name := LeagueCup.name_of(str(club_id)).to_upper()
			parts.append(name if source == "" else "%s · %s" % [name, source])
		return "%d BYES TO %s  %s" % [late.size(), round_name,
			"  /  ".join(PackedStringArray(parts))]
	return ""


static func finals_view(season: LeagueSeason, competition_id: String, base: Dictionary) -> Dictionary:
	base["name"] = "%s FINALS" % str(base["name"]).to_upper()
	base["inactive"] = false
	var index := LeagueFinalsSeries.season_index(season, competition_id)
	for row in LeagueFinalsSeries.honours(season.save, competition_id):
		if int((row as Dictionary)["season_index"]) == index:
			base["winner"] = LeagueTie.club_name(str((row as Dictionary)["champions"]))
	var clubs := {}
	for row in base["rounds"]:
		for tie in (row as Dictionary)["ties"]:
			clubs[str(tie["home"])] = true
			clubs[str(tie["away"])] = true
	base["clubs"] = clubs.size()
	base["interests"] = season.record.interest.interests() if season.record != null else []
	return base


static func draw(season: LeagueSeason, competition_id: String, round_id: String) -> Dictionary:
	var chosen := round_id if round_id != "" else LeagueCupState.stage(competition_id)
	var rule := LeagueCup.round_rule(competition_id, chosen)
	var regional := bool(rule.get("regional", false))
	var pairs: Array = []
	for row in LeagueCupState.bracket(competition_id):
		if str((row as Dictionary).get("id", "")) != chosen:
			continue
		for tie in row.get("ties", []):
			var tie_data: Dictionary = tie
			pairs.append({
				"pot": ("NORTH" if LeagueCup.region_of(str(tie_data["home"])) == "north" else "SOUTH") \
					if regional else "OPEN DRAW",
				"home": str(tie_data["home"]), "away": str(tie_data["away"]),
				"home_name": str(tie_data["home_name"]),
				"away_name": str(tie_data["away_name"]),
				"played": bool(tie_data.get("played", false)),
			})
	return {
		"competition": competition_id, "name": short_name(competition_id),
		"round": chosen, "round_name": stage_name(competition_id, chosen),
		"date": str(rule.get("date", "")), "pairs": pairs,
		"venue": CupHosting.venue_for(competition_id, chosen),
		"seen": draw_seen(season.save if season != null else null, competition_id, chosen),
		"regional": regional, "legs": int(rule.get("legs", 1)),
	}


static func fixtures_of(competition_id: String, round_id: String) -> Dictionary:
	return LeagueCupState.fixture_slots(competition_id, round_id)


static func score_line(tie: Dictionary) -> String:
	if not bool(tie.get("played", false)):
		return ""
	var line := "%d – %d" % [int(tie.get("home_goals", 0)), int(tie.get("away_goals", 0))]
	if int(tie.get("pens_home", -1)) >= 0:
		line += "  (%d–%d PENS)" % [int(tie.get("pens_home", 0)), int(tie.get("pens_away", 0))]
	elif bool(tie.get("extra_time", false)):
		line += "  AET"
	return line
