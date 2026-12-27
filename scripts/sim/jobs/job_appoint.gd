class_name JobAppoint
extends RefCounted


static func sack(save: LeagueSave, club_id: String, date: String, reason: String = "sack",
		god: bool = false) -> Dictionary:
	if save == null or not save.ensure_open() or club_id == "":
		return {"ok": false, "reason": "no_club"}
	var seat := JobSeat.row(club_id)
	if str(seat.get("state", "")) != JobSeat.SEATED:
		return {"ok": false, "reason": "no_manager"}
	var manager_id := str(seat.get("manager_id", ""))
	var severance := severance_of(manager_id, date)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if severance > 0 and not god:
		MarketFinance.post(club_id, date, MarketFinance.KIND_MANAGEMENT, -severance,
			"severance", "", "")
	vacate(save, club_id, date, reason)
	JobNews.write(JobNews.SACK, date, club_id, manager_id, "", reason)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return {"ok": true, "state": "vacant", "reason": reason, "club": club_id,
		"manager": manager_id, "severance": severance}


static func vacate(save: LeagueSave, club_id: String, date: String,
		reason: String) -> String:
	var seat := JobSeat.row(club_id)
	if seat.is_empty() or str(seat.get("state", "")) == JobSeat.VACANT:
		return str(seat.get("caretaker_id", ""))
	var old := str(seat.get("manager_id", ""))
	if old != "":
		JobPeople.close_spell(old, club_id, date, reason)
		JobPeople.end_contracts(old, date)
		JobPeople.set_status(old, "unemployed", date)
	var caretaker := mint_caretaker(save, club_id, date)
	JobSeat.set_vacant(club_id, caretaker, date)
	JobSeat.begin_search(club_id, date)
	JobSearch.refresh_shortlist(club_id, date)
	var episode := JobEpisode.ensure("vacancy", club_id, caretaker, date, "searching",
		reason, {"club": club_id, "reason": reason})
	JobEpisode.append(episode, "%s  VACANCY · %s" % [date, reason])
	JobEpisode.append(episode, "%s  CARETAKER · %s" % [
		date, str(JobPeople.manager(caretaker).get("name", ""))])
	return caretaker


static func appoint(save: LeagueSave, club_id: String, manager_id: String, date: String,
		opts: Dictionary = {}) -> Dictionary:
	if save == null or not save.ensure_open() or club_id == "" or manager_id == "":
		return {"ok": false, "reason": "terms_incomplete"}
	var god := bool(opts.get("god", false))
	var role := str(opts.get("role", "permanent"))
	var seat := JobSeat.row(club_id)
	var manager := JobPeople.manager(manager_id)
	if seat.is_empty() or manager.is_empty():
		return {"ok": false, "reason": "no_seat"}
	if str(manager.get("status", "")) == "retired":
		return {"ok": false, "reason": "retired"}
	if blocked(club_id, manager_id):
		return {"ok": false, "reason": "blocked"}
	if int(manager.get("generated", 0)) == 1 \
			and JobMint.clashes(str(manager.get("name", "")),
				JobMint.player_names(club_id)):
		return {"ok": false, "reason": "name_clash", "club": club_id,
			"manager": manager_id}
	if str(seat.get("manager_id", "")) == manager_id:
		return {"ok": true, "state": "seated", "reason": "already", "club": club_id,
			"manager": manager_id}
	if str(seat.get("state", "")) == JobSeat.VACANT \
			and str(seat.get("caretaker_id", "")) == manager_id:
		return promote_caretaker(save, club_id, date)
	var old_club := JobSeat.club_of(manager_id)
	var compensation := 0
	if old_club != "" and old_club != club_id:
		if not god:
			compensation = compensation_of(manager_id, date)
			if compensation > 0 and (MarketFinance.in_arrears(club_id)
					or not MarketFinance.can_afford(club_id, compensation)):
				return {"ok": false, "reason": "cannot_afford", "club": club_id,
					"manager": manager_id, "compensation": compensation}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if old_club != "" and old_club != club_id:
		if str(JobSeat.row(old_club).get("state", "")) == JobSeat.SEATED:
			vacate(save, old_club, date, "poached")
		else:
			release_caretaker(old_club, manager_id, date)
			ensure_caretaker(save, old_club, date)
		if compensation > 0 and not god:
			MarketFinance.post(club_id, date, MarketFinance.KIND_MANAGEMENT, -compensation,
				old_club, "", "")
			MarketFinance.post(old_club, date, MarketFinance.KIND_MANAGEMENT, compensation,
				club_id, "", "")
	if str(seat.get("state", "")) == JobSeat.VACANT:
		release_caretaker(club_id, str(seat.get("caretaker_id", "")), date, manager_id)
	JobPeople.insert(_employed(manager, role, date))
	JobPeople.add_contract(manager_id, club_id, role, wage_of(manager_id), date,
		FixtureCalendar.add_years(date, 2 + JobIds.mix(manager_id + date, 41) % 3))
	JobPeople.open_spell(manager_id, club_id, role, date)
	JobPeople.ensure_career(manager_id, date)
	_apply_shape(club_id, manager)
	JobSeat.set_seated(club_id, manager_id, date)
	JobSeat.close_search(club_id)
	var episode := JobEpisode.ensure("vacancy", club_id, manager_id, date, "appointed",
		"appointed", {"club": club_id, "manager": manager_id, "role": role})
	JobEpisode.append(episode, "%s  APPOINTED · %s" % [
		date, str(manager.get("name", ""))])
	JobNews.write(JobNews.POACH if old_club != "" and old_club != club_id else JobNews.APPOINT,
		date, club_id, manager_id, old_club, role)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return {"ok": true, "state": "seated", "reason": "appointed", "club": club_id,
		"manager": manager_id, "role": role, "compensation": compensation}


