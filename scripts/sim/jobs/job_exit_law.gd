class_name JobExitLaw
extends RefCounted


const HONEYMOON_DAYS := 28
const MIN_GAMES := 6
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
	var chance := clampf((pressure - (patience - 0.40)) * 0.20, 0.0, 0.20)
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
	var club := PLRepository.shared().club(club_id)
	if club.is_empty():
		return 0.0
	var competition_id := str(club.get("competition_id", ""))
	var table := PLDatabase.row(
		"SELECT * FROM league_table WHERE club_id = ? AND competition_id = ?;",
		[club_id, competition_id])
	if table.is_empty():
		return 0.0
	var played := int(table.get("played", 0))
	if played < MIN_GAMES:
		return 0.0
	var target := target_position(club_id, competition_id)
	var position := position_of(table, competition_id)
	var ppg := float(int(table.get("points", 0))) / float(maxi(played, 1))
	var target_ppg := clampf(2.45 - 0.095 * float(target - 1), 0.55, 2.45)
	return maxf(target_ppg - ppg, 0.0) + maxf(float(position - target), 0.0) * 0.06


static func target_position(club_id: String, competition_id: String) -> int:
	var reputation := int(MarketFinance.reputation(club_id))
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club c JOIN club_finance f ON f.club_id = c.id "
		+ "WHERE c.competition_id = ? AND c.stub = 0 AND f.reputation > ?;",
		[competition_id, reputation])
	return int(row.get("n", 0)) + 1


static func position_of(table: Dictionary, competition_id: String) -> int:
	var points := int(table.get("points", 0))
	var goal_diff := int(table.get("gf", 0)) - int(table.get("ga", 0))
	var goals := int(table.get("gf", 0))
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_table WHERE competition_id = ? AND club_id <> ? "
		+ "AND (points > ? OR (points = ? AND (gf - ga) > ?) "
		+ "OR (points = ? AND (gf - ga) = ? AND gf > ?));",
		[competition_id, str(table.get("club_id", "")), points, points, goal_diff,
			points, goal_diff, goals])
	return int(row.get("n", 0)) + 1


static func honeymoon(seat: Dictionary, date: String) -> bool:
	var appointed := str(seat.get("appointed_on", ""))
	if appointed == "":
		return false
	return days_between(appointed, date) < HONEYMOON_DAYS


static func days_between(from: String, to: String) -> int:
	if from.length() < 10 or to.length() < 10:
		return 0
	var a := Time.get_unix_time_from_datetime_string(from.substr(0, 10) + "T00:00:00")
	var b := Time.get_unix_time_from_datetime_string(to.substr(0, 10) + "T00:00:00")
	if a <= 0.0 or b <= 0.0:
		return 0
	return absi(int((b - a) / 86400.0))


static func _leave(save: LeagueSave, club_id: String, manager_id: String, date: String,
		reason: String, kind: String) -> Dictionary:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	JobAppoint.vacate(save, club_id, date, reason)
	JobNews.write(kind, date, club_id, manager_id, "", reason)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return {"exit": reason, "club": club_id, "manager": manager_id}
