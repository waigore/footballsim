class_name FastSquadReplenish
extends RefCounted


const MIN_SENIOR := 18
const MIN_GK := 2
const DEFAULT_MEDIAN := 60
const DEF_ROLES := ["RB", "RCB", "LCB", "LB"]
const MID_ROLES := ["RDM", "LDM", "CAM"]
const FWD_ROLES := ["RW", "LW", "ST"]
const BUCKETS := ["DEF", "MID", "FWD"]
const GK_NUMBERS := [1, 13, 23, 33, 43, 53, 63, 73, 83, 93]
const CONTRACT_COLUMNS := ["player_id", "club_id", "season_index", "start_date", "end_date",
	"wage", "signing_bonus", "agent_fee", "release_clause", "option_years", "status",
	"deal_id", "declined"]


static func apply(save: LeagueSave, season_index: int, date: String,
		competitions: Array = []) -> Dictionary:
	var out := {"ok": false, "reason": "", "clubs": 0, "players": 0, "by_club": {}}
	if save == null or not save.ensure_open():
		out["reason"] = "no_save"
		return out
	var fast := _fast_competitions(save, competitions)
	if fast.is_empty():
		out["ok"] = true
		return out
	var start := date if date != "" else save.current_date()
	var plan := _build_plan(save, fast, season_index, start)
	var player_rows: Array = plan["players"]
	if player_rows.is_empty():
		out["ok"] = true
		return out
	if not _write_plan(plan):
		out["reason"] = "write_failed"
		return out
	MarketFinance.invalidate()
	PLRepository.shared().invalidate()
	SeasonFastCache.invalidate(save.path)
	out["ok"] = true
	out["clubs"] = (plan["by_club"] as Dictionary).size()
	out["players"] = player_rows.size()
	out["by_club"] = plan["by_club"]
	return out


static func _build_plan(save: LeagueSave, fast: Array, season_index: int,
		start: String) -> Dictionary:
	var clubs := _clubs(fast)
	var out := {"players": [], "contracts": [], "by_club": {}}
	if clubs.is_empty():
		return out
	var club_ids: Array = []
	for raw in clubs: club_ids.append(str((raw as Dictionary).get("id", "")))
	var season_key := "R%d-" % season_index
	var state := _rosters(_player_rows(club_ids, season_key), clubs)
	var medians := _medians(clubs, state)
	var seed := int(str(save.meta.get("seed", "0")))
	var player_rows: Array = out["players"]
	var contract_rows: Array = out["contracts"]
	var by_club: Dictionary = out["by_club"]
	for raw in clubs:
		var club: Dictionary = raw
		var made := _plan_club(club, state, medians, seed, season_index, start, season_key,
			player_rows, contract_rows)
		if made > 0:
			by_club[str(club.get("id", ""))] = made
	return out


static func _write_plan(plan: Dictionary) -> bool:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var wrote_players := PLDatabase.insert_many("player", YouthIntake.PLAYER_COLUMNS,
		plan["players"] as Array)
	var wrote_contracts := wrote_players and PLDatabase.insert_many("player_contract",
		CONTRACT_COLUMNS, plan["contracts"] as Array)
	if not wrote_players or not wrote_contracts:
		PLDatabase.transaction("ROLLBACK;")
		return false
	PLDatabase.transaction("COMMIT;")
	return true


static func _fast_competitions(save: LeagueSave, competitions: Array) -> Array:
	var out: Array = []
	var seen := {}
	var source: Array = competitions if not competitions.is_empty() \
		else save.fast_competition_ids()
	for raw in source:
		var cid := str(raw)
		if seen.has(cid):
			continue
		seen[cid] = true
		if save.is_fast(cid):
			out.append(cid)
	return out


static func _clubs(fast: Array) -> Array:
	var marks := ConstraintCommon.marks(fast.size())
	var binds: Array = []
	for cid in fast: binds.append(str(cid))
	if PLDatabase.table_exists("club_seat") and PLDatabase.table_exists("manager"):
		return PLDatabase.rows(
			"SELECT c.id, c.competition_id, c.name, c.country, c.capacity, c.stub, "
			+ "m.name AS manager_name, k.name AS caretaker_name FROM club c "
			+ "LEFT JOIN club_seat s ON s.club_id = c.id "
			+ "LEFT JOIN manager m ON m.manager_id = s.manager_id "
			+ "LEFT JOIN manager k ON k.manager_id = s.caretaker_id "
			+ "WHERE c.stub = 0 AND c.competition_id IN (" + marks + ") ORDER BY c.id;",
			binds)
	# gd-tools: no cover start
	return PLDatabase.rows(
		"SELECT id, competition_id, name, country, capacity, stub FROM club "
		+ "WHERE stub = 0 AND competition_id IN (" + marks + ") ORDER BY id;", binds)
	# gd-tools: no cover end


