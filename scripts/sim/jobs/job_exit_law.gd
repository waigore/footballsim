class_name JobExitLaw
extends RefCounted


const HONEYMOON_DAYS := JobPressure.HONEYMOON_DAYS
const MIN_GAMES := JobPressure.MIN_GAMES
const PRESSURE_FLOOR := 0.30


static func after_fixture(save: LeagueSave, club_id: String, date: String) -> Dictionary:
	if save == null or club_id == "" or not JobSeat.available():
		return {}
	var seat := JobSeat.row(club_id)
	if str(seat.get("state", "")) != JobSeat.SEATED:
		return {}
	var manager_id := str(seat.get("manager_id", ""))
	var manager := JobPeople.manager(manager_id)
	if manager.is_empty() or str(manager.get("status", "")) != "employed":
		return {}
	if honeymoon(seat, date):
		return {}
	var pressure := pressure_of(club_id)
	var patience := JobSeat.board_patience(club_id)
	var chance := JobPressure.chance(pressure, patience)
	var roll := JobIds.unit("jobs|%s|%s|exit" % [date, club_id], 61)
	if chance > 0.0 and roll < chance:
		JobAppoint.sack(save, club_id, date, "performance")
		return {"exit": "sack", "club": club_id, "manager": manager_id}
	if pressure > 0.75 and JobIds.unit("jobs|%s|%s|mutual" % [date, club_id], 63) < 0.05:
		return _leave(save, club_id, manager_id, date, "mutual", JobNews.MUTUAL)
	if pressure <= 0.05 and JobIds.unit("jobs|%s|%s|resign" % [date, club_id], 62) < 0.002:
		return _leave(save, club_id, manager_id, date, "resign", JobNews.RESIGN)
	return {}


static func pressure_of(club_id: String) -> float:
	return JobPressure.pressure_of(club_id)


static func pressures(club_ids: Array) -> Dictionary:
	var batch := JobPressure.batch(club_ids)
	var out := {}
	for id in batch:
		out[str(id)] = float((batch[id] as Dictionary).get("pressure", 0.0))
	return out


static func target_position(club_id: String, competition_id: String) -> int:
	return JobPressure.target_position(club_id, competition_id)


static func position_of(table: Dictionary, competition_id: String) -> int:
	return JobPressure.position_of(table, competition_id)


static func honeymoon(seat: Dictionary, date: String) -> bool:
	return JobPressure.honeymoon(seat, date)


static func days_between(from: String, to: String) -> int:
	return JobPressure.days_between(from, to)


static func _leave(save: LeagueSave, club_id: String, manager_id: String, date: String,
		reason: String, kind: String) -> Dictionary:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	JobAppoint.vacate(save, club_id, date, reason)
	JobNews.write(kind, date, club_id, manager_id, "", reason)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return {"exit": reason, "club": club_id, "manager": manager_id}
