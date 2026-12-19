class_name TestMatchEnvelope
extends RefCounted


static func settle_watch(record: LeagueRecord, engine_seed: int, home: String, away: String,
		date: String, matchday: int, competition_id: String = "", settle_seed: int = -1,
		fixture_id: String = "") -> Dictionary:
	var eng := MatchEngine.new(engine_seed, home, away)
	eng.verbose = false
	eng.tick()
	var hurt = null
	var booked = null
	for p in eng.players:
		if int(p.team) != 0:
			continue
		if hurt == null:
			hurt = p
		elif booked == null:
			booked = p
			break
	if hurt == null or booked == null:
		return {"found": false}
	hurt.injured = true
	booked.yellow = 2
	LeagueSettle.watch(record, eng, [], engine_seed if settle_seed < 0 else settle_seed,
		date, matchday, competition_id, fixture_id)
	return {
		"found": true,
		"home_club": str(eng.teams[0]["id"]),
		"away_club": str(eng.teams[1]["id"]),
		"hurt_id": str(hurt.key),
		"booked_id": str(booked.key),
	}


static func injury_outcome(engine_seed: int, home: String, away: String) -> Dictionary:
	var eng := MatchEngine.new(engine_seed, home, away)
	eng.verbose = false
	var hurt = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			hurt = p
			break
	if hurt == null:
		return {"found": false}
	var player_id := int(hurt.id)
	eng._injure(hurt)
	return {
		"found": true,
		"injured": bool(hurt.injured),
		"sent_off": bool(hurt.sent_off),
		"still_named": eng.by_id.has(player_id),
	}
