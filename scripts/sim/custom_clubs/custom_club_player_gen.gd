class_name CustomClubPlayerGen
extends RefCounted


const CORE_FIELDS := ["name", "number", "role", "age", "nationality", "height", "ovr"]
const SALT_ROLE := 11
const SALT_NATION := 21
const SALT_NAME := 31
const SALT_AGE := 41
const SALT_HEIGHT := 51
const SALT_SHIRT := 61
const SALT_OVR := 71
const SALT_ID := 81
const SALT_SUB_BASE := 100


static func default_locks() -> Dictionary:
	var out := {}
	for field in CORE_FIELDS:
		out[str(field)] = str(field) == "number"
	for key in FCRatings.sub_stat_keys():
		out[str(key)] = false
	return out


static func locked(locks: Dictionary, key: String) -> bool:
	return bool(locks.get(key, false))


static func is_lockable(key: String) -> bool:
	return CORE_FIELDS.has(key) or FCRatings.sub_stat_keys().has(key)


static func all_locked(locks: Dictionary) -> bool:
	for field in CORE_FIELDS:
		if not locked(locks, str(field)):
			return false
	return subs_all_locked(locks)


static func subs_all_locked(locks: Dictionary) -> bool:
	for key in FCRatings.sub_stat_keys():
		if not locked(locks, str(key)):
			return false
	return true


static func generate(club: Dictionary, seed: int) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var key := "add-%s" % str(club.get("id", ""))
	var role := _roll_role(club, -1, seed, key)
	var home := CustomClubSquad.home_nation(str(identity.get("nation", "")))
	var nationality := _roll_nation(home, seed, key)
	var age_block := _fresh_age(seed, key)
	var player := {
		"id": _new_id(players, seed, key),
		"name": _roll_name(nationality, _taken(players, -1, "name"), "", seed, key),
		"number": _roll_shirt(_taken(players, -1, "number"), -1, seed, key),
		"role": role,
		"pos": FCRatings.position_for(role),
		"nationality": nationality,
		"height": _roll_height(role, seed, key),
		"age": int(age_block["age"]),
		"date_of_birth": str(age_block["date_of_birth"]),
		"extras": {"international_reputation": 1},
	}
	var strength := CustomClubStature.strength(str(club.get("stature", "")))
	var target := _roll_ovr(strength, seed, key)
	var base := FCRatings.synthesize_for(target, role, 0)
	var subs := _roll_subs(base, {}, {}, seed, key)
	subs = calibrate(subs, role, 1, target, {})
	CustomClubPlayers.derive(player, subs, role)
	player["extras"]["potential"] = _potential(int(player["ovr"]), int(player["age"]))
	return player


static func randomize(player: Dictionary, club: Dictionary, index: int,
		locks: Dictionary, seed: int) -> Dictionary:
	if all_locked(locks):
		return player.duplicate(true)
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var key := "randomize-%s-%d" % [str(club.get("id", "")), index]
	var before := player
	var out := before.duplicate(true)
	var role := str(before.get("role", "CM"))
	if not locked(locks, "role"):
		role = _roll_role(club, index, seed, key)
		out["role"] = role
		out["pos"] = FCRatings.position_for(role)
	var home := CustomClubSquad.home_nation(str(identity.get("nation", "")))
	var nationality := str(before.get("nationality", ""))
	if not locked(locks, "nationality"):
		nationality = _roll_nation(home, seed, key)
		out["nationality"] = nationality
	if not locked(locks, "name"):
		out["name"] = _roll_name(nationality, _taken(players, index, "name"),
			str(before.get("name", "")), seed, key)
	if not locked(locks, "age"):
		var age_block := _fresh_age(seed, key)
		out["age"] = int(age_block["age"])
		out["date_of_birth"] = str(age_block["date_of_birth"])
	if not locked(locks, "height"):
		out["height"] = _roll_height(role, seed, key)
	if not locked(locks, "number"):
		out["number"] = _roll_shirt(_taken(players, index, "number"),
			int(before.get("number", 1)), seed, key)
	var strength := CustomClubStature.strength(str(club.get("stature", "")))
	var target := int(before.get("ovr", 74))
	if not locked(locks, "ovr"):
		target = _roll_ovr(strength, seed, key)
	var rep := _intl_rep(before)
	var base := FCRatings.synthesize_for(target, role, 0)
	var current: Dictionary = before.get("subs", {}) if before.get("subs") is Dictionary else {}
	var subs := _roll_subs(base, locks, current, seed, key)
	subs = calibrate(subs, role, rep, target, locks)
	var extras: Dictionary = out.get("extras", {}) if out.get("extras") is Dictionary else {}
	extras["international_reputation"] = rep
	out["extras"] = extras
	CustomClubPlayers.derive(out, subs, role)
	extras["potential"] = _potential(int(out["ovr"]), int(out["age"]))
	out["extras"] = extras
	return out


