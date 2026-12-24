class_name LeagueCupDraw
extends RefCounted


static func settle(season: LeagueSeason, competition_id: String, round_id: String,
		pool: Array) -> Array:
	var rule := LeagueCup.round_rule(competition_id, round_id)
	var ids := unique(pool)
	if competition_id == "TSK":
		var fixed := _tsk_semis(season, round_id, ids)
		if not fixed.is_empty():
			return fixed
	if competition_id == "DBP" and round_id == "R2":
		return _danish_separation(season, competition_id, round_id, ids)
	if bool(rule.get("seeded", false)):
		return _seeded(season, competition_id, round_id, ids)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(season, competition_id, round_id)
	_shuffle(ids, rng)
	var pairs: Array = []
	if bool(rule.get("regional", false)):
		var north: Array = []
		var south: Array = []
		for club_id in ids:
			if LeagueCup.region_of(str(club_id)) == "north":
				north.append(str(club_id))
			else:
				south.append(str(club_id))
		_balance(north, south)
		pairs.append_array(_pair(competition_id, round_id, north))
		pairs.append_array(_pair(competition_id, round_id, south))
	else:
		pairs = _pair(competition_id, round_id, ids)
	if competition_id == "GFC" and round_id == "SF":
		_orient_greek_semis(season, pairs)
	return pairs


static func _danish_separation(season: LeagueSeason, competition_id: String,
		round_id: String, ids: Array) -> Array:
	var dsl := {}
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ?;", ["DSL"]):
		dsl[str(row["id"])] = true
	var top: Array = []
	var other: Array = []
	for club_id in ids:
		if dsl.has(str(club_id)):
			top.append(str(club_id))
		else:
			other.append(str(club_id))
	if top.size() > other.size():
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(season, competition_id, round_id)
	_shuffle(top, rng)
	_shuffle(other, rng)
	var pairs: Array = []
	for i in range(top.size()):
		pairs.append(_host_pair(competition_id, round_id, str(top[i]), str(other[i])))
	var tail: Array = other.slice(top.size())
	pairs.append_array(_pair(competition_id, round_id, tail))
	return pairs


static func _tsk_semis(season: LeagueSeason, round_id: String, ids: Array) -> Array:
	if round_id != "SF" or ids.size() != 4:
		return []
	var live := _tsk_live_semis(season, round_id, ids)
	if not live.is_empty():
		return live
	var pinned: Variant = LeagueCup.rules("TSK").get("semi_finals", [])
	if pinned is Array and (pinned as Array).size() == 2:
		var pairs: Array = []
		var used := {}
		var pinned_ok := true
		for raw in (pinned as Array):
			var pair: Array = raw
			if pair.size() != 2:
				pinned_ok = false
				break
			var first := str(pair[0])
			var second := str(pair[1])
			if not ids.has(first) or not ids.has(second) or used.has(first) or used.has(second):
				pinned_ok = false
				break
			used[first] = true
			used[second] = true
			pairs.append(_host_pair("TSK", round_id, first, second))
		if pinned_ok and pairs.size() == 2 and used.size() == 4:
			return pairs
	return []


static func _tsk_live_semis(season: LeagueSeason, round_id: String, ids: Array) -> Array:
	if season == null or season.save == null:
		return []
	var entries := LeagueCupPools.reading(season.save, "TSK")
	var labels: Array = ["TSL 1ST", "TSL 2ND", "TK WINNER", "TK RUNNER-UP"]
	var slots: Array = []
	for label in labels:
		var found := ""
		for club_id in ids:
			var source := str((entries.get(str(club_id), {}) as Dictionary).get("source", ""))
			if source.begins_with(str(label)):
				found = str(club_id)
				break
		if found == "" or slots.has(found):
			return []
		slots.append(found)
	return [
		_host_pair("TSK", round_id, str(slots[0]), str(slots[3])),
		_host_pair("TSK", round_id, str(slots[2]), str(slots[1])),
	]


static func _host_pair(competition_id: String, round_id: String, a: String, b: String) -> Dictionary:
	var order := LeagueCup.host_order(competition_id, round_id, a, b)
	return {"home": str(order[0]), "away": str(order[1])}


