class_name FastSquadMint
extends RefCounted


const MIN_SENIOR := 18
const MIN_GK := 2
const GK_NUMBERS := [1, 13, 23, 33, 43, 53, 63, 73, 83, 93]


static func plan_club(club: Dictionary, state: Dictionary, medians: Dictionary, seed: int,
		season_index: int, start: String, season_key: String, player_rows: Array,
		contract_rows: Array) -> int:
	var club_id := str(club.get("id", ""))
	var senior: Array = (state["senior"] as Dictionary).get(club_id, [])
	var gk_need := maxi(0, MIN_GK - int((state["gk"] as Dictionary).get(club_id, 0)))
	var total_need := maxi(gk_need, MIN_SENIOR - senior.size())
	if total_need <= 0:
		return 0
	var cid := str(club.get("competition_id", ""))
	var median := int(medians.get(cid, FastSquadRoster.DEFAULT_MEDIAN))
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
		made.append({"id": id, "ovr": ovr, "role": role, "age": age})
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
	var step := maxi(MarketRules.count("wage", "round_to", 10), 1)
	for entry in made:
		var held: Dictionary = entry
		var id := str(held["id"])
		var wage := maxi(int(wages.get(id, 0)), step)
		var years := 2 + MarketSeed.mix(seed, id, 1) % 3
		var end := FixtureCalendar.add_days(FixtureCalendar.add_years(start, years), -1)
		var option := 1 if MarketSeed.unit(seed, id, 2) < option_share else 0
		var ovr := int(held.get("ovr", 0))
		var role := str(held.get("role", ""))
		var player := {"id": id, "pos": role, "role": role, "ovr": ovr,
			"age": int(held.get("age", 0))}
		var clause := MarketClauses.price(player, club, start, end, seed, ovr)
		contract_rows.append([id, club_id, season_index, start, end, wage, 0, 0,
			clause, option, "active", "", 0])


static func _thinnest(counts: Dictionary) -> String:
	var best: String = str(FastSquadRoster.BUCKETS[0])
	var lowest := int(counts.get(best, 0))
	for bucket in FastSquadRoster.BUCKETS:
		var count := int(counts.get(str(bucket), 0))
		if count < lowest:
			lowest = count
			best = str(bucket)
	return best


static func _roles_of(bucket: String) -> Array:
	if bucket == "DEF":
		return FastSquadRoster.DEF_ROLES
	if bucket == "MID":
		return FastSquadRoster.MID_ROLES
	return FastSquadRoster.FWD_ROLES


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
