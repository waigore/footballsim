class_name WikiAbsence
extends RefCounted


const TAGS := {"injury": "INJ", "suspension": "BAN"}
const SEPARATOR := "  ·  "


static func statuses(club_id: String) -> Dictionary:
	var parts := {}
	if club_id == "" or not SeasonAvailability.enabled():
		return {}
	for row in SeasonAvailability.rows(club_id):
		var text := status(row, club_id)
		if text == "":
			continue
		var id := str(row.get("player_id", ""))
		if not parts.has(id):
			parts[id] = []
		parts[id].append(text)
	var out := {}
	for id in parts:
		out[id] = SEPARATOR.join(parts[id])
	return out


static func status_of(club_id: String, player_id: String) -> String:
	if player_id == "":
		return ""
	return str(statuses(club_id).get(player_id, ""))


static func status(row: Dictionary, club_id: String) -> String:
	var kind := str(row.get("kind", ""))
	if not TAGS.has(kind):
		return ""
	var parts: Array = [str(TAGS[kind])]
	if kind == SeasonAvailability.KIND_SUSPENSION:
		var name := competition_name(str(row.get("competition_id", "")))
		if name != "":
			parts.append(name)
	var back := return_text(row, club_id)
	if back != "":
		parts.append(back)
	return SEPARATOR.join(PackedStringArray(parts))


static func competition_name(competition_id: String) -> String:
	if competition_id == "":
		return ""
	return str(PLRepository.shared().competition_name(competition_id))


static func return_text(row: Dictionary, club_id: String) -> String:
	if str(row.get("kind", "")) == SeasonAvailability.KIND_SUSPENSION:
		return ban_return(club_id, int(row.get("matches_left", 0)),
			str(row.get("competition_id", "")))
	return injury_return(row)


static func injury_return(row: Dictionary) -> String:
	var due := str(row.get("due_on", ""))
	if due == "":
		var days := int(row.get("days_left", 0))
		if days > 0:
			var today := season_day()
			if today != "":
				due = FixtureCalendar.add_days(today, days)
	var label := FixtureCalendar.day_label(due)
	return "BACK " + label if label != "" else ""


static func ban_return(club_id: String, matches_left: int,
		competition_id: String = "") -> String:
	if matches_left <= 0 or club_id == "":
		return ""
	if competition_id != "":
		var kind := BanScope.kind_of(competition_id)
		if kind != "" and not BanScope.kind_available(club_id, kind):
			return "LAPSES AT SEASON END"
	var fixtures := PLRepository.shared().upcoming(club_id, matches_left + 1, competition_id)
	if fixtures.size() <= matches_left:
		return "BACK AFTER SEASON"
	var date := str((fixtures[matches_left] as Dictionary).get("kickoff", ""))
	var label := FixtureCalendar.day_label(date)
	return "BACK " + label if label != "" else "BACK AFTER SEASON"


static func season_day() -> String:
	var season := LeagueSeason.active
	if season == null or season.save == null:
		return ""
	return str(season.save.current_date())