static func randomize_sub_stats(player: Dictionary, club: Dictionary, index: int,
		locks: Dictionary, seed: int) -> Dictionary:
	if subs_all_locked(locks):
		return player.duplicate(true)
	var key := "subs-%s-%d" % [str(club.get("id", "")), index]
	var role := str(player.get("role", "CM"))
	var rep := _intl_rep(player)
	var current: Dictionary = player.get("subs", {}) if player.get("subs") is Dictionary else {}
	var target := FCRatings.overall(current, role, rep)
	var rolled := _roll_subs(current, locks, current, seed, key)
	var subs := calibrate(rolled, role, rep, target, locks)
	var out := player.duplicate(true)
	CustomClubPlayers.derive(out, subs, role)
	var extras: Dictionary = out.get("extras", {}) if out.get("extras") is Dictionary else {}
	if extras.has("potential"):
		extras["potential"] = clampi(int(extras["potential"]), int(out["ovr"]),
			CustomClubSquad.MAX_OVR)
	out["extras"] = extras
	return out


static func feasible_interval(subs: Dictionary, role: String, intl_rep: int,
		locked_mask: Dictionary) -> Array:
	var low := subs.duplicate()
	var high := subs.duplicate()
	for key in FCRatings.sub_stat_keys():
		var name := str(key)
		if locked(locked_mask, name):
			continue
		low[name] = 1
		high[name] = 99
	return [FCRatings.overall(low, role, intl_rep), FCRatings.overall(high, role, intl_rep)]


static func calibrate(subs: Dictionary, role: String, intl_rep: int, target: int,
		locked_mask: Dictionary) -> Dictionary:
	var out := subs.duplicate()
	var weights := FCRatings.position_weights(role)
	var movable: Array = []
	for key in FCRatings.sub_stat_keys():
		var name := str(key)
		if not locked(locked_mask, name) and int(weights.get(name, 0)) > 0:
			movable.append(name)
	if movable.is_empty():
		return out
	var interval := feasible_interval(out, role, intl_rep, locked_mask)
	var goal := clampi(target, int(interval[0]), int(interval[1]))
	var cur := FCRatings.overall(out, role, intl_rep)
	if cur == goal:
		return out
	var dir := 1 if goal > cur else -1
	var cap := 99
	for name in movable:
		cap = mini(cap, (99 - int(out[name])) if dir > 0 else (int(out[name]) - 1))
	var lo := 0
	var hi := cap
	while lo < hi:
		var mid := int((lo + hi + 1) / 2.0)
		var value := FCRatings.overall(_shifted(out, movable, dir * mid), role, intl_rep)
		if (dir > 0 and value <= goal) or (dir < 0 and value >= goal):
			lo = mid
		else:
			hi = mid - 1
	if lo > 0:
		out = _shifted(out, movable, dir * lo)
	while FCRatings.overall(out, role, intl_rep) != goal:
		var pick := _pick_stat(out, movable, weights, dir)
		if pick == "":
			break
		out[pick] = int(out[pick]) + dir
	return out


static func _shifted(subs: Dictionary, keys: Array, delta: int) -> Dictionary:
	var out := subs.duplicate()
	for key in keys:
		out[key] = clampi(int(out.get(key, 1)) + delta, 1, 99)
	return out


static func _pick_stat(subs: Dictionary, keys: Array, weights: Dictionary, dir: int) -> String:
	var best := ""
	var best_weight := -1
	for key in keys:
		var value := int(subs.get(key, 1))
		if (dir > 0 and value >= 99) or (dir < 0 and value <= 1):
			continue
		var weight := int(weights.get(key, 0))
		if weight > best_weight:
			best_weight = weight
			best = str(key)
	return best


static func _roll_role(club: Dictionary, index: int, seed: int, key: String) -> String:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var keepers := 0
	for raw in players:
		if raw is Dictionary and str((raw as Dictionary).get("role", "")) == "GK":
			keepers += 1
	var allowed: Array = Formations.CANONICAL_ROLES
	if index < 0:
		if keepers < CustomClubPlayers.MIN_KEEPERS:
			allowed = ["GK"]
	elif keepers == CustomClubPlayers.MIN_KEEPERS \
			and index < players.size() and players[index] is Dictionary \
			and str((players[index] as Dictionary).get("role", "")) == "GK":
		allowed = ["GK"]
	return str(allowed[MarketSeed.mix(seed, key, SALT_ROLE) % allowed.size()])