static func unique(pool: Array) -> Array:
	var seen := {}
	var out: Array = []
	for club_id in pool:
		var key := str(club_id)
		if key == "" or seen.has(key):
			continue
		seen[key] = true
		out.append(key)
	return out


static func _seeded(season: LeagueSeason, competition_id: String, round_id: String,
		ids: Array) -> Array:
	var order := _seed_order(season, ids)
	var pairs: Array = []
	var i := 0
	var j := order.size() - 1
	while i < j:
		var high := str(order[i])
		var low := str(order[j])
		var host := LeagueCup.host_order(competition_id, round_id, high, low)
		pairs.append({"home": str(host[0]), "away": str(host[1])})
		i += 1
		j -= 1
	return pairs


static func _seed_order(season: LeagueSeason, ids: Array) -> Array:
	var played := -1
	if season != null and season.save != null:
		played = season.save.season_index() - 1
	var rank := {}
	var pos := 0
	for league_id in ["LP1", "LP2"]:
		for row in SeasonArchive.table(played, league_id):
			var club := str(row["club_id"])
			if not rank.has(club):
				rank[club] = pos
				pos += 1
	var out: Array = []
	for club_id in ids:
		out.append(str(club_id))
	out.sort_custom(func(a, b):
		return int(rank.get(a, 9999)) < int(rank.get(b, 9999))
	)
	return out


static func _seed(season: LeagueSeason, competition_id: String, round_id: String) -> int:
	var key := "%s|%s" % [competition_id, round_id]
	var h := 0
	for i in range(key.length()):
		h = int((h * 31 + key.unicode_at(i)) % 2147483647)
	var base := 0
	if season != null:
		base = int(season.rng.seed)
	return base + h


static func _shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = swap


static func _balance(north: Array, south: Array) -> void:
	if north.size() % 2 == 1 and south.size() > 1:
		north.append(south.pop_back())
	elif south.size() % 2 == 1 and north.size() > 1:
		south.append(north.pop_back())


static func _pair(competition_id: String, round_id: String, ids: Array) -> Array:
	var pairs: Array = []
	var i := 0
	while i + 1 < ids.size():
		var a := str(ids[i])
		var b := str(ids[i + 1])
		var order := LeagueCup.host_order(competition_id, round_id, a, b)
		pairs.append({"home": str(order[0]), "away": str(order[1])})
		i += 2
	return pairs


static func _orient_greek_semis(season: LeagueSeason, pairs: Array) -> void:
	if season == null or season.save == null or season.record == null or pairs.is_empty():
		return
	var ids: Array = []
	for pair in pairs:
		ids.append(str((pair as Dictionary)["home"]))
		ids.append(str((pair as Dictionary)["away"]))
	var ranks := _greek_seed_ranks(season, ids)
	for pair in pairs:
		var row: Dictionary = pair
		var home := str(row["home"])
		var away := str(row["away"])
		if int(ranks.get(home, 0)) < int(ranks.get(away, 0)):
			row["home"] = away
			row["away"] = home


static func _greek_seed_ranks(season: LeagueSeason, ids: Array) -> Dictionary:
	var country := str(PLRepository.shared().competition("GFC").get("country", ""))
	var chain := LeagueTiers.chain(country)
	var archive := {}
	var archive_cursor := 0
	for league_id in chain:
		for row in SeasonArchive.table(season.save.season_index() - 1, str(league_id)):
			var club := str(row["club_id"])
			if club == "" or archive.has(club):
				continue
			archive[club] = archive_cursor
			archive_cursor += 1
	var live := {}
	var cursor := 0
	for league_id in chain:
		for row in season.record.standings.table(str(league_id)):
			var club := str(row.get("club_id", ""))
			if club == "" or live.has(club):
				continue
			live[club] = cursor
			cursor += 1
	var ranks := {}
	for club_id in ids:
		var key := str(club_id)
		ranks[key] = int(archive.get(key, live.get(key, 999)))
	return ranks
