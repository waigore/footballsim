class_name LeagueConmebolKnockout
extends RefCounted


const PREFIX := "conmebol"
const ROUNDS := {
	"LIB": ["R16", "QF", "SF", "F"],
	"SUD": ["KOPO", "R16", "QF", "SF", "F"],
}


static func handles(competition_id: String, round_id: String) -> bool:
	var rounds: Array = ROUNDS.get(competition_id, [])
	return rounds.has(round_id)


static func previous_round(competition_id: String, round_id: String) -> String:
	var ids := LeagueConmebol.round_ids(competition_id)
	var at := ids.find(round_id)
	if at <= 0:
		return ""
	return str(ids[at - 1])


static func pool(competition_id: String, round_id: String) -> Array:
	if round_id == "R16" and competition_id == "LIB":
		return _clubs(_grouped("LIB", 1)) + _clubs(_grouped("LIB", 2))
	if round_id == "R16" and competition_id == "SUD":
		return _clubs(_grouped("SUD", 1)) + LeagueTieStore.winners("SUD", "KOPO")
	if round_id == "KOPO":
		return _clubs(_grouped("SUD", 2)) + _clubs(_grouped("LIB", 3))
	var previous := previous_round(competition_id, round_id)
	if previous == "":
		return []
	return LeagueTieStore.winners(competition_id, previous)


static func place_clubs(competition_id: String, position: int) -> Array:
	return _clubs(_grouped(competition_id, position))


static func draw(season: LeagueSeason, competition_id: String, round_id: String) -> bool:
	if season == null or season.save == null:
		return false
	if not handles(competition_id, round_id):
		return false
	var pairs := pairs_for(season, competition_id, round_id)
	if pairs.is_empty():
		return false
	for raw in pairs:
		var pair: Dictionary = raw
		var home := str(pair.get("home", ""))
		var away := str(pair.get("away", ""))
		if home == "" or away == "" or home == away:
			return false
	var rule := LeagueConmebol.round_rule(competition_id, round_id)
	if rule.is_empty():
		return false
	var position := LeagueConmebol.round_ids(competition_id).find(round_id) + 1
	LeagueTieStore.install_round(competition_id, round_id, position, pairs, rule, PREFIX,
		season.save.season_index())
	season.save.set_status("in_progress")
	return true


static func pairs_for(season: LeagueSeason, competition_id: String, round_id: String) -> Array:
	if competition_id == "LIB" and round_id == "R16":
		return _lib_r16(season)
	if competition_id == "SUD" and round_id == "KOPO":
		return _sud_kopo(season)
	if competition_id == "SUD" and round_id == "R16":
		return _sud_r16(season)
	return _follow(competition_id, round_id)


static func _lib_r16(season: LeagueSeason) -> Array:
	var winners := _grouped("LIB", 1)
	var runners := _grouped("LIB", 2)
	if winners.is_empty() or winners.size() != runners.size():
		return []
	var order := _derange(runners, winners, season.save, "conmebol-lib-r16")
	if order.is_empty():
		return []
	var pairs: Array = []
	for i in range(winners.size()):
		var runner: Dictionary = runners[int(order[i])]
		pairs.append({"home": str(runner["club"]), "away": str((winners[i] as Dictionary)["club"])})
	return pairs


static func _sud_kopo(season: LeagueSeason) -> Array:
	var runners := _grouped("SUD", 2)
	var thirds := _grouped("LIB", 3)
	if runners.is_empty() or runners.size() != thirds.size():
		return []
	var order := _derange(thirds, runners, season.save, "conmebol-sud-kopo")
	if order.is_empty():
		return []
	var pairs: Array = []
	for i in range(runners.size()):
		var third: Dictionary = thirds[int(order[i])]
		pairs.append({"home": str(third["club"]), "away": str((runners[i] as Dictionary)["club"])})
	return pairs


static func _sud_r16(season: LeagueSeason) -> Array:
	var winners := _grouped("SUD", 1)
	var kopo := LeagueTieStore.winners("SUD", "KOPO")
	if winners.is_empty() or winners.size() != kopo.size():
		return []
	var rows: Array = []
	for club in kopo:
		var group := LeagueGroups.group_of("SUD", str(club))
		rows.append({"club": str(club),
			"group": ("SUD:%s" % group) if group != "" else ""})
	var order := _derange(rows, winners, season.save, "conmebol-sud-r16")
	if order.is_empty():
		return []
	var pairs: Array = []
	for i in range(winners.size()):
		var winner: Dictionary = rows[int(order[i])]
		pairs.append({"home": str(winner["club"]), "away": str((winners[i] as Dictionary)["club"])})
	return pairs


static func _follow(competition_id: String, round_id: String) -> Array:
	var previous := previous_round(competition_id, round_id)
	if previous == "":
		return []
	var winners := LeagueTieStore.winners(competition_id, previous)
	if winners.size() < 2:
		return []
	if round_id == "F":
		return [] if winners.size() != 2 else [{"home": winners[0], "away": winners[1]}]
	if winners.size() % 2 != 0:
		return []
	var scores := _scores()
	var pairs: Array = []
	var i := 0
	while i + 1 < winners.size():
		var left := str(winners[i])
		var right := str(winners[i + 1])
		var l_score := float(scores.get(left, 0.0))
		var r_score := float(scores.get(right, 0.0))
		var left_better := l_score > r_score \
			or (is_equal_approx(l_score, r_score) and left < right)
		if left_better:
			pairs.append({"home": right, "away": left})
		else:
			pairs.append({"home": left, "away": right})
		i += 2
	return pairs


static func _grouped(competition_id: String, position: int) -> Array:
	var out: Array = []
	for raw in LeagueGroupFixtures.groups(competition_id):
		var group_id := str(raw)
		var rows := LeagueGroupFixtures.table(competition_id, group_id)
		if rows.size() < position:
			continue
		out.append({"club": str((rows[position - 1] as Dictionary)["club_id"]),
			"group": "%s:%s" % [competition_id, group_id]})
	return out


static func _clubs(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(str((raw as Dictionary).get("club", "")))
	return out


static func _derange(rows: Array, targets: Array, save: LeagueSave, salt: String) -> Array:
	var n := rows.size()
	if n == 0 or targets.size() != n:
		return []
	var base: Array = []
	for i in range(n):
		base.append(i)
	var rng := _rng(save, salt)
	for _attempt in range(120):
		var order := base.duplicate()
		_shuffle(order, rng)
		if _valid(order, rows, targets):
			return order
	for shift in range(1, n):
		var order: Array = []
		for i in range(n):
			order.append((i + shift) % n)
		if _valid(order, rows, targets):
			return order
	return []


static func _valid(order: Array, rows: Array, targets: Array) -> bool:
	for i in range(targets.size()):
		if not _compatible(targets[i] as Dictionary, rows[int(order[i])] as Dictionary):
			return false
	return true


static func _compatible(a: Dictionary, b: Dictionary) -> bool:
	var ga := str(a.get("group", ""))
	var gb := str(b.get("group", ""))
	return ga == "" or gb == "" or ga != gb


static func _shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp


static func _rng(save: LeagueSave, salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var base := 0
	if save != null:
		base = int(str(save.meta.get("seed", "0")))
	rng.seed = base + hash(salt)
	return rng


static func _scores() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT club_id, score FROM conmebol_club_ranking;"):
		out[str(row["club_id"])] = float(row["score"])
	return out
