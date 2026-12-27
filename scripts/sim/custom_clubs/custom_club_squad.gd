class_name CustomClubSquad
extends RefCounted


const SIZE := 24
const TARGETS := {"GK": 3, "DEF": 8, "MID": 8, "ATT": 5}
const BENCH_ROLES := {
	"GK": ["GK"],
	"DEF": ["RB", "LB", "RCB", "LCB", "CB"],
	"MID": ["RDM", "LDM", "CAM"],
	"ATT": ["ST", "RW", "LW"],
}
const YOUNGSTERS := 4
const HOME_SHARE := 0.7
const REFERENCE_DATE := "2026-07-01"
const POOL_ALIASES := {"TUR": "Turkey"}
const DEFAULT_POOL := "Default"
const MIN_OVR := 40
const MAX_OVR := 94


static func roles(formation: String) -> Array:
	var starters: Array = Formations.jobs(formation)
	var counts := {}
	for group in TARGETS:
		counts[group] = 0
	for role in starters:
		counts[MarketNeeds.group_of(str(role))] += 1
	var bench: Array = []
	for group in TARGETS:
		var pool: Array = starters.filter(func(r): return MarketNeeds.group_of(str(r)) == group)
		for extra in BENCH_ROLES[group]:
			if not pool.has(extra):
				pool.append(extra)
		for i in range(maxi(int(TARGETS[group]) - int(counts[group]), 0)):
			bench.append(pool[i % pool.size()])
	return starters + bench


static func generate(strength: int, nation: String, formation: String, seed: int,
		on_date: String = REFERENCE_DATE) -> Array:
	var level := clampi(strength, CustomClubStature.MIN_STRENGTH, CustomClubStature.MAX_STRENGTH)
	var shape := formation if Formations.is_catalogue(formation) else Formations.DEFAULT_FORMATION
	var key := "%s|%s|%d" % [nation, shape, level]
	var home := home_nation(nation)
	var lineup := roles(shape)
	var players: Array = []
	var names := {}
	for i in range(lineup.size()):
		var tier := _tier(i, lineup.size())
		var role := str(lineup[i])
		var nationality: String = home if MarketSeed.unit(seed, key, i * 17 + 1) < HOME_SHARE \
			else _abroad(seed, key, i, home)
		var player := {
			"id": "gen-%08x-%02d" % [MarketSeed.mix(seed, key, 0) & 0xffffffff, i + 1],
			"name": _name(nationality, seed, key, i, names),
			"number": i + 1,
			"role": role,
			"pos": FCRatings.position_for(role),
			"nationality": nationality,
			"height": _height(role, seed, key, i),
		}
		_age(player, tier, seed, key, i, on_date)
		var ovr := _ovr(level, tier, seed, key, i)
		var wobble := (MarketSeed.mix(seed, key, i * 17 + 9) % 7) - 3
		var lift: int = 4 + MarketSeed.mix(seed, key, i * 17 + 10) % 9 if tier == "youth" else 0
		var potential := ovr + lift
		player["extras"] = {"international_reputation": 1, "potential": mini(potential, MAX_OVR)}
		CustomClubPlayers.derive(player, FCRatings.synthesize_for(ovr, role, wobble), role)
		players.append(player)
	return players


static func _tier(index: int, size: int) -> String:
	if index < 11:
		return "starter"
	if index >= size - YOUNGSTERS:
		return "youth"
	return "bench"


static func _ovr(level: int, tier: String, seed: int, key: String, index: int) -> int:
	var band := [-2, 4]
	if tier == "bench":
		band = [-8, -1]
	elif tier == "youth":
		band = [-12, -4]
	var span := int(band[1]) - int(band[0]) + 1
	var value := level + int(band[0]) + MarketSeed.mix(seed, key, index * 17 + 2) % span
	return clampi(value, MIN_OVR, MAX_OVR)


static func _age(player: Dictionary, tier: String, seed: int, key: String, index: int,
		on_date: String) -> void:
	var roll := MarketSeed.mix(seed, key, index * 17 + 3)
	var age := 18 + roll % 4
	if tier == "starter":
		age = 22 + roll % 8 if roll % 5 != 0 else 30 + roll % 5
	elif tier == "bench":
		age = 21 + roll % 14
	var month := 1 + MarketSeed.mix(seed, key, index * 17 + 4) % 12
	var day := 1 + MarketSeed.mix(seed, key, index * 17 + 5) % 28
	player["age"] = age
	player["date_of_birth"] = birth_date(age, month, day, on_date)


static func birth_date(age: int, month: int, day: int,
		on_date: String = REFERENCE_DATE) -> String:
	var parts := on_date.split("-")
	var year := int(parts[0]) - age
	if month > int(parts[1]) or (month == int(parts[1]) and day > int(parts[2])):
		year -= 1
	return "%04d-%02d-%02d" % [year, month, day]


static func _height(role: String, seed: int, key: String, index: int) -> int:
	var roll := MarketSeed.mix(seed, key, index * 17 + 6)
	if role == "GK":
		return 185 + roll % 14
	if ["RCB", "LCB", "CB"].has(role):
		return 181 + roll % 15
	return 168 + roll % 21


static func home_nation(nation: String) -> String:
	var name := MarketNationalities.display(nation)
	return name if MarketNationalities.known(name) else "England"


static func abroad_nations(home: String) -> Array:
	var options: Array = []
	for pool in YouthIntake.names():
		var name := str(pool)
		if name != DEFAULT_POOL and name != home and MarketNationalities.known(name):
			options.append(name)
	options.sort()
	return options


static func _abroad(seed: int, key: String, index: int, home: String) -> String:
	var options := abroad_nations(home)
	if options.is_empty():
		return home
	return str(options[MarketSeed.mix(seed, key, index * 17 + 7) % options.size()])


static func name_pool(nationality: String) -> Dictionary:
	var names := YouthIntake.names()
	if names.has(nationality):
		return names[nationality]
	var code := MarketNationalities.code_of(nationality)
	if POOL_ALIASES.has(code) and names.has(POOL_ALIASES[code]):
		return names[POOL_ALIASES[code]]
	return names.get(DEFAULT_POOL, {})


static func _name(nationality: String, seed: int, key: String, index: int,
		taken: Dictionary) -> String:
	var pool := name_pool(nationality)
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	var out := ""
	for attempt in range(4):
		var salt := index * 17 + 11 + attempt * 3
		var first := str(firsts[MarketSeed.mix(seed, key, salt) % firsts.size()])
		var last := str(lasts[MarketSeed.mix(seed, key, salt + 1) % lasts.size()])
		out = "%s. %s" % [first.substr(0, 1), last]
		if not taken.has(out):
			break
	taken[out] = true
	return out
