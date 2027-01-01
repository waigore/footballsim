class_name ContinentalStagePipeline
extends RefCounted


func all_ids() -> Array:
	return []


func active_ids(_save: LeagueSave) -> Array:
	return []


func round_ids(_competition_id: String) -> Array:
	return []


func round_rule(_competition_id: String, _round_id: String) -> Dictionary:
	return {}


func has_stage(_competition_id: String, _round_id: String) -> bool:
	return false


func stage_complete(_competition_id: String, _round_id: String) -> bool:
	return false


func drops(_competition_id: String, _round_id: String) -> Array:
	return []


func entrants(_competition_id: String, _round_id: String) -> Array:
	return []


func pump_ids(_season: LeagueSeason) -> Array:
	return all_ids()


func pump_allowed() -> bool:
	return true


func drop_sources(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for source_cid in all_ids():
		var source_id := str(source_cid)
		for source_round in round_ids(source_id):
			var rid := str(source_round)
			for drop in drops(source_id, rid):
				var row: Dictionary = drop
				if str(row.get("to", "")) != competition_id:
					continue
				if str(row.get("round", "")) != round_id:
					continue
				var source := {"competition": source_id, "round": rid}
				if not out.has(source):
					out.append(source)
	return out


func rounds_ready(competition_id: String, round_id: String) -> bool:
	var ids := round_ids(competition_id)
	var at := ids.find(round_id)
	if at > 0:
		var previous := str(ids[at - 1])
		if has_stage(competition_id, previous) \
				and not stage_complete(competition_id, previous):
			return false
	for feeder in (round_rule(competition_id, round_id).get("feeds", []) as Array):
		var feeder_id := str(feeder)
		if not has_stage(competition_id, feeder_id):
			return false
		if not stage_complete(competition_id, feeder_id):
			return false
	return true


func ready(competition_id: String, round_id: String) -> bool:
	if not rounds_ready(competition_id, round_id):
		return false
	for source in drop_sources(competition_id, round_id):
		if not stage_complete(str(source["competition"]), str(source["round"])):
			return false
	return true


func pool_for(_season: LeagueSeason, competition_id: String, round_id: String) -> Array:
	return LeagueContinentalDrops.pool(competition_id, round_id,
		round_rule(competition_id, round_id), entrants(competition_id, round_id))


func draw_round(season: LeagueSeason, competition_id: String, round_id: String) -> bool:
	var pool := pool_for(season, competition_id, round_id)
	if pool.size() < 2:
		return false
	return draw_stage(season, competition_id, round_id, pool)


func draw_stage(_season: LeagueSeason, _competition_id: String, _round_id: String,
		_pool: Array) -> bool:
	return false


func start(season: LeagueSeason) -> void:
	if season == null or season.save == null:
		return
	for cid in active_ids(season.save):
		resume(season, str(cid))


func resume(season: LeagueSeason, competition_id: String) -> void:
	open_first_round(season, competition_id)
	pump(season)


func open_first_round(season: LeagueSeason, competition_id: String) -> void:
	var ids := round_ids(competition_id)
	if ids.is_empty():
		return
	var first := str(ids[0])
	if has_stage(competition_id, first):
		return
	draw_stage(season, competition_id, first, entrants(competition_id, first))


func pump(season: LeagueSeason) -> int:
	if season == null or season.save == null or not pump_allowed():
		return 0
	var drawn := 0
	var moved := true
	while moved:
		moved = false
		for cid in pump_ids(season):
			var competition_id := str(cid)
			for round_id in round_ids(competition_id):
				var rid := str(round_id)
				if has_stage(competition_id, rid) or not ready(competition_id, rid):
					continue
				if draw_round(season, competition_id, rid):
					drawn += 1
					moved = true
	return drawn