static func promote_caretaker(save: LeagueSave, club_id: String, date: String) -> Dictionary:
	var seat := JobSeat.row(club_id)
	var caretaker := str(seat.get("caretaker_id", ""))
	if caretaker == "":
		return {"ok": false, "reason": "no_caretaker"}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	JobPeople.set_status(caretaker, "employed", date)
	PLDatabase.execute(
		"UPDATE manager_contract SET role = 'permanent' "
		+ "WHERE manager_id = ? AND status = 'active';", [caretaker])
	PLDatabase.execute(
		"UPDATE manager_spell SET role = 'permanent' "
		+ "WHERE manager_id = ? AND club_id = ? AND ended_on = '';", [caretaker, club_id])
	JobSeat.set_seated(club_id, caretaker, date)
	JobSeat.close_search(club_id)
	var episode := JobEpisode.ensure("vacancy", club_id, caretaker, date, "appointed",
		"promoted", {"club": club_id, "manager": caretaker, "role": "permanent"})
	JobEpisode.append(episode, "%s  PROMOTED · %s" % [
		date, str(JobPeople.manager(caretaker).get("name", ""))])
	JobNews.write(JobNews.PROMOTE, date, club_id, caretaker)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return {"ok": true, "state": "seated", "reason": "promoted", "club": club_id,
		"manager": caretaker}


static func block(club_id: String, manager_id: String, date: String,
		on: bool = true) -> Dictionary:
	if club_id == "" or manager_id == "":
		return {"ok": false, "reason": "terms_incomplete"}
	if on:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO job_block (club_id, manager_id, date) VALUES (?, ?, ?);",
			[club_id, manager_id, date])
		JobNews.write(JobNews.BLOCK, date, club_id, manager_id)
	else:
		PLDatabase.execute(
			"DELETE FROM job_block WHERE club_id = ? AND manager_id = ?;",
			[club_id, manager_id])
		JobNews.write(JobNews.UNBLOCK, date, club_id, manager_id)
	var episode := JobEpisode.ensure("vacancy", club_id, manager_id, date,
		"blocked" if on else "searching", "block" if on else "unblocked")
	JobEpisode.append(episode, "%s  %s · %s" % [date,
		"BLOCKED" if on else "UNBLOCKED", str(JobPeople.manager(manager_id).get("name", ""))])
	return {"ok": true, "state": "blocked" if on else "open", "reason": "block",
		"club": club_id, "manager": manager_id}


static func blocked(club_id: String, manager_id: String) -> bool:
	return not PLDatabase.row(
		"SELECT club_id FROM job_block WHERE club_id = ? AND manager_id = ?;",
		[club_id, manager_id]).is_empty()


