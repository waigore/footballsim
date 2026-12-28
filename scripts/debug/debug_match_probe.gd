class_name DebugMatchProbe
extends RefCounted


const PLAYER_R := 1.0
const BALL_R := 0.35
const ACTIONS_BEFORE := 30.0
const ACTIONS_AFTER := 2.0
const ACTIONS_MAX := 300
const FRAMES_BEFORE := 15.0
const FRAMES_AFTER := 1.0
const FRAMES_MAX := 160
const SUMMARY_LINES := 20


static func active(game: Node) -> bool:
	return game != null and game.get("engine") != null and DebugScreens.current(game) == "match"


static func pitch_rect(game: Node, rect: Rect2) -> Rect2:
	var inv: Transform2D = game.get_viewport().get_canvas_transform().affine_inverse()
	var a: Vector2 = inv * rect.position
	var b: Vector2 = inv * rect.end
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())


static func affected_pitch(game: Node, rect: Rect2) -> Dictionary:
	var area := pitch_rect(game, rect)
	var eng: Object = game.engine
	var players: Array = []
	for p in eng.players:
		if not p.sent_off and area.grow(PLAYER_R).has_point(p.pos):
			var row := MatchTrace.player_state(p)
			row["name"] = str(p.name)
			players.append(row)
	var out := {"pitch_rect": [MatchTrace.r2(area.position.x), MatchTrace.r2(area.position.y),
		MatchTrace.r2(area.size.x), MatchTrace.r2(area.size.y)], "players": players}
	if area.grow(BALL_R).has_point(eng.ball.pos):
		out["ball"] = {"pos": MatchTrace.v2(eng.ball.pos), "vel": MatchTrace.v2(eng.ball.vel),
			"z": MatchTrace.r2(eng.ball.z), "owner_id": int(eng.ball.owner_id)}
	if area.grow(PLAYER_R).has_point(eng.referee.pos):
		out["referee"] = {"pos": MatchTrace.v2(eng.referee.pos)}
	return out


static func label(game: Node, rect: Rect2) -> String:
	var hit := affected_pitch(game, rect)
	var parts: Array = []
	var count := (hit["players"] as Array).size()
	if count > 0:
		parts.append("%d player%s" % [count, "" if count == 1 else "s"])
	if hit.has("ball"):
		parts.append("ball")
	return ", ".join(parts)


static func regions(vp: Vector2, touch: bool) -> Dictionary:
	return {"scoreboard": HudLayout.scoreboard_rect(vp), "commentary": HudLayout.commentary_rect(vp),
		"sim_chip": HudLayout.sim_chip_rect(vp, touch), "hud_toggle": HudLayout.hud_toggle_rect(vp, touch),
		"camera_pill": HudLayout.camera_pill_rect(vp, touch),
		"controls": HudControlsPage.rect(vp, touch)}


static func affected_hud(game: Node, rect: Rect2) -> Dictionary:
	var scale := maxf(float(game.hud_scale), 0.001)
	var design := Rect2(rect.position / scale, rect.size / scale)
	var hit_regions: Array = []
	var all := regions(game.hud.design_vp(), bool(game.touch))
	for key in all.keys():
		if (all[key] as Rect2).intersects(design):
			hit_regions.append(key)
	var buttons: Array = []
	for b in game.hud.buttons:
		if (b["rect"] as Rect2).intersects(design):
			buttons.append(str(b["id"]))
	return {"regions": hit_regions, "buttons": buttons}


static func live_clock(game: Node) -> float:
	var engine_clock := float(game.engine.clock)
	var replay: Variant = game.get("replay")
	if replay == null or not bool(replay.live):
		return engine_clock
	var held: Dictionary = replay.held
	return float(held.get("clock", engine_clock))


static func replay_info(game: Node) -> Dictionary:
	var replay: Variant = game.get("replay")
	if replay == null:
		return {"active": false}
	return {"active": true, "source": "live_highlight" if bool(replay.live) else "saved_clip",
		"t": MatchTrace.r2(float(replay.t)), "length": MatchTrace.r2(float(replay.length)),
		"display_clock": str(game.engine.display_clock()),
		"live_head_clock": MatchTrace.r2(live_clock(game))}


static func summary(game: Node, trace: DebugMatchTrace) -> Dictionary:
	var eng: Object = game.engine
	var lines := PackedStringArray()
	if trace != null:
		lines = DebugTraceFormat.timeline(trace.actions.slice(
			maxi(0, trace.actions.size() - SUMMARY_LINES)), trace.roster)
	return {"seed": int(eng.seed_value), "home_id": str(eng.teams[0].get("id", "")),
		"away_id": str(eng.teams[1].get("id", "")), "score": (eng.score as Array).duplicate(),
		"clock": MatchTrace.r2(float(eng.clock)), "display_clock": str(eng.display_clock()),
		"phase": str(eng.phase), "paused": game.get("paused") == true,
		"replay": replay_info(game), "timeline": lines}


static func snapshot(game: Node) -> Dictionary:
	var eng: Object = game.engine
	var players: Array = []
	for p in eng.players:
		players.append(MatchTrace.player_state(p))
	var out := summary(game, null)
	out.erase("timeline")
	out["half"] = int(eng.half)
	out["ball"] = {"pos": MatchTrace.v2(eng.ball.pos), "vel": MatchTrace.v2(eng.ball.vel),
		"z": MatchTrace.r2(eng.ball.z), "owner_id": int(eng.ball.owner_id)}
	out["referee"] = {"pos": MatchTrace.v2(eng.referee.pos)}
	out["players"] = players
	out["camera"] = MatchTrace.clean({"offset": game.get_viewport().get_canvas_transform().origin})
	for key in ["restart", "out_state", "live_style", "stats"]:
		out[key] = MatchTrace.clean(eng.get(key))
	return out


static func trace_window(game: Node, trace: DebugMatchTrace) -> Dictionary:
	var anchor := live_clock(game)
	var out := trace.query({"since_clock": anchor - ACTIONS_BEFORE, "until_clock": anchor + ACTIONS_AFTER,
		"limit": ACTIONS_MAX, "include": ["roster", "actions", "timeline"]})
	out["frames"] = trace.frames(anchor - FRAMES_BEFORE, anchor + FRAMES_AFTER, FRAMES_MAX)
	out["snapshot_at_capture"] = snapshot(game)
	var replay: Variant = game.get("replay")
	if replay != null and not bool(replay.live):
		out["clip"] = MatchTrace.clean({"frames": replay.frames, "keys": replay.keys,
			"goal": replay.pack.get("goal", {}), "intent": replay.pack.get("intent", {})})
	return out
