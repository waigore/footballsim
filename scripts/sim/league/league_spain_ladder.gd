class_name LeagueSpainLadder
extends RefCounted


const PRIMERA := "primera_fed_eight"
const SEGUNDA := "segunda_fed_twenty"


static func primera(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == PRIMERA


static func segunda(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == SEGUNDA


static func ladder_format(rules: Dictionary) -> bool:
	return primera(rules) or segunda(rules)


static func is_filial(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) != ""


static func group_seeds(competition_id: String, rules: Dictionary) -> Array:
	var up := int(rules.get("promotion_places", 1))
	var plays := int(rules.get("promotion_playoff_places", 0))
	var out: Array = []
	for group_id in LeagueGroups.groups_of(competition_id):
		var table := LeagueGroups.table(competition_id, str(group_id))
		var taken := 0
		var index := up
		while taken < plays and index < table.size():
			var row: Dictionary = table[index]
			index += 1
			if is_filial(str(row["club_id"])):
				continue
			taken += 1
			out.append({
				"club_id": str(row["club_id"]), "name": str(row["club_name"]),
				"points": int(row["points"]), "group": str(group_id),
				"group_position": int(row["position"]),
			})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		if str(a["group"]) != str(b["group"]):
			return str(a["group"]) < str(b["group"])
		return int(a["group_position"]) < int(b["group_position"]))
	for i in range(out.size()):
		(out[i] as Dictionary)["position"] = i + 1
		(out[i] as Dictionary)["rank"] = i + 1
	return out


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if season == null or season.record == null or season.save == null:
		return {}
	if season.record.fixtures.unplayed() > 0:
		return {}
	if not ladder_format(rules):
		return {}
	var seeds := group_seeds(competition_id, rules)
	if seeds.size() < 2:
		return {}
	var places := maxi(int(rules.get("groups", 1)), 1)
	var alive: Array = seeds.duplicate()
	var rounds: Array = []
	var round_index := 0
	while alive.size() > places and alive.size() >= 2:
		var ties: Array = []
		var winners: Array = []
		var pairings := _pair(alive)
		for i in range(pairings.size()):
			var pair: Array = pairings[i]
			var tie := LeagueTie.aggregate(season, competition_id,
				"%s R%d T%d" % [competition_id, round_index + 1, i + 1],
				pair[0], pair[1], 2)
			ties.append(tie)
			winners.append(LeagueTie.side(seeds, str(tie["winner_club_id"])))
		rounds.append({"name": _round_name(round_index, ties.size()), "ties": ties})
		winners.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["rank"]) < int(b["rank"]))
		alive = winners
		round_index += 1
	if rounds.is_empty():
		return {}
	var promoted: Array = []
	for seed in alive:
		promoted.append(str((seed as Dictionary)["club_id"]))
	var bracket := LeagueTie.bracket(competition_id, str(rules["playoff_format"]), rounds,
		str((alive as Array)[0]["club_id"]) if not alive.is_empty() else "")
	bracket["promoted"] = promoted
	bracket["promoted_clubs"] = _names(promoted)
	return bracket


static func permanence_build(season: LeagueSeason, competition_id: String,
		rules: Dictionary) -> Dictionary:
	if season == null or season.record == null or season.save == null:
		return {}
	if season.record.fixtures.unplayed() > 0:
		return {}
	var slots := int(rules.get("permanence_places", 0))
	if slots <= 0:
		return {}
	var down := int(rules.get("relegation_places", 0))
	var candidates: Array = []
	for group_id in LeagueGroups.groups_of(competition_id):
		var table := LeagueGroups.table(competition_id, str(group_id))
		var place := table.size() - down
		if place < 1 or place > table.size():
			continue
		var row: Dictionary = table[place - 1]
		candidates.append({
			"club_id": str(row["club_id"]), "name": str(row["club_name"]),
			"points": int(row["points"]), "group": str(group_id),
			"group_position": int(row["position"]),
		})
	var participants := maxi(LeagueGroups.groups_of(competition_id).size() - 1, 2)
	if candidates.size() <= participants:
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		if str(a["group"]) != str(b["group"]):
			return str(a["group"]) < str(b["group"])
		return int(a["group_position"]) < int(b["group_position"]))
	var worst: Array = candidates.slice(candidates.size() - participants, candidates.size())
	for i in range(worst.size()):
		(worst[i] as Dictionary)["position"] = i + 1
		(worst[i] as Dictionary)["rank"] = i + 1
	var ties: Array = []
	var relegated: Array = []
	var pairings := _pair(worst)
	for i in range(pairings.size()):
		var pair: Array = pairings[i]
		var tie := LeagueTie.aggregate(season, competition_id,
			"%s PERMANENCE %d" % [competition_id, i + 1], pair[0], pair[1], 2)
		ties.append(tie)
		relegated.append(str(tie["loser_club_id"]))
	return {
		"id": "permanence:" + competition_id,
		"competition": competition_id,
		"name": "%s — PERMANENCE" % LeagueTie.competition_name(competition_id),
		"rounds": [{"name": "PERMANENCE", "ties": ties}],
		"relegated": relegated,
		"relegated_clubs": _names(relegated),
	}


static func permanence_relegations(season: LeagueSeason, competition_id: String) -> Array:
	if season == null or season.save == null:
		return []
	var built := permanence_build(season, competition_id, season.save.rules_for(competition_id))
	return built.get("relegated", []) if not built.is_empty() else []


static func _pair(seeds: Array) -> Array:
	var out: Array = []
	var n := seeds.size()
	var left := 0
	var right := n - 1
	while left < right:
		out.append(LeagueTie.higher(seeds[left], seeds[right]))
		left += 1
		right -= 1
	return out


static func _round_name(index: int, ties: int) -> String:
	if ties == 1:
		return "FINAL"
	if index == 0:
		return "ROUND 1"
	return "ROUND %d" % (index + 1)


static func _names(ids: Array) -> Array:
	var out: Array = []
	for club_id in ids:
		out.append({"club_id": str(club_id), "name": LeagueTie.club_name(str(club_id))})
	return out
