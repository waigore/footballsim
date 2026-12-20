class_name LeagueHighlights
extends RefCounted


static func store_auto(record: LeagueRecord, save_seed: int, fixture_id: String,
		events: Array, home: String, away: String) -> void:
	if record == null:
		return
	var orders := goal_rows(events)
	var score := [0, 0]
	var rows: Array = []
	for i in range(orders.size()):
		var e: Dictionary = orders[i]
		if str(e.get("club_id", "")) == home:
			score[0] += 1
		else:
			score[1] += 1
		rows.append(_generated_row(save_seed, fixture_id, e, i, [int(score[0]), int(score[1])],
			home, away, 0))
	record.clips.add(rows)


static func goal_rows(events: Array) -> Array:
	var ordered: Array = []
	for i in range(events.size()):
		var e: Dictionary = events[i]
		if str(e.get("kind", "")) != "goal":
			continue
		ordered.append({"i": i, "e": e})
	ordered.sort_custom(func(a, b):
		var ma := int((a["e"] as Dictionary).get("minute", 0))
		var mb := int((b["e"] as Dictionary).get("minute", 0))
		if ma != mb:
			return ma < mb
		return int(a["i"]) < int(b["i"]))
	var out: Array = []
	for item in ordered:
		out.append(item["e"])
	return out


static func store_watch(record: LeagueRecord, save_seed: int, fixture_id: String,
		captured: Array, home: String, away: String) -> void:
	if record == null or fixture_id == "":
		return
	var score := [0, 0]
	var used := {}
	var rows: Array = []
	var goals: Array = []
	for e in record.report.events(fixture_id):
		if str(e.get("kind", "")) == "goal":
			goals.append(e)
	for i in range(goals.size()):
		var e: Dictionary = goals[i]
		if str(e.get("club_id", "")) == home:
			score[0] += 1
		else:
			score[1] += 1
		var event_id := int(e.get("id", 0))
		var picked := _match_capture(captured, used, int(e.get("minute", 0)), str(e.get("player_id", "")))
		if picked.is_empty():
			rows.append(_generated_row(save_seed, fixture_id, e, i, [int(score[0]), int(score[1])],
				home, away, event_id))
			continue
		var row := _captured_row(picked, fixture_id, e, i, [int(score[0]), int(score[1])])
		row["match_event_id"] = event_id
		rows.append(row)
	record.clips.add(rows)


static func pack(clips: LeagueClips, fixture_id: String, goal_index: int) -> Dictionary:
	if clips == null:
		return {}
	var row := clips.clip_row(fixture_id, goal_index)
	if row.is_empty():
		return {}
	var bytes = row.get("bytes", PackedByteArray())
	if bytes is PackedByteArray and not (bytes as PackedByteArray).is_empty():
		var stored := GoalHighlight.unpack(bytes)
		if not stored.is_empty():
			return stored
	if str(row.get("source", "auto")) != "auto":
		return {}
	var drawn := _draw(clips, row)
	if drawn.is_empty():
		return {}
	clips.store_pack(fixture_id, goal_index, drawn, GoalHighlight.VERSION)
	return GoalHighlight.unpack(drawn)


static func cached(clips: LeagueClips, fixture_id: String, goal_index: int) -> bool:
	if clips == null:
		return false
	var row := clips.clip_row(fixture_id, goal_index)
	if row.is_empty():
		return false
	var bytes = row.get("bytes", PackedByteArray())
	if not (bytes is PackedByteArray) or (bytes as PackedByteArray).is_empty():
		return false
	return not GoalHighlight.unpack(bytes).is_empty()


static func begin_build(clips: LeagueClips, fixture_id: String, goal_index: int) -> Object:
	if clips == null:
		return null
	var row := clips.clip_row(fixture_id, goal_index)
	if row.is_empty() or str(row.get("source", "auto")) != "auto":
		return null
	var recipe := _prepare(clips, row)
	if recipe.is_empty():
		return null
	var build := GoalClipBuild.new()
	build.begin(GoalHighlight.request_of(recipe["fields"]), recipe["sides"], int(recipe["seed"]))
	return build


