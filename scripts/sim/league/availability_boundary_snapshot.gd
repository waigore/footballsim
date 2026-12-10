class_name AvailabilityBoundarySnapshot
extends RefCounted


const BOUNDARY_KEY := "availability_boundary_injuries"


static func snapshot_boundary_prior(season: LeagueSeason) -> void:
	if season == null or season.save == null:
		return
	var injuries := {}
	for row in PLDatabase.rows("SELECT * FROM league_absence WHERE kind = ?;",
			[AvailabilityConstraints.KIND_INJURY]):
		injuries[str(row.get("player_id", ""))] = {
			"days": int(row.get("days_left", 0)),
			"rate": float(row.get("rate", 1.0)),
			"club": str(row.get("club_id", "")),
		}
	season.save.put_meta(BOUNDARY_KEY, JSON.stringify({
		"date": str(season.save.current_date()), "injuries": injuries}))


static func carried_breaches() -> Array:
	var season := LeagueSeason.active
	if season == null or season.save == null:
		return []
	var snapshot := _prior()
	if snapshot.is_empty():
		return []
	var prior: Dictionary = snapshot.get("injuries", {})
	var today := str(season.save.current_date())
	var from := str(snapshot.get("date", ""))
	var elapsed := 0
	if from != "" and today != "":
		elapsed = maxi(FixtureCalendar.days_from(today) - FixtureCalendar.days_from(from), 0)
	var found: Array = []
	for player_id in prior:
		var record: Dictionary = prior[player_id]
		var left := int(record.get("days", 0)) \
			- int(round(float(elapsed) * float(record.get("rate", 1.0))))
		if left <= 0:
			continue
		if not still_rostered(str(player_id), str(record.get("club", ""))):
			continue
		var row := PLDatabase.row(
			"SELECT days_left FROM league_absence WHERE player_id = ? AND kind = ?;",
			[str(player_id), AvailabilityConstraints.KIND_INJURY])
		if row.is_empty():
			found.append(_breach(
				"%s's open injury (%d days left) was wiped at the boundary"
				% [str(player_id), left]))
			continue
		if int(row.get("days_left", -1)) != left:
			found.append(_breach(
				"%s's carried injury holds %d days, not the %d the crossing tick leaves"
				% [str(player_id), int(row.get("days_left", -1)), left]))
	return found


static func still_rostered(player_id: String, club_id: String) -> bool:
	var row := PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id])
	if row.is_empty():
		return false
	return club_id == "" or str(row.get("club_id", "")) == club_id


static func _prior() -> Dictionary:
	var raw := str(PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;",
		[BOUNDARY_KEY]).get("value", ""))
	if raw == "":
		return {}
	return JSON.parse_string(raw)


static func _breach(detail: String) -> Dictionary:
	return AvailabilityConstraints.breach(AvailabilityConstraints.ID_BOUNDARY, detail)
