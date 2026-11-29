class_name AvailabilityYellow
extends RefCounted


const ID_LEAGUE_ONLY := "C-AVAIL-06"
const ID_LEAGUE_LENGTH := "C-AVAIL-07"
const KIND_SUSPENSION := "suspension"
const GRADE_YELLOW := "yellow"


static func breaches() -> Array:
	var found: Array = []
	found.append_array(_length_breaches())
	found.append_array(_ban_scope_breaches())
	return found


static func league_ids() -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT competition_id FROM league_rules ORDER BY competition_id;"):
		var cid := str(row.get("competition_id", ""))
		if is_domestic_league(cid):
			out.append(cid)
	return out


static func is_domestic_league(competition_id: String) -> bool:
	if competition_id == "":
		return false
	if LeagueCup.is_cup(competition_id) or LeagueUefa.is_continental(competition_id):
		return false
	return not PLRepository.shared().competition(competition_id).is_empty()


static func _length_breaches() -> Array:
	var found: Array = []
	for cid in league_ids():
		var competition := str(cid)
		var last := SeasonAvailability.last_matchday(competition)
		if last <= 0:
			found.append(_breach(ID_LEAGUE_LENGTH,
				"%s declares no last matchday, so its cut-offs cannot be read" % competition))
			continue
		for step in SeasonAvailability.yellow_cutoffs(competition):
			found.append_array(_step_breaches(competition, step, last))
	return found


static func _step_breaches(competition: String, step: Dictionary, last: int) -> Array:
	var found: Array = []
	var stated := int(step.get("stated", 0))
	var expected := last if stated == 0 else mini(stated, last)
	var actual := int(step.get("by", -1))
	var cards := int(step.get("cards", 0))
	if actual != expected:
		found.append(_breach(ID_LEAGUE_LENGTH,
			"%s's %d-card cut-off reads %d, not %d against its length %d"
			% [competition, cards, actual, expected, last]))
	if actual > last:
		found.append(_breach(ID_LEAGUE_LENGTH,
			"%s's %d-card cut-off (%d) passes its last matchday %d"
			% [competition, cards, actual, last]))
	return found


static func _ban_scope_breaches() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE kind = ? AND grade = ?;",
			[KIND_SUSPENSION, GRADE_YELLOW]):
		var player_id := str(row.get("player_id", ""))
		var competition := str(row.get("competition_id", ""))
		if is_domestic_league(competition):
			continue
		found.append(_breach(ID_LEAGUE_ONLY,
			"%s's yellow ban is booked in %s, not a domestic league"
			% [player_id, competition]))
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}