static func finish_build(clips: LeagueClips, fixture_id: String, goal_index: int,
		build: Object) -> bool:
	if clips == null:
		return false
	var row := clips.clip_row(fixture_id, goal_index)
	if row.is_empty() or build == null or str(row.get("source", "auto")) != "auto":
		return false
	var recipe := _prepare(clips, row)
	if recipe.is_empty():
		return false
	var request := GoalHighlight.request_of(recipe["fields"])
	var clip := GoalHighlight.assemble(recipe["fields"], recipe["sides"], int(recipe["seed"]),
		build.result())
	ConstraintOracles.after("clip_draw", {"pack": clip, "request": request})
	var bytes := GoalHighlight.pack(clip)
	if bytes.is_empty():
		return false
	clips.store_pack(fixture_id, goal_index, bytes, GoalHighlight.VERSION)
	return true


static func _draw(clips: LeagueClips, row: Dictionary) -> PackedByteArray:
	var recipe := _prepare(clips, row)
	if recipe.is_empty():
		return PackedByteArray()
	var request := GoalHighlight.request_of(recipe["fields"])
	var clip := GoalHighlight.build(recipe["fields"], recipe["sides"], int(recipe["seed"]))
	ConstraintOracles.after("clip_draw", {"pack": clip, "request": request})
	return GoalHighlight.pack(clip)


static func _prepare(clips: LeagueClips, row: Dictionary) -> Dictionary:
	var fixture_id := str(row.get("fixture_id", ""))
	var index := int(row.get("goal_index", 0))
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	if fixture_id == "" or home == "" or away == "":
		return {}
	var club := str(row.get("club_id", home))
	var fields := {
		"fixture_id": fixture_id, "goal_index": index,
		"minute": int(row.get("minute", 0)), "home": home, "away": away, "club_id": club,
		"player_id": str(row.get("scorer_id", "")),
		"player_name": str(row.get("scorer_name", "")),
		"assist_id": str(row.get("assist_id", "")),
		"assist_name": str(row.get("assist_name", "")),
		"club_short": short_name(club),
		"opp_short": short_name(away if club == home else home),
		"score_after": clips.score_after(fixture_id, index, home),
		"source": str(row.get("source", "auto")),
		"commentary": str(row.get("commentary", "")),
		"penalty": int(row.get("penalty", 0)) == 1,
		"own_goal": int(row.get("own_goal", 0)) == 1,
	}
	var sides := {
		"home": LineupSelection.pick(TeamData.get_team(home)),
		"away": LineupSelection.pick(TeamData.get_team(away)),
	}
	var seed := GoalHighlight.seed_for(clips.save_seed(), fixture_id, index)
	return {"fields": fields, "sides": sides, "seed": seed}


static func _match_capture(captured: Array, used: Dictionary, minute: int, scorer_id: String) -> Dictionary:
	for i in range(captured.size()):
		if used.has(i):
			continue
		var pack: Dictionary = captured[i]
		if int(pack.get("minute", -1)) != minute:
			continue
		if str(pack.get("scorer_id", "")) != scorer_id:
			continue
		used[i] = true
		return pack
	for i in range(captured.size()):
		if not used.has(i):
			used[i] = true
			return captured[i]
	return {}

static func _captured_row(pack: Dictionary, fixture_id: String, event: Dictionary,
		index: int, score_after: Array) -> Dictionary:
	var clip := pack.duplicate(true)
	clip["fixture_id"] = fixture_id
	clip["goal_index"] = index
	clip["score"] = [int(score_after[0]), int(score_after[1])]
	var commentary := str(clip.get("commentary", ""))
	if commentary == "":
		var src := {
			"home": str(clip.get("home", "")), "away": str(clip.get("away", "")),
			"scorer_id": str(clip.get("scorer_id", "")), "scorer": str(clip.get("scorer", "")),
			"assist_id": str(clip.get("assist_id", "")),
			"assist_name": str(clip.get("assist", clip.get("assist_name", ""))),
		}
		commentary = GoalHighlight.commentary(_goal_fields(src, event, fixture_id, index,
			score_after), int(clip.get("seed", 0)))
		clip["commentary"] = commentary
	return {
		"fixture_id": fixture_id, "goal_index": index, "match_event_id": 0,
		"minute": int(clip.get("minute", event.get("minute", 0))),
		"club_id": str(clip.get("club_id", event.get("club_id", ""))),
		"scorer_id": str(clip.get("scorer_id", event.get("player_id", ""))),
		"scorer_name": str(clip.get("scorer", event.get("player_name", ""))),
		"assist_id": str(clip.get("assist_id", "")),
		"assist_name": str(clip.get("assist", "")),
		"commentary": commentary, "source": "watch",
		"penalty": bool(event.get("penalty", false)),
		"own_goal": bool(event.get("own_goal", false)),
		"codec": str(clip.get("codec", GoalHighlight.CODEC)),
		"version": int(clip.get("version", GoalHighlight.VERSION)),
		"home_club_id": str(clip.get("home", "")), "away_club_id": str(clip.get("away", "")),
		"bytes": GoalHighlight.pack(clip),
	}