static func _player_rows(club_ids: Array, season_key: String) -> Array:
	var marks := ConstraintCommon.marks(club_ids.size())
	var binds: Array = club_ids.duplicate()
	binds.append(season_key + "%")
	var columns := "id, club_id, name, number, role, ovr, ord"
	if PlayerRoster.available(): columns += ", roster"
	return PLDatabase.rows(
		"SELECT " + columns + " FROM player WHERE club_id IN (" + marks + ") OR id LIKE ? "
		+ "ORDER BY club_id, id;", binds)


static func _rosters(players: Array, clubs: Array) -> Dictionary:
	var senior := {}
	var ovr_by := {}
	var gk := {}
	var buckets := {}
	var numbers := {}
	var names := {}
	var max_ord := {}
	var ids := {}
	for raw in players:
		var row: Dictionary = raw
		ids[str(row.get("id", ""))] = true
		var club_id := str(row.get("club_id", ""))
		if not names.has(club_id):
			names[club_id] = []
		var player_name := str(row.get("name", ""))
		if player_name != "":
			(names[club_id] as Array).append(player_name)
		if not numbers.has(club_id):
			numbers[club_id] = {}
		var number := int(row.get("number", 0))
		if number > 0:
			(numbers[club_id] as Dictionary)[number] = true
		max_ord[club_id] = maxi(int(max_ord.get(club_id, -1)), int(row.get("ord", -1)))
		if str(row.get("roster", "senior")) != "senior": continue
		if not senior.has(club_id):
			senior[club_id] = []
		(senior[club_id] as Array).append(row)
		if not ovr_by.has(club_id):
			ovr_by[club_id] = []
		(ovr_by[club_id] as Array).append(int(row.get("ovr", 0)))
		var role := str(row.get("role", ""))
		if role == "GK":
			gk[club_id] = int(gk.get(club_id, 0)) + 1
			continue
		var bucket := _bucket_of(role)
		if bucket == "":
			continue
		if not buckets.has(club_id):
			buckets[club_id] = {"DEF": 0, "MID": 0, "FWD": 0}
		(buckets[club_id] as Dictionary)[bucket] = int(
			(buckets[club_id] as Dictionary).get(bucket, 0)) + 1
	for raw in clubs:
		var club_id := str((raw as Dictionary).get("id", ""))
		if not senior.has(club_id):
			senior[club_id] = []
		if not ovr_by.has(club_id):
			ovr_by[club_id] = []
		if not gk.has(club_id):
			gk[club_id] = 0
		if not buckets.has(club_id):
			buckets[club_id] = {"DEF": 0, "MID": 0, "FWD": 0}
		if not numbers.has(club_id):
			numbers[club_id] = {}
		if not names.has(club_id):
			names[club_id] = []
		if not max_ord.has(club_id):
			max_ord[club_id] = -1
	return {"senior": senior, "ovr": ovr_by, "gk": gk, "buckets": buckets,
		"numbers": numbers, "names": names, "max_ord": max_ord, "ids": ids}


static func _medians(clubs: Array, state: Dictionary) -> Dictionary:
	var by_competition := {}
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club.get("competition_id", ""))
		if not by_competition.has(cid): by_competition[cid] = []
		var club_id := str(club.get("id", ""))
		(by_competition[cid] as Array).append_array(
			(state["ovr"] as Dictionary).get(club_id, []) as Array)
	var out := {}
	for cid in by_competition.keys():
		out[str(cid)] = _median(by_competition[cid] as Array)
	return out


