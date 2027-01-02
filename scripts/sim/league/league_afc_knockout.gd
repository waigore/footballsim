class_name LeagueAfcKnockout
extends RefCounted


const PREFIX := "afc"


static func pairs_for(season: LeagueSeason, competition_id: String, round_id: String) -> Array:
	if round_id == LeagueAfc.PRELIM:
		return prelim(season.save, competition_id)
	if round_id == "R16":
		return elite_r16() if competition_id == LeagueAfc.ELITE else two_r16(season.save)
	if competition_id == LeagueAfc.ELITE and round_id == "QF":
		return elite_quarters(season.save)
	if competition_id == LeagueAfc.TWO and round_id == LeagueAfc.FINAL:
		return two_final(season.save)
	return _follow(competition_id, round_id)


static func prelim(save: LeagueSave, competition_id: String) -> Array:
	var clubs := LeagueAfc.entrants(competition_id, LeagueAfc.PRELIM)
	var last := LeagueAfc.holder(save, LeagueAfc.TWO)
	var out: Array = []
	for zone in LeagueAfc.ZONES:
		for pair in LeagueAfcSeeds.prelim_pairs(LeagueAfcSeeds.in_zone(clubs, str(zone)), last):
			(pair as Dictionary)["zone"] = str(zone)
			out.append(pair)
	return out


static func elite_r16() -> Array:
	var out: Array = []
	for zone in LeagueAfc.ZONES:
		var top := LeagueAfcLeaguePhase.qualifiers(str(zone))
		var n := top.size()
		for i in range(n / 2):
			out.append({"home": top[n - 1 - i], "away": top[i], "zone": str(zone)})
	return out


static func two_r16(save: LeagueSave) -> Array:
	var out: Array = []
	for zone in LeagueAfc.ZONES:
		var names := LeagueAfcGroups.letters(str(zone))
		var winners := LeagueAfcGroups.standing(1, str(zone))
		var runners := LeagueAfcGroups.standing(2, str(zone))
		var rng := LeagueAfcSeeds.rng_for(save, "afc-r16|" + str(zone))
		var order := _derangement(names.size(), rng)
		for i in range(mini(winners.size(), runners.size())):
			out.append({"home": runners[int(order[i])], "away": winners[i], "zone": str(zone)})
	return out


static func _derangement(n: int, rng: RandomNumberGenerator) -> Array:
	var base: Array = []
	for i in range(n):
		base.append(i)
	for _attempt in range(200):
		var order := base.duplicate()
		LeagueAfcSeeds.shuffle(order, rng)
		var ok := true
		for i in range(n):
			if int(order[i]) == i:
				ok = false
				break
		if ok:
			return order
	var shifted: Array = []
	for i in range(n):
		shifted.append((i + 1) % n)
	return shifted


static func elite_quarters(save: LeagueSave) -> Array:
	var west := _zone_winners("R16", LeagueAfc.WEST)
	var east := _zone_winners("R16", LeagueAfc.EAST)
	if west.size() != 4 or east.size() != 4:
		return []
	var top_w := str(west[0])
	var top_e := str(east[0])
	var rest_w: Array = west.slice(1)
	var rest_e: Array = east.slice(1)
	var rng := LeagueAfcSeeds.rng_for(save, "afc-qf")
	LeagueAfcSeeds.shuffle(rest_w, rng)
	LeagueAfcSeeds.shuffle(rest_e, rng)
	var pairs := [
		{"home": top_w, "away": rest_e[0]}, {"home": rest_w[0], "away": rest_e[1]},
		{"home": top_e, "away": rest_w[1]}, {"home": rest_e[2], "away": rest_w[2]},
	]
	if _better(top_e, top_w):
		pairs = [pairs[2], pairs[3], pairs[0], pairs[1]]
	return pairs


static func _zone_winners(round_id: String, zone: String) -> Array:
	var winners := LeagueAfcSeeds.in_zone(LeagueTieStore.winners(LeagueAfc.ELITE, round_id), zone)
	var places := _places(zone)
	winners.sort_custom(func(a: String, b: String) -> bool:
		return int((places.get(a, {}) as Dictionary).get("position", 99)) \
			< int((places.get(b, {}) as Dictionary).get("position", 99)))
	return winners


static func _places(zone: String) -> Dictionary:
	var out := {}
	for row in LeagueAfcLeaguePhase.table(zone):
		out[str(row["club_id"])] = row
	return out


static func _better(a: String, b: String) -> bool:
	var left: Dictionary = _places(LeagueAfcSeeds.zone_of(a)).get(a, {})
	var right: Dictionary = _places(LeagueAfcSeeds.zone_of(b)).get(b, {})
	for key in ["position", "points", "gd", "gf"]:
		var la := int(left.get(key, 0))
		var rb := int(right.get(key, 0))
		if la != rb:
			return la < rb if key == "position" else la > rb
	return a < b


static func two_final(save: LeagueSave) -> Array:
	var winners := LeagueTieStore.winners(LeagueAfc.TWO, "SF")
	if winners.size() != 2:
		return []
	var west := LeagueAfcSeeds.in_zone(winners, LeagueAfc.WEST)
	var east := LeagueAfcSeeds.in_zone(winners, LeagueAfc.EAST)
	var ordered: Array = west + east if west.size() == 1 and east.size() == 1 else winners
	var rng := LeagueAfcSeeds.rng_for(save, "afc-f|" + LeagueAfc.TWO)
	var host := rng.randi_range(0, 1)
	return [{"home": ordered[host], "away": ordered[1 - host]}]


static func _follow(competition_id: String, round_id: String) -> Array:
	var ids := LeagueAfc.round_ids(competition_id)
	var at := ids.find(round_id)
	if at <= 0:
		return []
	var winners := LeagueTieStore.winners(competition_id, str(ids[at - 1]))
	var out: Array = []
	var i := 0
	while i + 1 < winners.size():
		out.append({"home": winners[i], "away": winners[i + 1]})
		i += 2
	return out


static func install(season: LeagueSeason, competition_id: String, round_id: String,
		pairs: Array) -> bool:
	if pairs.size() < 1:
		return false
	var rule := LeagueAfc.round_rule(competition_id, round_id)
	var position := CompetitionRules.knockout_position(competition_id, round_id)
	LeagueTieStore.install_round(competition_id, round_id, position, pairs, rule, PREFIX,
		LeagueCycles.index_for(season.save, competition_id))
	_zone_dates(competition_id, round_id, pairs, rule)
	season.save.set_status("in_progress")
	return true


static func _zone_dates(competition_id: String, round_id: String, pairs: Array,
		rule: Dictionary) -> void:
	if not rule.get("zone_dates", null) is Dictionary:
		return
	var binds: Array = []
	var base := str(rule.get("date", ""))
	var second := str(rule.get("second_leg", ""))
	for i in range(pairs.size()):
		var zone := str((pairs[i] as Dictionary).get("zone", ""))
		var date := LeagueAfc.zone_date(rule, zone)
		if zone == "" or date == "" or date == base:
			continue
		var id := "%s-%s-%s-%02d-" % [PREFIX, competition_id, round_id, i]
		binds.append([date, id + "1"])
		if int(rule.get("legs", 1)) >= 2 and second != "":
			var shift := FixtureCalendar.days_from(date) - FixtureCalendar.days_from(base)
			binds.append([FixtureCalendar.add_days(second, shift), id + "2"])
	if binds.is_empty():
		return
	PLDatabase.update_many("UPDATE league_fixture SET kickoff = ? WHERE id = ?;", binds)
	FixtureScheduler.settle(LeagueSave.current)