static func _generated_row(save_seed: int, fixture_id: String, event: Dictionary,
		index: int, score_after: Array, home: String, away: String,
		event_id: int) -> Dictionary:
	var seed := GoalHighlight.seed_for(save_seed, fixture_id, index)
	var fields := _goal_fields({
		"home": home, "away": away, "scorer_id": str(event.get("player_id", "")),
		"scorer": str(event.get("player_name", event.get("detail", ""))),
		"assist_id": str(event.get("assist_id", "")),
		"assist_name": str(event.get("assist_name", "")),
	}, event, fixture_id, index, score_after)
	fields["seed"] = seed
	fields["source"] = "auto"
	fields["commentary"] = GoalHighlight.commentary(fields, seed)
	return {
		"fixture_id": fixture_id, "goal_index": index, "match_event_id": event_id,
		"minute": int(fields["minute"]), "club_id": str(fields["club_id"]),
		"scorer_id": str(fields["player_id"]), "scorer_name": str(fields["player_name"]),
		"assist_id": str(fields["assist_id"]), "assist_name": str(fields["assist_name"]),
		"commentary": str(fields["commentary"]), "source": "auto",
		"penalty": bool(fields.get("penalty", false)),
		"own_goal": bool(fields.get("own_goal", false)),
		"codec": GoalHighlight.CODEC, "version": GoalHighlight.VERSION,
		"home_club_id": home, "away_club_id": away,
		"bytes": PackedByteArray(),
	}


static func _goal_fields(source: Dictionary, event: Dictionary, fixture_id: String,
		index: int, score_after: Array) -> Dictionary:
	var home := str(source.get("home", ""))
	var away := str(source.get("away", ""))
	var club := str(event.get("club_id", source.get("club_id", home)))
	var other := away if club == home else home
	return {
		"fixture_id": fixture_id, "goal_index": index,
		"minute": int(event.get("minute", source.get("minute", 0))),
		"home": home, "away": away, "club_id": club,
		"player_id": str(source.get("scorer_id", event.get("player_id", ""))),
		"player_name": str(source.get("scorer", event.get("player_name", ""))),
		"assist_id": str(source.get("assist_id", event.get("assist_id", ""))),
		"assist_name": str(source.get("assist_name", event.get("assist_name", ""))),
		"penalty": bool(event.get("penalty", source.get("penalty", false))),
		"own_goal": bool(event.get("own_goal", source.get("own_goal", false))),
		"club_short": short_name(club), "opp_short": short_name(other),
		"score_after": [int(score_after[0]), int(score_after[1])],
	}


static func short_name(club_id: String) -> String:
	if club_id == "":
		return ""
	var team := TeamData.get_team(club_id)
	return str(team.get("short", club_id))


static func engine_events(engine, fixture_id: String) -> Array:
	var rows: Array = []
	for e in engine.report_log:
		var kind := str(e.get("type", ""))
		var key := str(e.get("player_key", ""))
		var name := str(e.get("player", ""))
		var card := str(e.get("card", ""))
		var p = engine.by_id.get(int(e.get("player_id", -1)), null)
		if key == "" and p != null:
			key = str(p.key)
			name = str(p.name)
		if key == "" and kind == "card":
			continue
		if card == "" and p != null:
			card = "red" if p.red else "yellow"
		var mapped := "goal"
		if kind == "card":
			mapped = "red" if card == "red" else "yellow"
		var club_id := str(engine.teams[int(e.get("team", 0))]["id"])
		var minute := int(e.get("minute", 0))
		rows.append({
			"fixture_id": fixture_id,
			"minute": minute,
			"kind": mapped,
			"player_id": key,
			"club_id": club_id,
			"detail": name,
			"own_goal": bool(e.get("own_goal", false)),
			"penalty": bool(e.get("penalty", false)),
		})
		if mapped != "goal":
			continue
		var helper := str(e.get("assist_key", ""))
		if helper == "" or helper == key:
			continue
		rows.append({
			"fixture_id": fixture_id,
			"minute": minute,
			"kind": "assist",
			"player_id": helper,
			"club_id": club_id,
			"detail": str(e.get("assist_name", "")),
		})
	return rows