static func _plan_club(club: Dictionary, state: Dictionary, medians: Dictionary, seed: int,
		season_index: int, start: String, season_key: String, player_rows: Array,
		contract_rows: Array) -> int:
	var club_id := str(club.get("id", ""))
	var senior: Array = (state["senior"] as Dictionary).get(club_id, [])
	var gk_need := maxi(0, MIN_GK - int((state["gk"] as Dictionary).get(club_id, 0)))
	var total_need := maxi(gk_need, MIN_SENIOR - senior.size())
	if total_need <= 0:
		return 0
	var cid := str(club.get("competition_id", ""))
	var median := int(medians.get(cid, DEFAULT_MEDIAN))
	var nationality := YouthIntake._nationality(club)
	var pools := YouthIntake.names()
	var pool: Dictionary = pools.get(nationality, pools.get("Default", {}))
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	if firsts.is_empty(): firsts = ["Alex"]
	if lasts.is_empty(): lasts = ["Novak"]
	var names: Array = ((state["names"] as Dictionary).get(club_id, []) as Array).duplicate()
	for key in ["manager_name", "caretaker_name"]:
		var manager_name := str(club.get(key, ""))
		if manager_name != "":
			names.append(manager_name)
	var low := clampi(median - 6, 40, 88)
	var ctx := {
		"club": club, "club_id": club_id, "cid": cid, "state": state,
		"counts": ((state["buckets"] as Dictionary).get(club_id,
			{"DEF": 0, "MID": 0, "FWD": 0}) as Dictionary).duplicate(),
		"numbers": (state["numbers"] as Dictionary).get(club_id, {}), "names": names,
		"ord": int((state["max_ord"] as Dictionary).get(club_id, -1)),
		"low": low, "high": maxi(low, clampi(median + 4, 42, 92)),
		"nationality": nationality, "firsts": firsts, "lasts": lasts,
		"gk_need": gk_need, "total_need": total_need,
	}
	var made := _mint_slots(ctx, seed, season_index, season_key, start, player_rows)
	if made.is_empty():
		return 0
	_append_contracts(ctx, senior, made, seed, season_index, start, contract_rows)
	return made.size()


static func _mint_slots(ctx: Dictionary, seed: int, season_index: int, season_key: String,
		start: String, player_rows: Array) -> Array:
	var state: Dictionary = ctx["state"]
	var used_ids: Dictionary = state["ids"]
	var club_id := str(ctx["club_id"])
	var made: Array = []
	var seq := 1
	for slot in range(int(ctx["total_need"])):
		var id := ""
		for _attempt in range(999):
			id = "%s%s-%02d" % [season_key, club_id, seq]
			seq += 1
			if not used_ids.has(id):
				break
		used_ids[id] = true
		var role := "GK"
		if slot >= int(ctx["gk_need"]):
			var bucket := _thinnest(ctx["counts"] as Dictionary)
			var roles: Array = _roles_of(bucket)
			role = str(roles[MarketSeed.mix(seed, id, slot * 3 + 2) % roles.size()])
			(ctx["counts"] as Dictionary)[bucket] = int(
				(ctx["counts"] as Dictionary).get(bucket, 0)) + 1
		var salt := season_index * 131 + slot
		var age := 18 + MarketSeed.mix(seed, id, salt) % 8
		var span := int(ctx["high"]) - int(ctx["low"]) + 1
		var target := int(ctx["low"]) + MarketSeed.mix(seed, id, salt + 1) % span
		var wobble := (MarketSeed.mix(seed, id, salt + 21) % 13) - 6
		var subs := FCRatings.synthesize(float(target), role, wobble)
		var faces := FCRatings.face_stats(subs)
		var keeper := FCRatings.keeper_stats(subs)
		var ovr := int(FCRatings.card(subs, role, 1)["ovr"])
		var height := 168 + MarketSeed.mix(seed, id, salt + 5) % 25
		if role == "GK": height = 182 + MarketSeed.mix(seed, id, salt + 5) % 17
		var number := _shirt_number(role == "GK", ctx["numbers"] as Dictionary)
		var player_name := _pick_name(ctx["firsts"] as Array, ctx["lasts"] as Array, seed,
			id, salt, ctx["names"] as Array)
		(ctx["names"] as Array).append(player_name)
		var dob := _dob(start, age, seed, id, salt)
		ctx["ord"] = int(ctx["ord"]) + 1
		player_rows.append([id, club_id, player_name, number, role, role, ovr,
			faces["pace"], faces["shooting"], faces["passing"], faces["dribbling"],
			faces["defending"], faces["physic"], height, keeper["div"], keeper["han"],
			keeper["kic"], keeper["ref"], keeper["spd"], "sub", int(ctx["ord"]), "", age,
			str(ctx["nationality"]), dob, JSON.stringify(subs),
			JSON.stringify({"potential": ovr}), 0, club_id, "senior"])
		made.append({"id": id, "ovr": ovr})
	return made


