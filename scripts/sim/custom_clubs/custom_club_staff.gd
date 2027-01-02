class_name CustomClubStaff
extends RefCounted


const PERSONA_TEXT := ["mentality", "trait", "press_trigger", "marking"]


static func persona(club: Dictionary) -> Dictionary:
	var manager: Dictionary = club["manager"]
	var out := {"levers": (manager.get("levers", []) as Array).duplicate(),
		"formation": str((club["tactics"] as Dictionary)["formation"])}
	for key in CustomClubSchema.PERSONALITY_KEYS:
		out[key] = float(manager[key])
	for key in PERSONA_TEXT:
		if manager.has(key):
			out[key] = str(manager[key])
	return out


static func seat(save: LeagueSave, item: Dictionary) -> String:
	var slot := str(item["slot_id"])
	var club: Dictionary = item["club"]
	var grades := CustomClubStature.academy(club)
	PLDatabase.execute("INSERT OR REPLACE INTO club_academy (club_id, facilities, coaching, "
		+ "mentoring) VALUES (?, ?, ?, ?);",
		[slot, grades["facilities"], grades["coaching"], grades["mentoring"]])
	var manager: Dictionary = club["manager"]
	var tactics: Dictionary = club["tactics"]
	var start := JobBootstrap.start_date(save, str(item["competition_id"]))
	var reputation := int((item["finances"] as Dictionary)["reputation"])
	var manager_id := JobIds.manager_id()
	var row := persona(club)
	row.merge({"manager_id": manager_id, "name": str(manager["name"]),
		"association": MarketNationalities.display(str(manager["nation"])),
		"date_of_birth": str(manager["date_of_birth"]), "reputation": reputation,
		"status": "employed", "preferred_formation": str(tactics["formation"]),
		"second_formation": str(tactics.get("second_formation", "")),
		"formation_source": ManagerData.CUSTOM_SOURCE, "generated": 0, "updated_on": start}, true)
	JobPeople.insert(row)
	JobSeat.insert_seat(slot, manager_id, start, JobBootstrap.board_patience(slot))
	JobPeople.add_contract(manager_id, slot, "permanent", maxi(JobMint.wage(reputation), 500),
		start, FixtureCalendar.add_years(start, 3))
	JobPeople.open_spell(manager_id, slot, "permanent", start)
	JobPeople.ensure_career(manager_id, start)
	return manager_id


static func settle(save: LeagueSave, plan: Array) -> bool:
	if plan.is_empty():
		return true
	if save == null or not save.ensure_open():
		return false
	var squads := _squads(plan)
	var facts := _contract_facts(plan)
	var slots: Array = []
	for item in plan:
		slots.append(str(item["slot_id"]))
	var clubs := {}
	for row in PLDatabase.select_in("SELECT id, competition_id, country FROM club WHERE",
			"id", slots):
		clubs[str(row["id"])] = row
	var seed := int(str(save.meta.get("seed", "0")))
	var ok := true
	var binds: Array = []
	for item in plan:
		var slot := str(item["slot_id"])
		var money: Dictionary = item["finances"]
		ok = MarketFinanceFlows.restate(slot, money) and ok
		var wages := MarketWages.allocate(squads.get(slot, []), int(money["wage_budget"]))
		var club: Dictionary = clubs.get(slot, {})
		for id in wages:
			var pid := str(id)
			var held: Dictionary = facts.get(pid, {})
			var clause := 0
			if not held.is_empty():
				var ovr := int(held.get("ovr", 0))
				var player := {"id": pid,
					"pos": str(held.get("pos", held.get("role", ""))),
					"role": str(held.get("role", "")), "ovr": ovr,
					"age": int(held.get("age", 0))}
				var potential := MarketClauses.resolve_potential(ovr,
					int(held.get("dev_potential", 0)), held.get("extras", null))
				clause = MarketClauses.price(player, club, str(held.get("start_date", "")),
					str(held.get("end_date", "")), seed, potential)
			binds.append([int(wages[id]), clause, pid])
	MarketClauses.arm_marker(save)
	ok = PLDatabase.update_many("UPDATE player_contract SET wage = ?, release_clause = ? "
		+ "WHERE player_id = ? AND status = 'active';", binds) and ok
	MarketFinance.invalidate()
	return ok


static func _contract_facts(plan: Array) -> Dictionary:
	var slots: Array = []
	for item in plan:
		slots.append(str(item["slot_id"]))
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT c.player_id, c.club_id, c.start_date, c.end_date, p.pos, p.role, p.ovr, "
			+ "p.age, p.extras, COALESCE(d.potential, 0) AS dev_potential "
			+ "FROM player_contract c JOIN player p ON p.id = c.player_id "
			+ "LEFT JOIN player_development d ON d.player_id = p.id "
			+ "WHERE c.status = 'active' AND", "c.club_id", slots):
		out[str(row["player_id"])] = row
	return out


static func _squads(plan: Array) -> Dictionary:
	var slots: Array = []
	for item in plan:
		slots.append(str(item["slot_id"]))
	var out := {}
	for row in PLDatabase.select_in("SELECT id, ovr, club_id FROM player WHERE", "club_id",
			slots, PlayerRoster.senior() + " ORDER BY id"):
		var slot := str(row["club_id"])
		if not out.has(slot):
			out[slot] = []
		(out[slot] as Array).append(row)
	return out


static func seated(slot: String) -> String:
	return str(PLDatabase.row("SELECT manager_id FROM club_seat WHERE club_id = ?;",
		[slot]).get("manager_id", ""))


static func ties(slot: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT manager_id FROM manager_contract WHERE club_id = ? "
			+ "UNION ALL SELECT manager_id FROM manager_spell WHERE club_id = ?;", [slot, slot]):
		out.append([slot, str(row["manager_id"])])
	return out
