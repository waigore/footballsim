class_name LeagueConmebolKnockout
extends RefCounted


const PREFIX := "conmebol"
const WINNERS_PLACES := 1
const RUNNERS_UP_PLACES := 2
const THIRD_PLACES := 3


static func pairs_for(season: LeagueSeason, competition_id: String, round_id: String) -> Array:
	if competition_id == "LIB" and round_id == "R16":
		return _lib_r16(season)
	if competition_id == "SUD" and round_id == "KOPO":
		return _sud_kopo(season)
	if competition_id == "SUD" and round_id == "R16":
		return _sud_r16(season)
	return _follow(competition_id, round_id)


static func _lib_r16(season: LeagueSeason) -> Array:
	var winners := _group_places("LIB", WINNERS_PLACES)
	var runners := _group_places("LIB", RUNNERS_UP_PLACES)
	return _paired(season, runners, winners, "conmebol-r16|LIB")


static func _sud_kopo(season: LeagueSeason) -> Array:
	var runners := _group_places("SUD", RUNNERS_UP_PLACES)
	var thirds := _lib_thirds()
	return _paired(season, _shuffled(season, thirds, "conmebol-kopo|SUD"), runners,
		"conmebol-kopo-pair|SUD")


static func _sud_r16(season: LeagueSeason) -> Array:
	var winners := _group_places("SUD", WINNERS_PLACES)
	var through := LeagueTieStore.winners("SUD", "KOPO")
	return _paired(season, _shuffled(season, through, "conmebol-r16|SUD"), winners,
		"conmebol-r16-pair|SUD")


static func _paired(season: LeagueSeason, lower: Array, seeded: Array, label: String) -> Array:
	if lower.size() < 2 or lower.size() != seeded.size():
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(label, season)
	var order := _derangement(lower.size(), rng)
	var out: Array = []
	for i in range(lower.size()):
		out.append({"home": str(lower[int(order[i])]), "away": str(seeded[i])})
	return out


static func _group_places(competition_id: String, place: int) -> Array:
	var out: Array = []
	for group_id in LeagueGroupFixtures.groups(competition_id):
		var rows := LeagueGroupFixtures.table(competition_id, str(group_id))
		if rows.size() < place:
			return []
		out.append(str((rows[place - 1] as Dictionary)["club_id"]))
	return out


static func _lib_thirds() -> Array:
	if not LeagueConmebol.stage_complete("LIB", LeagueConmebol.GROUP_STAGE):
		return []
	return _group_places("LIB", THIRD_PLACES)


static func _follow(competition_id: String, round_id: String) -> Array:
	var ids := LeagueConmebol.round_ids(competition_id)
	var at := ids.find(round_id)
	if at <= 0 or str(ids[at - 1]) == LeagueConmebol.GROUP_STAGE:
		return []
	var winners := LeagueTieStore.winners(competition_id, str(ids[at - 1]))
	var out: Array = []
	var i := 0
	while i + 1 < winners.size():
		out.append({"home": winners[i], "away": winners[i + 1]})
		i += 2
	return out


static func _shuffled(season: LeagueSeason, ids: Array, label: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(label, season)
	var out := ids.duplicate()
	_shuffle(out, rng)
	return out


static func _derangement(n: int, rng: RandomNumberGenerator) -> Array:
	var base: Array = []
	for i in range(n):
		base.append(i)
	for _attempt in range(200):
		var order := base.duplicate()
		_shuffle(order, rng)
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


static func _shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp


static func _seed(label: String, season: LeagueSeason) -> int:
	var save := season.save if season != null else null
	var base := 0
	if save != null:
		base = int(str(save.meta.get("seed", "0")))
	return base + hash(label)


static func install(season: LeagueSeason, competition_id: String, round_id: String,
		pairs: Array) -> bool:
	if pairs.is_empty():
		return false
	var rule := LeagueConmebol.round_rule(competition_id, round_id)
	var position := LeagueConmebol.round_ids(competition_id).find(round_id) + 1
	LeagueTieStore.install_round(competition_id, round_id, position, pairs, rule, PREFIX,
		season.save.season_index())
	season.save.set_status("in_progress")
	return true
