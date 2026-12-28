class_name LeagueItalyLadder
extends RefCounted


const FORMAT := "serie_c_twelve"


static func format(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == FORMAT


static func group_seeds(season: LeagueSeason, competition_id: String, rules: Dictionary,
		parent_tiers: Dictionary = {}) -> Array:
	var ordered: Array = []
	if season == null or season.save == null:
		return ordered
	if parent_tiers.is_empty():
		parent_tiers = LeagueItalyPyramid.base_parent_tiers(season, season.save.actives)
	var up := int(rules.get("promotion_places", 1))
	var places := int(rules.get("promotion_playoff_places", 4))
	for raw in LeagueItalyPyramid.group_eligible(season, competition_id, rules, parent_tiers):
		var seed: Dictionary = raw
		var slot := int(seed["slot"])
		if slot >= up and slot < up + places:
			ordered.append(seed)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["slot"]) != int(b["slot"]):
			return int(a["slot"]) < int(b["slot"])
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		var gd_a := int(a["gf"]) - int(a["ga"])
		var gd_b := int(b["gf"]) - int(b["ga"])
		if gd_a != gd_b:
			return gd_a > gd_b
		if int(a["gf"]) != int(b["gf"]):
			return int(a["gf"]) > int(b["gf"])
		if str(a["group"]) != str(b["group"]):
			return str(a["group"]) < str(b["group"])
		return str(a["club_id"]) < str(b["club_id"])
	)
	for i in range(ordered.size()):
		var seed: Dictionary = ordered[i]
		seed["position"] = i + 1
		seed["rank"] = i + 1
	return ordered


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary,
		parent_tiers: Dictionary = {}) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	if season.record.fixtures.unplayed() > 0 or not format(rules):
		return {}
	if parent_tiers.is_empty():
		parent_tiers = LeagueItalyPyramid.base_parent_tiers(season, season.save.actives)
	var seeds := group_seeds(season, competition_id, rules, parent_tiers)
	if seeds.size() < 12:
		return {}
	var byes: Array = seeds.slice(0, 4)
	var rest: Array = seeds.slice(4, 12)
	var round1: Array = []
	var winners: Array = []
	for i in range(4):
		var high: Dictionary = rest[i]
		var low: Dictionary = rest[7 - i]
		var tie := LeagueTie.aggregate(season, competition_id,
			"ROUND 1 %d" % (i + 1), high, low, 2)
		round1.append(tie)
		winners.append(LeagueTie.side(seeds, str(tie["winner_club_id"])))
	var qf_ties := _round(season, competition_id, "QUARTER-FINAL",
		_ordered(byes + winners))
	var sf_ties := _round(season, competition_id, "SEMI-FINAL",
		_ordered(_winners(seeds, qf_ties)))
	var final_in := _ordered(_winners(seeds, sf_ties))
	var final_tie := LeagueTie.aggregate(season, competition_id, "FINAL",
		final_in[0], final_in[1], 2)
	var rounds := [
		{"name": "ROUND 1", "ties": round1},
		{"name": "QUARTER-FINALS", "ties": qf_ties},
		{"name": "SEMI-FINALS", "ties": sf_ties},
		{"name": "FINAL", "ties": [final_tie]},
	]
	var winner := str(final_tie["winner_club_id"])
	var bracket := LeagueTie.bracket(competition_id, FORMAT, rounds, winner)
	bracket["promoted"] = [winner]
	return bracket


static func _ordered(seeds: Array) -> Array:
	var out: Array = seeds.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["position"]) < int(b["position"])
	)
	return out


static func _round(season: LeagueSeason, competition_id: String, prefix: String,
		seeds: Array) -> Array:
	var ties: Array = []
	var count := seeds.size()
	for i in range(count / 2):
		var high: Dictionary = seeds[i]
		var low: Dictionary = seeds[count - 1 - i]
		ties.append(LeagueTie.aggregate(season, competition_id,
			"%s %d" % [prefix, i + 1], high, low, 2))
	return ties


static func _winners(seeds: Array, ties: Array) -> Array:
	var out: Array = []
	for raw in ties:
		var tie: Dictionary = raw
		out.append(LeagueTie.side(seeds, str(tie["winner_club_id"])))
	return out


static func playouts(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null or season.record == null:
		return out
	if season.record.fixtures.unplayed() > 0 or not season.save.actives.has("SC3"):
		return out
	var rules := season.save.rules_for("SC3")
	var down := int(rules.get("relegation_places", 0))
	var playout := int(rules.get("playout_places", 0))
	if playout < 2:
		return out
	for group in LeagueGroups.groups_of("SC3"):
		var table := LeagueGroups.table("SC3", str(group))
		var first := table.size() - down - playout
		if first < 0:
			continue
		for i in range(playout / 2):
			var high: Dictionary = table[first + i]
			var low: Dictionary = table[table.size() - down - 1 - i]
			out.append(_playout(season, str(group), i, high, low))
	return out


static func _playout(season: LeagueSeason, group: String, index: int,
		high: Dictionary, low: Dictionary) -> Dictionary:
	var high_id := str(high["club_id"])
	var low_id := str(low["club_id"])
	var key := "serie_c_playout|%s|%d|%s|%s" % [group, index, high_id, low_id]
	var seed := int(season.rng.seed) + LeagueTie.hash_key(key)
	var conditions := LeagueTie.conditions(season, key)
	var legs: Array = []
	var high_goals := 0
	var low_goals := 0
	for leg in range(2):
		var high_home := leg == 1
		var home: String = high_id if high_home else low_id
		var away: String = low_id if high_home else high_id
		var score := LeagueTie.ninety(seed + 2063 + leg * 883, home, away, conditions)
		legs.append({
			"leg": leg + 1, "home": home, "away": away,
			"home_name": LeagueTie.club_name(home),
			"away_name": LeagueTie.club_name(away),
			"home_goals": score.x, "away_goals": score.y,
		})
		high_goals += score.x if high_home else score.y
		low_goals += score.y if high_home else score.x
	var survivor: String = high_id if high_goals >= low_goals else low_id
	var relegated: String = low_id if survivor == high_id else high_id
	var decided: String = "aggregate" if high_goals != low_goals else "higher place"
	return {
		"id": "playout:SC3:%s:%d" % [group, index],
		"competition": "SC3",
		"group": group,
		"name": "%s — PLAY-OUT" % LeagueTie.competition_name("SC3"),
		"high_club_id": high_id,
		"high_club": str(high["club_name"]),
		"high_position": int(high["position"]),
		"low_club_id": low_id,
		"low_club": str(low["club_name"]),
		"low_position": int(low["position"]),
		"legs": legs,
		"high_goals": high_goals,
		"low_goals": low_goals,
		"decided_by": decided,
		"winner_club_id": survivor,
		"winner_club": LeagueTie.club_name(survivor),
		"relegated_club_id": relegated,
		"relegated_club": LeagueTie.club_name(relegated),
		"relegated_position": int(low["position"]) if relegated == low_id \
			else int(high["position"]),
		"text": "%s %d – %d %s — %s %s" % [
			str(high["club_name"]), high_goals, low_goals, str(low["club_name"]),
			LeagueTie.club_name(relegated), "relegated",
		],
	}