static func _roll_nation(home: String, seed: int, key: String) -> String:
	if MarketSeed.unit(seed, key, SALT_NATION) < CustomClubSquad.HOME_SHARE:
		return home
	var options := CustomClubSquad.abroad_nations(home)
	if options.is_empty():
		return home
	return str(options[MarketSeed.mix(seed, key, SALT_NATION + 1) % options.size()])


static func _roll_name(nationality: String, taken: Dictionary, avoid: String,
		seed: int, key: String) -> String:
	var pool := CustomClubSquad.name_pool(nationality)
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	if firsts.is_empty() or lasts.is_empty():
		return "A. Novak"
	var total := firsts.size() * lasts.size()
	var offset := MarketSeed.mix(seed, key, SALT_NAME) % total
	var fallback := ""
	for pass_index in range(2):
		for step in range(total):
			var at := (offset + step) % total
			var first := str(firsts[at % firsts.size()])
			var last := str(lasts[int(floor(float(at) / float(firsts.size())))])
			var out := "%s. %s" % [first.substr(0, 1), last]
			if fallback == "":
				fallback = out
			if taken.has(out):
				continue
			if pass_index == 0 and avoid != "" and out == avoid:
				continue
			return out
	return fallback


static func _fresh_age(seed: int, key: String) -> Dictionary:
	var roll := MarketSeed.unit(seed, key, SALT_AGE)
	var band: Array = [18, 21]
	if roll >= 0.9:
		band = [31, 34]
	elif roll >= 0.65:
		band = [27, 30]
	elif roll >= 0.3:
		band = [22, 26]
	var span: int = int(band[1]) - int(band[0]) + 1
	var age: int = int(band[0]) + MarketSeed.mix(seed, key, SALT_AGE + 1) % span
	var month := 1 + MarketSeed.mix(seed, key, SALT_AGE + 2) % 12
	var day := 1 + MarketSeed.mix(seed, key, SALT_AGE + 3) % 28
	return {"age": age, "date_of_birth": CustomClubSquad.birth_date(age, month, day)}


static func _roll_height(role: String, seed: int, key: String) -> int:
	var roll := MarketSeed.mix(seed, key, SALT_HEIGHT)
	if role == "GK":
		return 185 + roll % 14
	if ["RCB", "LCB", "CB"].has(role):
		return 181 + roll % 15
	return 168 + roll % 21


static func _roll_shirt(used: Dictionary, avoid: int, seed: int, key: String) -> int:
	var options: Array = []
	for n in range(1, 100):
		if used.has(str(n)) or n == avoid:
			continue
		options.append(n)
	if options.is_empty():
		return 1
	return int(options[MarketSeed.mix(seed, key, SALT_SHIRT) % options.size()])


static func _roll_ovr(strength: int, seed: int, key: String) -> int:
	var value := strength - 4 + MarketSeed.mix(seed, key, SALT_OVR) % 9
	return clampi(value, CustomClubSquad.MIN_OVR, CustomClubSquad.MAX_OVR)


static func _roll_subs(base: Dictionary, locked_mask: Dictionary, locked_values: Dictionary,
		seed: int, key: String) -> Dictionary:
	var out := {}
	var keys := FCRatings.sub_stat_keys()
	for i in range(keys.size()):
		var name := str(keys[i])
		if locked(locked_mask, name):
			out[name] = clampi(int(locked_values.get(name, base.get(name, 50))), 1, 99)
			continue
		var offset := int(MarketSeed.mix(seed, key, SALT_SUB_BASE + i) % 13) - 6
		out[name] = clampi(int(base.get(name, 50)) + offset, 1, 99)
	return out


static func _taken(players: Array, skip_index: int, field: String) -> Dictionary:
	var out := {}
	for i in range(players.size()):
		if i == skip_index or not players[i] is Dictionary:
			continue
		var value: Variant = (players[i] as Dictionary).get(field, "")
		var key_text := str(value) if field == "name" else str(int(value))
		out[key_text] = true
	return out


static func _new_id(players: Array, seed: int, key: String) -> String:
	var used := {}
	for raw in players:
		if raw is Dictionary:
			used[str((raw as Dictionary).get("id", ""))] = true
	var base := "add-%08x" % [MarketSeed.mix(seed, key, SALT_ID) & 0xffffffff]
	var out := base
	var suffix := 1
	while used.has(out):
		out = "%s-%d" % [base, suffix]
		suffix += 1
	return out


static func _potential(ovr: int, age: int) -> int:
	return clampi(ovr + maxi(0, (24 - age) * 2), ovr, CustomClubSquad.MAX_OVR)


static func _intl_rep(player: Dictionary) -> int:
	var extras: Variant = player.get("extras", {})
	if not extras is Dictionary:
		return 1
	return int((extras as Dictionary).get("international_reputation", 1))