static func mint_caretaker(save: LeagueSave, club_id: String, date: String) -> String:
	var country := PLRepository.shared().club_country(club_id)
	var key := "%s|caretaker" % club_id
	var persona := JobMint.persona(key)
	var manager_id := JobIds.manager_id()
	var reputation := maxi(int(MarketFinance.reputation(club_id)) - 12, 25)
	JobPeople.insert({
		"manager_id": manager_id, "name": JobMint.name_for(country, key,
			JobMint.player_names(club_id)),
		"association": country,
		"date_of_birth": JobMint.dob(date, key, 42, 60),
		"reputation": reputation, "status": "caretaker",
		"reactive": persona["reactive"], "stubborn": persona["stubborn"],
		"risk": persona["risk"], "patience": persona["patience"],
		"sub_style": persona["sub_style"], "levers": persona["levers"],
		"mentality": persona["mentality"], "formation": persona["formation"],
		"preferred_formation": persona["formation"], "second_formation": "",
		"formation_source": "generated", "trait": persona["trait"],
		"generated": 1, "updated_on": date,
	})
	JobPeople.add_contract(manager_id, club_id, "caretaker", maxi(JobMint.wage(reputation) / 2, 400),
		date, FixtureCalendar.add_days(date, 180))
	JobPeople.open_spell(manager_id, club_id, "caretaker", date)
	JobPeople.ensure_career(manager_id, date)
	return manager_id


static func release_caretaker(club_id: String, caretaker_id: String, date: String,
		keep: String = "") -> void:
	if caretaker_id == "" or caretaker_id == keep:
		return
	JobPeople.close_spell(caretaker_id, club_id, date, "replaced")
	JobPeople.end_contracts(caretaker_id, date)
	JobPeople.set_status(caretaker_id, "unemployed", date)
	JobSeat.clear_caretaker(club_id)


static func ensure_caretaker(save: LeagueSave, club_id: String, date: String) -> String:
	var seat := JobSeat.row(club_id)
	if str(seat.get("state", "")) != JobSeat.VACANT \
			or str(seat.get("caretaker_id", "")) != "":
		return str(seat.get("caretaker_id", ""))
	var caretaker := mint_caretaker(save, club_id, date)
	JobSeat.set_vacant(club_id, caretaker, date)
	JobSeat.begin_search(club_id, date)
	JobSearch.refresh_shortlist(club_id, date)
	return caretaker


static func severance_of(manager_id: String, date: String) -> int:
	var contracts := JobPeople.active_contracts(manager_id)
	if contracts.is_empty():
		return 0
	var row: Dictionary = contracts[0]
	return int(row.get("wage", 0)) * weeks_left(str(row.get("expires_on", "")), date)


static func compensation_of(manager_id: String, date: String) -> int:
	return int(round(float(severance_of(manager_id, date)) * 0.8))


static func weeks_left(expires: String, date: String) -> int:
	if expires.length() < 10 or date.length() < 10:
		return 0
	var from := Time.get_unix_time_from_datetime_string(date.substr(0, 10) + "T00:00:00")
	var to := Time.get_unix_time_from_datetime_string(expires.substr(0, 10) + "T00:00:00")
	if from <= 0.0 or to <= 0.0:
		return 0
	return maxi(int((to - from) / 604800.0), 0)


static func wage_of(manager_id: String) -> int:
	var contracts := JobPeople.active_contracts(manager_id)
	if contracts.is_empty():
		return 500
	return int(contracts[0].get("wage", 500))


static func _employed(manager: Dictionary, _role: String, date: String) -> Dictionary:
	var out := manager.duplicate(true)
	out["status"] = "employed"
	out["levers"] = JobPeople.levers(manager)
	out["updated_on"] = date
	return out


static func _apply_shape(club_id: String, manager: Dictionary) -> void:
	var preferred := str(manager.get("preferred_formation", ""))
	if preferred == "":
		preferred = str(manager.get("formation", ""))
	PLDatabase.execute(
		"UPDATE club SET preferred_formation = ?, second_formation = ?, "
		+ "formation_source = ? WHERE id = ?;",
		[preferred, str(manager.get("second_formation", "")),
		 str(manager.get("formation_source", "")), club_id])