static func _append_contracts(ctx: Dictionary, senior: Array, made: Array, seed: int,
		season_index: int, start: String, contract_rows: Array) -> void:
	var club: Dictionary = ctx["club"]
	var club_id := str(ctx["club_id"])
	var cid := str(ctx["cid"])
	var squad: Array = []
	for raw in senior:
		var row: Dictionary = raw
		squad.append({"id": str(row.get("id", "")), "ovr": int(row.get("ovr", 0))})
	for entry in made:
		squad.append({"id": str((entry as Dictionary)["id"]),
			"ovr": int((entry as Dictionary)["ovr"])})
	var wages := MarketWages.allocate(squad, MarketWages.wage_budget(club))
	wages = MarketSalaryCap.fit(cid, wages)
	var option_share := MarketRules.number("contract", "option_share", 0.34)
	var clause_years := MarketRules.count("contract", "clause_years", 2)
	var step := maxi(MarketRules.count("wage", "round_to", 10), 1)
	for entry in made:
		var held: Dictionary = entry
		var id := str(held["id"])
		var wage := maxi(int(wages.get(id, 0)), step)
		var years := 2 + MarketSeed.mix(seed, id, 1) % 3
		var end := FixtureCalendar.add_days(FixtureCalendar.add_years(start, years), -1)
		var option := 1 if MarketSeed.unit(seed, id, 2) < option_share else 0
		contract_rows.append([id, club_id, season_index, start, end, wage, 0, 0,
			wage * 52 * clause_years, option, "active", "", 0])


static func _median(values: Array) -> int:
	if values.is_empty(): return DEFAULT_MEDIAN
	var sorted: Array = values.duplicate()
	sorted.sort()
	return int(sorted[sorted.size() / 2])


static func _thinnest(counts: Dictionary) -> String:
	var best: String = str(BUCKETS[0])
	var lowest := int(counts.get(best, 0))
	for bucket in BUCKETS:
		var count := int(counts.get(str(bucket), 0))
		if count < lowest:
			lowest = count
			best = str(bucket)
	return best


static func _roles_of(bucket: String) -> Array:
	if bucket == "DEF":
		return DEF_ROLES
	if bucket == "MID":
		return MID_ROLES
	return FWD_ROLES


static func _bucket_of(role: String) -> String:
	if DEF_ROLES.has(role):
		return "DEF"
	if MID_ROLES.has(role):
		return "MID"
	if FWD_ROLES.has(role):
		return "FWD"
	return ""


static func _shirt_number(goalkeeper: bool, used: Dictionary) -> int:
	if goalkeeper:
		for raw in GK_NUMBERS:
			var number := int(raw)
			if not used.has(number):
				used[number] = true
				return number
	for number in range(1, 100):
		if not used.has(number):
			used[number] = true
			return number
	# gd-tools: no cover start
	return 0
	# gd-tools: no cover end


static func _pick_name(firsts: Array, lasts: Array, seed: int, id: String, salt: int,
		taken: Array) -> String:
	var fallback := ""
	for attempt in range(40):
		var key: String = id if attempt == 0 else "%s|alt%d" % [id, attempt]
		var first := str(firsts[MarketSeed.mix(seed, key, salt + 3) % firsts.size()])
		var last := str(lasts[MarketSeed.mix(seed, key, salt + 4) % lasts.size()])
		fallback = "%s %s" % [first.substr(0, 1) + ".", last]
		if not JobPeople.clashes(fallback, taken):
			return fallback
	return fallback


static func _dob(date: String, age: int, seed: int, id: String, salt: int) -> String:
	var year := int(date.substr(0, 4))
	var month := 1 + MarketSeed.mix(seed, id, salt + 6) % 12
	var day := 1 + MarketSeed.mix(seed, id, salt + 7) % 28
	var born := year - age
	var date_month := int(date.substr(5, 2))
	var date_day := int(date.substr(8, 2))
	if month > date_month or (month == date_month and day > date_day):
		born -= 1
	return "%04d-%02d-%02d" % [born, month, day]
