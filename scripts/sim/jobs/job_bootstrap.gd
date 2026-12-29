class_name JobBootstrap
extends RefCounted


static func ensure(save: LeagueSave) -> Dictionary:
	if save == null or not save.ensure_open():
		return {"ok": false, "reason": "no_save"}
	if not JobPeople.available() or not JobSeat.available():
		return {"ok": false, "reason": "no_tables"}
	var clubs := active_clubs(save)
	if clubs.is_empty():
		return {"ok": true, "seats": 0, "pool": 0}
	var known := {}
	for row in PLDatabase.rows("SELECT club_id FROM club_seat;"):
		known[str(row.get("club_id", ""))] = true
	var seats := 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for club in clubs:
		var club_id := str(club.get("id", ""))
		if known.has(club_id):
			continue
		seed_club(save, club)
		seats += 1
	var pool := top_up(save, clubs)
	var repaired := repair_names(save, clubs)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return {"ok": true, "seats": seats, "pool": pool, "clubs": clubs.size(),
		"repaired": repaired}


static func active_clubs(save: LeagueSave) -> Array:
	var out: Array = []
	var full := save.full_actives()
	for row in PLDatabase.rows(
			"SELECT * FROM club WHERE stub = 0 ORDER BY id;"):
		if full.has(str(row.get("competition_id", ""))):
			out.append(row)
	return out


static func seed_club(save: LeagueSave, club: Dictionary) -> void:
	var club_id := str(club.get("id", ""))
	var competition_id := str(club.get("competition_id", ""))
	var start := start_date(save, competition_id)
	var prof := ManagerData.profile(club_id)
	var name := JobMint.name_for_club(club)
	var shipped := str(club.get("manager", ""))
	var generated := 1 if shipped == "" or shipped == "The Manager" else 0
	var manager_id := JobIds.manager_id()
	var reputation := MarketFinance.reputation(club_id)
	if reputation <= 0:
		reputation = JobMint.reputation(club_id)
	JobPeople.insert({
		"manager_id": manager_id, "name": name,
		"association": str(club.get("country", "")),
		"date_of_birth": JobMint.dob(start, club_id, 40, 57),
		"reputation": reputation, "status": "employed",
		"reactive": prof.get("reactive", 0.5), "stubborn": prof.get("stubborn", 0.5),
		"risk": prof.get("risk", 0.5), "patience": prof.get("patience", 0.52),
		"sub_style": prof.get("sub_style", 0.5),
		"levers": prof.get("levers", ManagerData.DEFAULT["levers"]),
		"mentality": prof.get("mentality", "balanced"),
		"formation": prof.get("formation", "4-2-3-1"),
		"preferred_formation": prof.get("preferred_formation", ""),
		"second_formation": prof.get("second_formation", ""),
		"formation_source": prof.get("formation_source", ""),
		"trait": prof.get("trait", ""), "generated": generated, "updated_on": start,
	})
	JobSeat.insert_seat(club_id, manager_id, start, board_patience(club_id))
	var wage := maxi(JobMint.wage(reputation), 500)
	var years := 2 + JobIds.mix(club_id + "|years", 32) % 3
	JobPeople.add_contract(manager_id, club_id, "permanent", wage, start,
		FixtureCalendar.add_years(start, years))
	JobPeople.open_spell(manager_id, club_id, "permanent", start)
	JobPeople.ensure_career(manager_id, start)


static func top_up(save: LeagueSave, clubs: Array) -> int:
	var target := maxi(4, int(round(float(clubs.size()) * 0.17)))
	var missing := target - JobPeople.count_unemployed()
	if missing <= 0:
		return 0
	var made := 0
	for i in range(missing):
		var club: Dictionary = clubs[(i * 37) % clubs.size()]
		var country := str(club.get("country", ""))
		var key := "pool|%d|%s" % [i, country]
		var persona := JobMint.persona(key)
		var manager_id := JobIds.manager_id()
		JobPeople.insert({
			"manager_id": manager_id, "name": JobMint.name_for(country, key),
			"association": country,
			"date_of_birth": JobMint.dob(start_date(save,
				str(club.get("competition_id", ""))), key, 40, 62),
			"reputation": JobMint.reputation(key, 30, 88), "status": "unemployed",
			"reactive": persona["reactive"], "stubborn": persona["stubborn"],
			"risk": persona["risk"], "patience": persona["patience"],
			"sub_style": persona["sub_style"], "levers": persona["levers"],
			"mentality": persona["mentality"], "formation": persona["formation"],
			"preferred_formation": persona["formation"],
			"second_formation": "", "formation_source": "generated",
			"trait": persona["trait"], "generated": 1, "updated_on": "",
		})
		JobPeople.ensure_career(manager_id, "")
		made += 1
	return made


static func repair_names(save: LeagueSave, clubs: Array) -> int:
	if save == null:
		return 0
	var repaired := 0
	for raw in clubs:
		var club: Dictionary = raw
		var club_id := str(club.get("id", ""))
		var manager_id := JobSeat.current_id(club_id)
		if manager_id == "":
			continue
		var manager := JobPeople.manager(manager_id)
		if manager.is_empty() or int(manager.get("generated", 0)) != 1:
			continue
		var taken := JobMint.player_names(club_id)
		if not JobMint.clashes(str(manager.get("name", "")), taken):
			continue
		var name := JobMint.name_for(str(club.get("country", "")),
			"%s|repair" % club_id, taken)
		if JobPeople.update(manager_id, {"name": name}):
			repaired += 1
	return repaired


static func board_patience(club_id: String) -> float:
	return 0.35 + 0.40 * JobIds.unit(club_id + "|board", 33)


static func start_date(save: LeagueSave, competition_id: String) -> String:
	if save == null:
		return ""
	var start := str(save.rules_for(competition_id).get("season_start", ""))
	if start != "":
		return start
	if not save.actives.is_empty():
		start = str(save.rules_for(str(save.actives[0])).get("season_start", ""))
	return start if start != "" else save.current_date()
