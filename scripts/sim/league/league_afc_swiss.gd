class_name LeagueAfcSwiss
extends RefCounted


const TRIES := 400
const RELAXED_TRIES := 60
const NODE_BUDGET := 20000


static func schedule(pots: Array, assoc: Dictionary, rng: RandomNumberGenerator) -> Array:
	var days := structured(pots, assoc, rng)
	if not days.is_empty():
		return days
	var clubs: Array = []
	for pot in pots:
		clubs.append_array(pot as Array)
	var count := pots.size() * 2
	days = relaxed(clubs, assoc, rng, count, true)
	if days.is_empty():
		days = relaxed(clubs, assoc, rng, count, false)
	return days


static func structured(pots: Array, assoc: Dictionary, rng: RandomNumberGenerator) -> Array:
	var count := pots.size()
	if count < 2 or count % 2 != 0:
		return []
	var size := (pots[0] as Array).size()
	for pot in pots:
		if (pot as Array).size() != size or size < 4 or size % 2 != 0:
			return []
	var inner: Array = []
	for pot in pots:
		var cycle := _cycle(pot, assoc, rng)
		if cycle.is_empty():
			return []
		inner.append(cycle)
	var cross := {}
	for p in range(count):
		for q in range(p + 1, count):
			var perms := _perm_pair(pots[p], pots[q], assoc, rng)
			if perms.is_empty():
				return []
			cross["%d|%d" % [p, q]] = perms
	var days: Array = [[], []]
	for p in range(count):
		var cycle: Array = inner[p]
		for i in range(size):
			days[i % 2].append({"home": cycle[i], "away": cycle[(i + 1) % size]})
	for rounds in _pot_rounds(count):
		var first: Array = []
		var second: Array = []
		for pair in rounds:
			var p := mini(int(pair[0]), int(pair[1]))
			var q := maxi(int(pair[0]), int(pair[1]))
			var perms: Array = cross["%d|%d" % [p, q]]
			var left: Array = pots[p]
			var right: Array = pots[q]
			for i in range(size):
				first.append({"home": left[i], "away": right[int(perms[0][i])]})
				second.append({"home": right[int(perms[1][i])], "away": left[i]})
		days.append(first)
		days.append(second)
	LeagueAfcSeeds.shuffle(days, rng)
	return days


static func _cycle(pot: Array, assoc: Dictionary, rng: RandomNumberGenerator) -> Array:
	var order: Array = pot.duplicate()
	for _attempt in range(TRIES):
		LeagueAfcSeeds.shuffle(order, rng)
		var ok := true
		for i in range(order.size()):
			if _same(assoc, order[i], order[(i + 1) % order.size()]):
				ok = false
				break
		if ok:
			return order.duplicate()
	return []


static func _same(assoc: Dictionary, a: Variant, b: Variant) -> bool:
	return str(assoc.get(str(a), "?a")) == str(assoc.get(str(b), "?b"))


static func _perm_pair(left: Array, right: Array, assoc: Dictionary,
		rng: RandomNumberGenerator) -> Array:
	var n := left.size()
	var base: Array = []
	for i in range(n):
		base.append(i)
	for _attempt in range(TRIES):
		var first := base.duplicate()
		var second := base.duplicate()
		LeagueAfcSeeds.shuffle(first, rng)
		LeagueAfcSeeds.shuffle(second, rng)
		var ok := true
		for i in range(n):
			if int(first[i]) == int(second[i]) or _same(assoc, left[i], right[int(first[i])]) \
					or _same(assoc, left[i], right[int(second[i])]):
				ok = false
				break
		if ok:
			return [first, second]
	return []


static func _pot_rounds(count: int) -> Array:
	var ring: Array = []
	for i in range(count):
		ring.append(i)
	var out: Array = []
	for _r in range(count - 1):
		var rounds: Array = []
		for i in range(count / 2):
			rounds.append([ring[i], ring[count - 1 - i]])
		out.append(rounds)
		var moved: Variant = ring.pop_back()
		ring.insert(1, moved)
	return out


static func relaxed(clubs: Array, assoc: Dictionary, rng: RandomNumberGenerator,
		count: int, strict: bool) -> Array:
	for _attempt in range(RELAXED_TRIES):
		var met := {}
		var homes := {}
		var days: Array = []
		for _d in range(count):
			var order: Array = clubs.duplicate()
			LeagueAfcSeeds.shuffle(order, rng)
			var budget := [NODE_BUDGET]
			var pairs := _match(order, {}, met, assoc, strict, budget)
			if pairs.is_empty():
				break
			var day: Array = []
			for pair in pairs:
				var a := str(pair[0])
				var b := str(pair[1])
				met[a + "|" + b] = true
				met[b + "|" + a] = true
				var home_a := int(homes.get(a, 0)) < int(homes.get(b, 0)) \
					or (int(homes.get(a, 0)) == int(homes.get(b, 0)) and rng.randi() % 2 == 0)
				var home := a if home_a else b
				homes[home] = int(homes.get(home, 0)) + 1
				day.append({"home": home, "away": b if home_a else a})
			days.append(day)
		if days.size() == count:
			return balance(days) if count % 2 == 0 else days
	return []


static func balance(days: Array) -> Array:
	var edges: Array = []
	var adjacent := {}
	for d in range(days.size()):
		for m in range((days[d] as Array).size()):
			var fixture: Dictionary = days[d][m]
			var e := edges.size()
			edges.append([d, m, str(fixture["home"]), str(fixture["away"])])
			for club in [str(fixture["home"]), str(fixture["away"])]:
				if not adjacent.has(club):
					adjacent[club] = []
				(adjacent[club] as Array).append(e)
	var used := {}
	var cursor := {}
	for start in adjacent.keys():
		var stack: Array = [str(start)]
		while not stack.is_empty():
			var at := str(stack[stack.size() - 1])
			var list: Array = adjacent[at]
			var i := int(cursor.get(at, 0))
			while i < list.size() and used.has(int(list[i])):
				i += 1
			cursor[at] = i
			if i >= list.size():
				stack.pop_back()
				continue
			var e := int(list[i])
			used[e] = true
			var edge: Array = edges[e]
			var other := str(edge[3]) if str(edge[2]) == at else str(edge[2])
			days[int(edge[0])][int(edge[1])] = {"home": at, "away": other}
			stack.append(other)
	return days


static func _match(order: Array, used: Dictionary, met: Dictionary, assoc: Dictionary,
		strict: bool, budget: Array) -> Array:
	var first := ""
	for club in order:
		if not used.has(club):
			first = str(club)
			break
	if first == "":
		return [[]]
	budget[0] = int(budget[0]) - 1
	if int(budget[0]) <= 0:
		return []
	used[first] = true
	for club in order:
		var other := str(club)
		if used.has(other) or met.has(first + "|" + other):
			continue
		if strict and _same(assoc, first, other):
			continue
		used[other] = true
		var rest := _match(order, used, met, assoc, strict, budget)
		used.erase(other)
		if not rest.is_empty():
			used.erase(first)
			var out: Array = [[first, other]]
			for pair in rest:
				if not (pair as Array).is_empty():
					out.append(pair)
			return out
	used.erase(first)
	return []
