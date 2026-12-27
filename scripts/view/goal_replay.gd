class_name GoalReplay
extends RefCounted


const RATE := 1.0

var host = null
var pack: Dictionary = {}
var frames: Array = []
var keys: Array = []
var engine = null
var bound: Dictionary = {}
var t := 0.0
var length := 0.0
var goal_shown := false
var on_done := Callable()
var live := false
var held: Dictionary = {}


static func open(host_in, clip: Dictionary, done := Callable()) -> GoalReplay:
	var surface := "match:goal-replay"
	QueryMeter.begin(surface)
	var replay := _open(host_in, clip, done)
	QueryMeter.end(surface)
	return replay


static func _open(host_in: Object, clip: Dictionary, done := Callable()) -> GoalReplay:
	if clip.is_empty() or host_in == null:
		return null
	var replay := GoalReplay.new()
	replay.host = host_in
	replay.pack = clip
	replay.frames = clip.get("frames", [])
	replay.keys = clip.get("keys", [])
	replay.on_done = done
	if replay.frames.size() < 2:
		return null
	replay.length = float(replay.frames[replay.frames.size() - 1].get("t", 0.0))
	host_in.home_id = str(clip.get("home", host_in.home_id))
	host_in.away_id = str(clip.get("away", host_in.away_id))
	var stored_sides: Dictionary = clip.get("sides", {})
	if "narrative_context" in host_in:
		host_in.narrative_context = {}
	if "billing" in host_in and host_in.billing is MatchBilling:
		(host_in.billing as MatchBilling).set_meta(&"narrative", {})
	host_in.new_match(int(clip.get("seed", host_in.seeded)), stored_sides)
	host_in.result_recorded = true
	host_in.paused = false
	host_in.mode = "highlights"
	host_in.fast_mode = false
	host_in.replay_banner = 9.9
	replay.engine = host_in.engine
	for player in replay.engine.players:
		replay.bound[str(player.key)] = player
	replay.apply(true)
	return replay


static func open_live(host_in: Object, clip: Dictionary, done := Callable()) -> GoalReplay:
	var surface := "match:goal-replay"
	QueryMeter.begin(surface)
	var replay := _open_live(host_in, clip, done)
	QueryMeter.end(surface)
	return replay


static func _open_live(host_in: Object, clip: Dictionary, done := Callable()) -> GoalReplay:
	if clip.is_empty() or host_in == null or host_in.engine == null:
		return null
	var replay := GoalReplay.new()
	replay.host = host_in
	replay.pack = clip
	replay.frames = clip.get("frames", [])
	replay.keys = clip.get("keys", [])
	replay.on_done = done
	if replay.frames.size() < 2:
		return null
	replay.length = float(replay.frames[replay.frames.size() - 1].get("t", 0.0))
	replay.engine = host_in.engine
	replay.live = true
	replay.hold()
	for player in replay.engine.players:
		replay.bound[str(player.key)] = player
	host_in.replay_banner = 2.2
	replay.apply(true)
	return replay


func hold() -> void:
	if engine == null:
		return
	var poses: Array = []
	for player in engine.players:
		poses.append({
			"pos": player.pos, "target": player.target, "vel": player.vel,
			"facing": player.facing, "celebrate": player.celebrate,
		})
	held = {
		"poses": poses, "clock": engine.clock, "half": engine.half, "phase": engine.phase,
		"score": engine.score.duplicate(), "events": engine.events.duplicate(true),
		"ball": {"pos": engine.ball.pos, "vel": engine.ball.vel, "z": engine.ball.z,
			"alpha": engine.ball.alpha, "owner_id": engine.ball.owner_id},
		"ref": {"pos": engine.referee.pos, "facing": engine.referee.facing},
	}


func release() -> void:
	if held.is_empty() or engine == null:
		return
	var poses: Array = held["poses"]
	for i in range(mini(poses.size(), engine.players.size())):
		var player = engine.players[i]
		var pose: Dictionary = poses[i]
		player.pos = pose["pos"]
		player.target = pose["target"]
		player.vel = pose["vel"]
		player.facing = pose["facing"]
		player.celebrate = pose["celebrate"]
	var ball: Dictionary = held["ball"]
	engine.ball.pos = ball["pos"]
	engine.ball.vel = ball["vel"]
	engine.ball.z = ball["z"]
	engine.ball.alpha = float(ball.get("alpha", 1.0))
	engine.ball.owner_id = ball["owner_id"]
	var ref: Dictionary = held["ref"]
	engine.referee.pos = ref["pos"]
	engine.referee.facing = ref["facing"]
	engine.clock = held["clock"]
	engine.half = held["half"]
	engine.phase = held["phase"]
	engine.score = (held["score"] as Array).duplicate()
	engine.teams[0]["score"] = engine.score[0]
	engine.teams[1]["score"] = engine.score[1]
	engine.events = held["events"]
	held = {}


func step(delta: float) -> bool:
	if host == null or engine == null:
		return true
	if not bool(host.paused):
		t += delta * maxf(float(host.speed), 0.25) * RATE
	apply(false)
	if t >= length:
		finish(true)
		return true
	return false


func finish(notify: bool = true) -> void:
	if host != null:
		host.replay_banner = 0.0
	if live:
		release()
		live = false
		if host != null:
			host.in_highlight = false
			host.highlight_until = -1.0
			if host.actors != null:
				host.actors.ball_trail.clear()
			if host.mode != "full":
				host.fast_mode = true
	var done := on_done
	on_done = Callable()
	engine = null
	if notify and done.is_valid():
		done.call()


