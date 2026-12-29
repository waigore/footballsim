class_name LeagueAfcGroups
extends RefCounted


const TRIES := 200


static func spec() -> Dictionary:
	var data: Variant = LeagueAfc.rules(LeagueAfc.TWO).get("group_stage", {})
	return data if data is Dictionary else {}


static func field() -> Array:
	var pool: Array = []
	pool.append_array(LeagueAfc.entrants(LeagueAfc.TWO, LeagueAfc.GROUP_STAGE))
	pool.append_array(LeagueTieStore.winners(LeagueAfc.TWO, LeagueAfc.PRELIM))
	pool.append_array(LeagueContinentalDrops.dropped_into(LeagueAfc.TWO, LeagueAfc.GROUP_STAGE))
	return LeagueCupDraw.unique(pool)


static func letters(zone: String) -> Array:
	var table: Variant = spec().get("zone_groups", {})
	if table is Dictionary and (table as Dictionary).get(zone, []) is Array \
			and not ((table as Dictionary).get(zone, []) as Array).is_empty():
		return (table as Dictionary)[zone]
	return ["A", "B", "C", "D"] if zone == LeagueAfc.WEST else ["E", "F", "G", "H"]


static func zone_of_group(group_id: String) -> String:
	for zone in LeagueAfc.ZONES:
		if letters(str(zone)).has(group_id):
			return str(zone)
	return ""


static func draw(season: LeagueSeason) -> bool:
	if season == null or season.save == null:
		return false
	if LeagueAfc.has_stage(LeagueAfc.TWO, LeagueAfc.GROUP_STAGE):
		return false
	var clubs := field()
	if clubs.size() != int(spec().get("clubs", 32)):
		return false
	var size := int(spec().get("size", 4))
	var groups: Array = []
	for g in range(int(spec().get("groups", 8))):
		groups.append([])
	for zone in LeagueAfc.ZONES:
		var names := letters(str(zone))
		var zone_clubs := LeagueAfcSeeds.order(LeagueAfcSeeds.in_zone(clubs, str(zone)))
		if zone_clubs.size() != names.size() * size:
			return false
		var rng := LeagueAfcSeeds.rng_for(season.save, "afc-gs|" + str(zone))
		var placed := assign(LeagueAfcSeeds.pots(zone_clubs, size), names.size(),
			LeagueAfcSeeds.associations(zone_clubs), rng)
		for i in range(names.size()):
			groups[_index(str(names[i]))] = placed[i]
	_install(season, groups)
	LeagueTieStore.QuietCache.note_stage(LeagueAfc.TWO, LeagueAfc.GROUP_STAGE)
	return true


static func _index(letter: String) -> int:
	return letter.unicode_at(0) - 65


static func assign(pots_of: Array, count: int, assoc: Dictionary,
		rng: RandomNumberGenerator) -> Array:
	for strict in [true, false]:
		for _attempt in range(TRIES):
			var groups := _try(pots_of, count, assoc, rng, strict)
			if not groups.is_empty():
				return groups
	return []


static func _try(pots_of: Array, count: int, assoc: Dictionary, rng: RandomNumberGenerator,
		strict: bool) -> Array:
	var groups: Array = []
	for g in range(count):
		groups.append([])
	for p in range(pots_of.size()):
		var order: Array = (pots_of[p] as Array).duplicate()
		LeagueAfcSeeds.shuffle(order, rng)
		var slots: Array = []
		for g in range(count):
			slots.append(g)
		LeagueAfcSeeds.shuffle(slots, rng)
		for club in order:
			var chosen := -1
			for g in slots:
				if (groups[int(g)] as Array).size() > p:
					continue
				if strict and _clashes(groups[int(g)], str(club), assoc):
					continue
				chosen = int(g)
				break
			if chosen < 0:
				return []
			(groups[chosen] as Array).append(str(club))
			slots.erase(chosen)
	return groups


static func _clashes(group: Array, club: String, assoc: Dictionary) -> bool:
	for other in group:
		if str(assoc.get(str(other), "")) == str(assoc.get(club, "")):
			return true
	return false


static func _install(season: LeagueSeason, groups: Array) -> void:
	var dates := matchdays()
	var fixtures: Array = []
	for g in range(groups.size()):
		var rounds := _double_round_robin(groups[g])
		for r in range(rounds.size()):
			var date := str(dates[mini(r, dates.size() - 1)]) if not dates.is_empty() else ""
			var pairs: Array = rounds[r]
			for slot in range(pairs.size()):
				var pair: Array = pairs[slot]
				fixtures.append({
					"id": "%s-%s-%d-%02d-%d" % [LeagueAfc.TWO, LeagueAfc.GROUP_STAGE, g, r + 1, slot],
					"matchday": r + 1, "kickoff": date,
					"kickoff_time": str(FixtureCalendar.KICKOFF_TIMES[(g + slot) % 3]),
					"home": str(pair[0]), "away": str(pair[1]),
				})
	LeagueGroupFixtures.install(LeagueAfc.TWO, groups, fixtures)
	season.save.set_status("in_progress")


static func matchdays() -> Array:
	var table: Variant = spec().get("matchdays", [])
	if table is Array:
		return table
	if table is Dictionary:
		return (table as Dictionary).get(LeagueAfc.WEST, [])
	return []


static func _double_round_robin(clubs: Array) -> Array:
	var first := FixtureCalendar.pairings(clubs)
	var out: Array = first.duplicate()
	for rows in first:
		var flipped: Array = []
		for pair in rows:
			flipped.append([str(pair[1]), str(pair[0])])
		out.append(flipped)
	return out


static func groups() -> Array:
	return LeagueGroups.groups_of(LeagueAfc.TWO)


static func members(group_id: String) -> Array:
	return LeagueGroups.members(LeagueAfc.TWO, group_id)


static func table(group_id: String) -> Array:
	return LeagueAfcTable.group(LeagueAfc.TWO, LeagueAfc.GROUP_STAGE, members(group_id))


static func standing(position: int, zone: String) -> Array:
	var out: Array = []
	for letter in letters(zone):
		var rows := table(str(letter))
		if rows.size() >= position:
			out.append(str((rows[position - 1] as Dictionary)["club_id"]))
	return out
