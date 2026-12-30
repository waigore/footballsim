class_name SimulationDetailClubBootstrap
extends RefCounted


static func bootstrap_leagues(save: LeagueSave, competition_ids: Array,
		start: String, index: int) -> Dictionary:
	if save == null or not save.ensure_open() or competition_ids.is_empty():
		return {"clubs": 0, "competitions": 0}
	var clubs := _clubs_of(competition_ids)
	if clubs.is_empty():
		return {"clubs": 0, "competitions": competition_ids.size()}
	return bootstrap_clubs(save, clubs, competition_ids, start, index)


static func bootstrap_clubs(save: LeagueSave, clubs: Array, competition_ids: Array,
		start: String, index: int) -> Dictionary:
	if save == null or not save.ensure_open() or clubs.is_empty():
		return {"clubs": 0, "competitions": 0}
	var comps: Array = []
	for raw in competition_ids:
		var cid := str(raw)
		if cid != "" and not comps.has(cid):
			comps.append(cid)
	for club in clubs:
		_finance(save, club, index)
	DevelopmentBootstrap.ensure(save)
	_resync_development(save, comps)
	JobBootstrap.ensure(save)
	MarketAustralia.comply(comps, start)
	for club in clubs:
		_declare_and_lineup(club, start, index)
	SquadListBootstrap.bootstrap(save)
	_invalidate(save)
	return {"clubs": clubs.size(), "competitions": comps.size()}


static func bootstrap_promoted(save: LeagueSave, before: Dictionary, start: String,
		index: int) -> Array:
	var promoted: Array = []
	if save == null or before.is_empty() or not save.ensure_open():
		return promoted
	var ids: Array = []
	for raw in before.keys():
		ids.append(str(raw))
	var clubs: Array = []
	var comps: Array = []
	for row in PLDatabase.select_in("SELECT * FROM club WHERE stub = 0 AND", "id", ids,
			" ORDER BY id;"):
		var club: Dictionary = row
		var club_id := str(club.get("id", ""))
		var old_comp := str(before.get(club_id, ""))
		var new_comp := str(club.get("competition_id", ""))
		if new_comp == "" or new_comp == old_comp:
			continue
		if not save.is_fast(old_comp) or not save.is_full(new_comp):
			continue
		promoted.append(club_id)
		clubs.append(club)
		if not comps.has(new_comp):
			comps.append(new_comp)
	if not clubs.is_empty():
		bootstrap_clubs(save, clubs, comps, start, index)
	return promoted


static func _clubs_of(competition_ids: Array) -> Array:
	var marks := ConstraintCommon.marks(competition_ids.size())
	var binds: Array = []
	for cid in competition_ids:
		binds.append(str(cid))
	return PLDatabase.rows(
		"SELECT * FROM club WHERE stub = 0 AND competition_id IN (" + marks
		+ ") ORDER BY id;", binds)


static func _finance(save: LeagueSave, club: Dictionary, index: int) -> void:
	var club_id := str(club.get("id", ""))
	var competition_id := str(club.get("competition_id", ""))
	if club_id == "" or competition_id == "":
		return
	MarketFinance.ensure_club(save, club, index)
	var budget := MarketFinance.wage_budget(club_id)
	if budget > 0 and MarketFinance.annual_wages(club_id) > budget:
		_fit_wages(club_id, competition_id, budget)


static func _fit_wages(club_id: String, competition_id: String, budget: int) -> void:
	var squad: Array = []
	for row in PLDatabase.rows(
			"SELECT id, ovr FROM player WHERE club_id = ?" + PlayerRoster.senior()
			+ " ORDER BY id;", [club_id]):
		squad.append(row)
	if squad.is_empty():
		return
	var wages: Dictionary = MarketSalaryCap.fit(competition_id,
		MarketWages.allocate(squad, budget))
	var binds: Array = []
	for raw in squad:
		var player_id := str((raw as Dictionary).get("id", ""))
		var wage := int(wages.get(player_id, 0))
		if player_id != "" and wage > 0:
			binds.append([wage, player_id])
	if binds.is_empty():
		return
	PLDatabase.update_many(
		"UPDATE player_contract SET wage = ? WHERE player_id = ? AND status = 'active';",
		binds)


static func _resync_development(save: LeagueSave, competition_ids: Array) -> int:
	if save == null or competition_ids.is_empty():
		return 0
	var marks := ConstraintCommon.marks(competition_ids.size())
	var binds: Array = []
	for cid in competition_ids:
		binds.append(str(cid))
	var month_key := str(save.current_date()).substr(0, 7)
	var rows: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.subs, d.sub_exact, d.sub_ceiling FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id "
			+ "JOIN club c ON c.id = p.club_id WHERE c.competition_id IN (" + marks + ");",
			binds):
		var line: Dictionary = row
		var subs := _json(line.get("subs"))
		if subs.is_empty():
			continue
		var held := _json(line.get("sub_ceiling"))
		var exact := {}
		var ceiling := {}
		for key in subs.keys():
			var key_name := str(key)
			var value := float(subs[key])
			exact[key_name] = value
			ceiling[key_name] = maxf(float(held.get(key_name, value)), value)
		rows.append([JSON.stringify(exact), JSON.stringify(ceiling), month_key,
			str(line.get("id", ""))])
	if rows.is_empty():
		return 0
	PLDatabase.update_many(
		"UPDATE player_development SET sub_exact = ?, sub_ceiling = ?, last_tick_month = ? "
		+ "WHERE player_id = ?;", rows)
	return rows.size()


static func _declare_and_lineup(club: Dictionary, start: String,
		index: int) -> void:
	var club_id := str(club.get("id", ""))
	var competition_id := str(club.get("competition_id", ""))
	if club_id == "" or competition_id == "":
		return
	var declared := MarketRegistrationBoot.declare(club_id, competition_id, index)
	if bool(declared.get("ok", false)) and start != "":
		MarketLists.submit(club_id, competition_id, start)
	LineupSelection.apply(club_id, competition_id)


static func _invalidate(save: LeagueSave) -> void:
	if save != null:
		LeagueSeasonSim.fast_cache_invalidate(save.path)
	MarketTick.invalidate()
	MarketShortlist.reset()
	PLRepository.shared().invalidate()


static func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}