func apply(first: bool) -> void:
	if engine == null:
		return
	var sample := _sample_frame()
	var a: Dictionary = sample["a"]
	var pose: Dictionary = sample["pose"]
	var dt: float = sample["dt"]
	_apply_players(a, pose, dt, first)
	var bp := _apply_ball(pose, dt)
	_apply_clock(a)
	_apply_goal(a, first)
	_apply_referee(pose, bp)


func _sample_frame() -> Dictionary:
	var at := _frame_index(t)
	var a: Dictionary = frames[at]
	var b: Dictionary = frames[mini(at + 1, frames.size() - 1)]
	var span := maxf(float(b.get("t", 0.0)) - float(a.get("t", 0.0)), 0.001)
	var alpha := clampf((t - float(a.get("t", 0.0))) / span, 0.0, 1.0)
	var pose := GoalHighlight.blend(a, b, alpha)
	return {"a": a, "pose": pose, "dt": maxf(span, 0.001)}


func _apply_players(a: Dictionary, pose: Dictionary, dt: float, first: bool) -> void:
	var flat: Array = pose.get("p", [])
	var scored := int(a.get("g", 0)) == 1
	var scoring_team := 0 if str(pack.get("club_id", "")) == str(pack.get("home", "")) else 1
	for i in range(keys.size()):
		var player = bound.get(str(keys[i]), null)
		if player == null:
			continue
		var pos: Vector2 = player.pos
		if i * 2 + 1 < flat.size():
			pos = Vector2(float(flat[i * 2]), float(flat[i * 2 + 1]))
		var vel: Vector2 = (pos - player.pos) / dt
		player.pos = pos
		player.target = pos
		player.vel = Vector2.ZERO if first else vel
		if vel.length() > 0.35:
			player.facing = vel.normalized()
		player.celebrate = 1.0 if scored and player.team == scoring_team else 0.0


func _apply_ball(pose: Dictionary, dt: float) -> Vector2:
	var ball: Array = pose.get("b", [0.0, 0.0, 0.0])
	var bp := Vector2(float(ball[0]), float(ball[1]))
	engine.ball.vel = (bp - engine.ball.pos) / dt
	engine.ball.pos = bp
	engine.ball.z = float(ball[2])
	engine.ball.alpha = clampf(float(ball[3]), 0.0, 1.0) if ball.size() >= 4 else 1.0
	engine.ball.owner_id = -1
	return bp


func _apply_clock(a: Dictionary) -> void:
	engine.clock = float(a.get("c", engine.clock))
	engine.half = 1 if engine.clock < 2700.0 else 2
	engine.phase = "play"
	if live and held.has("score"):
		set_score(int(held["score"][0]), int(held["score"][1]))
		return
	set_score(int(a["s"][0]) if a.has("s") else 0, int(a["s"][1]) if a.has("s") else 0)


func _apply_goal(a: Dictionary, first: bool) -> void:
	if first:
		host.actors.ball_trail.clear()
	if int(a.get("g", 0)) == 1 and not goal_shown:
		goal_shown = true
		_show_line(a)


func _apply_referee(pose: Dictionary, bp: Vector2) -> void:
	var ref: Array = pose.get("r", [])
	var margin: float = MatchEngine.OFFICIAL_MARGIN
	if ref.size() >= 4:
		engine.referee.pos = Vector2(
			clampf(float(ref[0]), margin, MatchEngine.L - margin),
			clampf(float(ref[1]), margin, MatchEngine.W - margin))
		var facing := Vector2(float(ref[2]), float(ref[3]))
		if facing.length() > 0.01:
			engine.referee.facing = facing.normalized()
		engine.referee.vel = Vector2.ZERO
		return
	if ref.size() >= 2:
		engine.referee.pos = Vector2(
			clampf(float(ref[0]), margin, MatchEngine.L - margin),
			clampf(float(ref[1]), margin, MatchEngine.W - margin))
		engine.referee.vel = Vector2.ZERO
		engine.referee.facing = (bp - engine.referee.pos).normalized() \
			if bp.distance_to(engine.referee.pos) > 0.05 else engine.referee.facing
		return
	engine.referee.pos = engine.referee.pos.lerp(bp + Vector2(-9.0, 7.0), 0.12)
	engine.referee.facing = (bp - engine.referee.pos).normalized()


func set_score(home: int, away: int) -> void:
	engine.score = [home, away]
	engine.teams[0]["score"] = home
	engine.teams[1]["score"] = away


func _show_line(frame: Dictionary) -> void:
	if live:
		return
	var text := str(pack.get("commentary", ""))
	if text == "":
		text = "%s — %s" % [str(pack.get("scorer", "")), str(pack.get("minute", ""))]
	engine.events = [{
		"id": 1, "type": "goal", "text": text, "team": -1, "player": str(pack.get("scorer", "")),
		"player_id": -1, "minute": int(pack.get("minute", 0)), "clock": float(frame.get("c", 0.0)),
		"pos": Vector2.ZERO,
	}]


func _frame_index(at_seconds: float) -> int:
	var lo := 0
	var hi := frames.size() - 1
	while lo < hi:
		var mid := int((lo + hi + 1) / 2)
		if float(frames[mid].get("t", 0.0)) <= at_seconds:
			lo = mid
		else:
			hi = mid - 1
	return lo
