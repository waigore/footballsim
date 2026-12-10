class_name LeagueUefaLeaguePhase
extends RefCounted


static func field(competition_id: String) -> Array:
	return composition(competition_id)["clubs"]


static func composition(competition_id: String) -> Dictionary:
	var direct: Array = []
	for club_id in LeagueUefa.entrants(competition_id, LeagueUefa.LEAGUE_STAGE):
		direct.append(str(club_id))
	var winners: Array = []
	for feeder in _feeder_rounds(competition_id):
		winners.append_array(LeagueTieStore.winners(competition_id, str(feeder)))
	var drops: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, "drop:" + LeagueUefa.LEAGUE_STAGE]):
		drops.append(str(row["member_id"]))
	var clubs := LeagueCupDraw.unique(direct + winners + drops)
	return {"clubs": clubs, "direct": direct, "winners": winners, "drops": drops,
		"need": LeagueUefa.league_clubs(competition_id)}


static func _feeder_rounds(competition_id: String) -> Array:
	var lp := LeagueUefa.round_rule(competition_id, LeagueUefa.LEAGUE_STAGE)
	var out: Array = []
	for feeder in (lp.get("feeds", []) as Array):
		out.append(str(feeder))
	return out


static func draw(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null:
		return false
	var built := composition(competition_id)
	var clubs: Array = built["clubs"]
	var need := int(built["need"])
	if clubs.size() != need:
		return false
	var ranked := _by_rank(season, competition_id, clubs)
	var pots := _pots(ranked, LeagueUefa.pots(competition_id))
	var matches := LeagueUefa.league_matches(competition_id)
	var pairs := _schedule(season, competition_id, pots, matches)
	if pairs.is_empty():
		return false
	_install_table(competition_id, clubs, season.save.season_index())
	_install_fixtures(competition_id, ranked, pairs, matches, season.save.season_index())
	season.save.set_status("in_progress")
	return true


static func _by_rank(season: LeagueSeason, competition_id: String, clubs: Array) -> Array:
	return LeagueUefaPots.ranked(season.save, competition_id,
		season.save.season_index(), clubs)


static func _pots(ranked: Array, count: int) -> Array:
	var pots: Array = []
	var size := int(ceil(float(ranked.size()) / float(maxi(count, 1))))
	for p in range(count):
		var start := p * size
		if start >= ranked.size():
			break
		pots.append(ranked.slice(start, mini(start + size, ranked.size())))
	return pots


static func _schedule(season: LeagueSeason, competition_id: String, pots: Array,
		matches: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(season, competition_id)
	var sized: Array = []
	for pot in pots:
		var pool: Array = (pot as Array).duplicate()
		_shuffle(pool, rng)
		sized.append(pool)
	var pairs: Array = []
	var count := 2
	for p in range(sized.size()):
		pairs.append_array(_cycle_pairs(sized[p], count))
		for q in range(p + 1, sized.size()):
			if not _faces(matches, p, q, sized.size()):
				continue
			pairs.append_array(_bipartite_pairs(sized[p], sized[q], count))
	_repair_associations(pairs)
	return pairs


static func _faces(matches: int, p: int, q: int, pots: int) -> bool:
	if matches >= pots * 2:
		return true
	return q == p + 1 or (p == 0 and q == pots - 1)


static func _cycle_pairs(pool: Array, count: int) -> Array:
	var out: Array = []
	var n := pool.size()
	if n < 3 or count < 2:
		return out
	for i in range(n):
		var j := (i + 1) % n
		var home_first := i % 2 == 0
		out.append({
			"home": str(pool[i]) if home_first else str(pool[j]),
			"away": str(pool[j]) if home_first else str(pool[i]),
		})
	return out


static func _bipartite_pairs(left: Array, right: Array, count: int) -> Array:
	var out: Array = []
	var n := mini(left.size(), right.size())
	for offset in range(1, count + 1):
		for i in range(n):
			var a := str(left[i])
			var b := str(right[(i + offset) % n])
			var home_first := (i + offset) % 2 == 0
			out.append({"home": a if home_first else b, "away": b if home_first else a})
	return out


static func _repair_associations(pairs: Array) -> void:
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var home := str(pair["home"])
		var away := str(pair["away"])
		if LeagueUefa.association_of(home) != LeagueUefa.association_of(away):
			continue
		for j in range(pairs.size()):
			if j == i:
				continue
			var other: Dictionary = pairs[j]
			var a := str(other["home"])
			var b := str(other["away"])
			if LeagueUefa.association_of(home) == LeagueUefa.association_of(a) \
					or LeagueUefa.association_of(away) == LeagueUefa.association_of(b):
				continue
			if _clashes(pairs, i, j, home, b) or _clashes(pairs, i, j, a, away):
				continue
			pairs[i] = {"home": home, "away": b}
			pairs[j] = {"home": a, "away": away}
			break


static func _clashes(pairs: Array, i: int, j: int, a: String, b: String) -> bool:
	for k in range(pairs.size()):
		if k == i or k == j:
			continue
		var row: Dictionary = pairs[k]
		if (str(row["home"]) == a and str(row["away"]) == b) \
				or (str(row["home"]) == b and str(row["away"]) == a):
			return true
	return false


static func _shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = swap


static func _seed(season: LeagueSeason, competition_id: String) -> int:
	var key := "lp|" + competition_id
	var h := 0
	for i in range(key.length()):
		h = int((h * 31 + key.unicode_at(i)) % 2147483647)
	var base := int(season.rng.seed) if season != null else 0
	return base + h


static func _install_table(competition_id: String, clubs: Array, season_index: int) -> void:
	PLDatabase.execute(
		"DELETE FROM league_table WHERE competition_id = ?;", [competition_id])
	var rows: Array = []
	for club_id in clubs:
		rows.append([str(club_id), competition_id, season_index])
	PLDatabase.insert_many("league_table", ["club_id", "competition_id", "season_index"],
		rows, "IGNORE")


static func _install_fixtures(competition_id: String, ranked: Array, pairs: Array,
		matches: int, season_index: int) -> void:
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, LeagueUefa.LEAGUE_STAGE])
	var anchor := str(LeagueUefa.round_rule(competition_id, LeagueUefa.LEAGUE_STAGE).get("date", ""))
	var dates := _matchdays(matches, anchor)
	var per := maxi(int(ceil(float(pairs.size()) / float(maxi(matches, 1)))), 1)
	var rows: Array = []
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var matchday := mini(i / per + 1, matches)
		var date: String = dates[mini(matchday - 1, dates.size() - 1)]
		rows.append(["uefa-%s-lp-%03d" % [competition_id, i], competition_id, matchday, date,
			FixtureCalendar.KICKOFF_TIMES[i % FixtureCalendar.KICKOFF_TIMES.size()],
			str(pair["home"]), str(pair["away"]), "pending", 0, 0,
			LeagueUefa.LEAGUE_STAGE, 0, season_index])
	PLDatabase.insert_many("league_fixture",
		["id", "competition_id", "matchday", "kickoff", "kickoff_time", "home_club_id",
		"away_club_id", "status", "watched", "suggested", "stage", "leg", "season_index"],
		rows, "REPLACE")
	LeagueInterest.note_install()
	LeagueInterest.resync()
	FixtureScheduler.apply(LeagueSave.current)
	FixturesConstraints.scan("fixtures")


static func _matchdays(matches: int, anchor: String) -> Array:
	var out: Array = []
	var day := FixtureCalendar.days_from(anchor if anchor != "" else "2026-09-15")
	for i in range(matches):
		out.append(FixtureCalendar.date_from(day + i * 28))
	return out


static func table(competition_id: String) -> Array:
	return PLRepository.shared().table(competition_id)


static func zone(position: int) -> String:
	if position <= 8:
		return "r16"
	if position <= 24:
		return "kopo"
	return "out"
