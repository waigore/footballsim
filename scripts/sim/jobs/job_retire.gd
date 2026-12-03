class_name JobRetire
extends RefCounted


static func review(save: LeagueSave, _played_index: int, start: String) -> Dictionary:
	if save == null or not JobSeat.available():
		return {"ok": false}
	var reviewed := season_review(save, start)
	var expired := expire_contracts(save, start)
	var retired := retire_age(save, start)
	JobSearch.fill_all(save, start)
	JobBootstrap.top_up(save, JobBootstrap.active_clubs(save))
	PLRepository.shared().invalidate()
	return {"ok": true, "reviewed": reviewed, "expired": expired, "retired": retired}


static func season_review(save: LeagueSave, start: String) -> int:
	var moved := 0
	for row in PLDatabase.rows("SELECT * FROM club_seat WHERE state = 'seated';"):
		var club_id := str(row.get("club_id", ""))
		if not save.actives.has(str(PLRepository.shared().club(club_id).get(
				"competition_id", ""))):
			continue
		var pressure := JobExitLaw.pressure_of(club_id)
		var position := _final_position(club_id)
		var target := JobExitLaw.target_position(club_id,
			str(PLRepository.shared().club(club_id).get("competition_id", "")))
		if position <= 0 or position <= target + 3:
			continue
		if JobExitLaw.honeymoon(row, start):
			continue
		var roll := JobIds.unit("jobs|%s|%s|review" % [start, club_id], 71)
		if roll >= clampf(pressure * 0.20, 0.0, 0.18):
			continue
		var manager_id := str(row.get("manager_id", ""))
		PLDatabase.transaction("BEGIN TRANSACTION;")
		JobAppoint.vacate(save, club_id, start, "review")
		JobNews.write(JobNews.REVIEW, start, club_id, manager_id, "", "review")
		PLDatabase.transaction("COMMIT;")
		moved += 1
	return moved


static func expire_contracts(save: LeagueSave, start: String) -> int:
	var expired := 0
	for row in PLDatabase.rows(
			"SELECT * FROM manager_contract WHERE status = 'active' AND expires_on <> '' "
			+ "AND expires_on <= ? ORDER BY manager_id;", [start]):
		var manager_id := str(row.get("manager_id", ""))
		var club_id := str(row.get("club_id", ""))
		var seat := JobSeat.row(club_id)
		var seated := str(seat.get("manager_id", "")) == manager_id
		var caretaking := str(seat.get("caretaker_id", "")) == manager_id
		if not seated and not caretaking:
			continue
		PLDatabase.transaction("BEGIN TRANSACTION;")
		if seated:
			JobAppoint.vacate(save, club_id, start, "expire")
		else:
			JobAppoint.release_caretaker(club_id, manager_id, start)
			JobAppoint.ensure_caretaker(save, club_id, start)
		JobPeople.set_status(manager_id, "unemployed", start)
		JobNews.write(JobNews.EXPIRE, start, club_id, manager_id, "", "expire")
		PLDatabase.transaction("COMMIT;")
		expired += 1
	return expired


static func retire_age(save: LeagueSave, start: String) -> int:
	var retired := 0
	for row in JobPeople.all_managers():
		var status := str(row.get("status", ""))
		if status == "retired":
			continue
		var age := JobPeople.age_on(str(row.get("date_of_birth", "")), start)
		if age < 58:
			continue
		var chance := _chance(age)
		var manager_id := str(row.get("manager_id", ""))
		if JobIds.unit("jobs|%s|%s|retire" % [start, manager_id], 72) >= chance:
			continue
		var club_id := JobSeat.club_of(manager_id)
		var seat := JobSeat.row(club_id)
		if str(seat.get("state", "")) == JobSeat.SEATED \
				and str(seat.get("manager_id", "")) == manager_id:
			PLDatabase.transaction("BEGIN TRANSACTION;")
			JobAppoint.vacate(save, club_id, start, "retire")
			PLDatabase.transaction("COMMIT;")
		elif str(seat.get("state", "")) == JobSeat.VACANT \
				and str(seat.get("caretaker_id", "")) == manager_id:
			PLDatabase.transaction("BEGIN TRANSACTION;")
			JobAppoint.release_caretaker(club_id, manager_id, start)
			JobAppoint.ensure_caretaker(save, club_id, start)
			PLDatabase.transaction("COMMIT;")
		JobPeople.close_spell(manager_id, club_id, start, "retire")
		JobPeople.end_contracts(manager_id, start)
		JobPeople.set_status(manager_id, "retired", start)
		JobNews.write(JobNews.RETIRE, start, club_id, manager_id, "", "retire")
		retired += 1
	return retired


static func _chance(age: int) -> float:
	if age >= 70:
		return 1.0
	if age >= 65:
		return minf(0.32 + float(age - 65) * 0.15, 1.0)
	return minf(0.02 + float(age - 58) * 0.012, 0.14)


static func _final_position(club_id: String) -> int:
	var row := PLDatabase.row(
		"SELECT position FROM season_archive WHERE club_id = ? "
		+ "ORDER BY season_index DESC LIMIT 1;", [club_id])
	return int(row.get("position", 0))
