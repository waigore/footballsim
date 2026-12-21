class_name DebugMatchTrace
extends RefCounted


const ACTION_CAP := 1000
const FRAME_CAP := 600
const BALL_FLOATS := 8
const PLAYER_FLOATS := 6
const DEFAULT_WINDOW := 15.0
const DEFAULT_LIMIT := 200

var engine: Object = null
var meta := {}
var roster := {}
var actions: Array = []
var frame_count := 0
var frame_head := 0
var slots := 0
var last_tick := -1
var ticks := PackedInt32Array()
var clocks := PackedFloat32Array()
var phases := PackedStringArray()
var floats := PackedFloat32Array()
var ints := PackedInt32Array()
var states := PackedStringArray()


func follow(e: Object) -> void:
	if e == engine:
		return
	release()
	engine = e
	if e == null:
		return
	meta = MatchTrace.meta(e)
	roster = MatchTrace.roster(e)
	_allocate((e.players as Array).size())
	e.trace_enabled = true
	e.trace_fired.connect(_on_entry)
	e.trace_frame.connect(_on_frame)


func release() -> void:
	if engine != null:
		engine.trace_enabled = false
		if engine.trace_fired.is_connected(_on_entry):
			engine.trace_fired.disconnect(_on_entry)
		if engine.trace_frame.is_connected(_on_frame):
			engine.trace_frame.disconnect(_on_frame)
	engine = null
	meta = {}
	roster = {}
	actions.clear()
	frame_count = 0
	frame_head = 0
	last_tick = -1


func _allocate(count: int) -> void:
	slots = count
	ticks.resize(FRAME_CAP)
	clocks.resize(FRAME_CAP)
	phases.resize(FRAME_CAP)
	floats.resize(FRAME_CAP * (BALL_FLOATS + slots * PLAYER_FLOATS))
	ints.resize(FRAME_CAP * (1 + slots))
	states.resize(FRAME_CAP * slots)


func _on_entry(entry: Dictionary) -> void:
	actions.append(entry)
	if actions.size() > ACTION_CAP:
		actions.pop_front()


func _on_frame(tick: int) -> void:
	if tick == last_tick or engine == null:
		return
	last_tick = tick
	var slot := frame_head
	frame_head = (frame_head + 1) % FRAME_CAP
	frame_count = mini(frame_count + 1, FRAME_CAP)
	ticks[slot] = tick
	clocks[slot] = float(engine.clock)
	phases[slot] = str(engine.phase)
	var ball: Variant = engine.ball
	var f := slot * (BALL_FLOATS + slots * PLAYER_FLOATS)
	var ref: Vector2 = engine.referee.pos
	for v in [ball.pos.x, ball.pos.y, ball.z, ball.vel.x, ball.vel.y, ball.vz, ref.x, ref.y]:
		floats[f] = v
		f += 1
	var n := slot * (1 + slots)
	ints[n] = int(ball.owner_id)
	var players: Array = engine.players
	for i in range(mini(slots, players.size())):
		var p: Variant = players[i]
		ints[n + 1 + i] = int(p.id)
		states[slot * slots + i] = str(p.state)
		for v in [p.pos.x, p.pos.y, p.vel.x, p.vel.y, p.target.x, p.target.y]:
			floats[f] = v
			f += 1


func frame_slots() -> Array:
	var out: Array = []
	var start := (frame_head - frame_count + FRAME_CAP) % FRAME_CAP
	for k in range(frame_count):
		out.append((start + k) % FRAME_CAP)
	return out


func frame_at(slot: int) -> Dictionary:
	var f := slot * (BALL_FLOATS + slots * PLAYER_FLOATS)
	var n := slot * (1 + slots)
	var ball: Array = []
	for k in range(6):
		ball.append(MatchTrace.r2(floats[f + k]))
	ball.append(ints[n])
	var players := {}
	for i in range(slots):
		var base := f + BALL_FLOATS + i * PLAYER_FLOATS
		var row: Array = []
		for k in range(PLAYER_FLOATS):
			row.append(MatchTrace.r2(floats[base + k]))
		row.append(states[slot * slots + i])
		players[str(ints[n + 1 + i])] = row
	return {"sim_tick": ticks[slot], "clock": MatchTrace.r2(clocks[slot]), "phase": phases[slot],
		"ball": ball, "ref": [MatchTrace.r2(floats[f + 6]), MatchTrace.r2(floats[f + 7])],
		"players": players}


func frames(since_clock: float = -INF, until_clock: float = INF, limit: int = FRAME_CAP) -> Array:
	var out: Array = []
	for slot in frame_slots():
		var clock := float(clocks[slot])
		if clock >= since_clock and clock <= until_clock:
			out.append(frame_at(slot))
	return out.slice(maxi(0, out.size() - limit))


func head_clock() -> float:
	return float(engine.clock) if engine != null else 0.0


func query(opts: Dictionary = {}) -> Dictionary:
	var window := float(opts.get("window", DEFAULT_WINDOW))
	var until := float(opts.get("until_clock", head_clock()))
	var since := float(opts.get("since_clock", until - window))
	var since_tick := int(opts.get("since_tick", -1))
	var until_tick := int(opts.get("until_tick", 1 << 30))
	var types: Array = opts.get("types", [])
	var player := int(opts.get("player_id", -1))
	var include: Array = opts.get("include", ["actions", "timeline"])
	var picked: Array = []
	for entry in actions:
		if not _keeps(entry, since, until, since_tick, until_tick, types, player):
			continue
		picked.append(entry)
	picked = picked.slice(maxi(0, picked.size() - int(opts.get("limit", DEFAULT_LIMIT))))
	var out := {"meta": meta, "since_clock": MatchTrace.r2(since),
		"until_clock": MatchTrace.r2(until)}
	if include.has("roster"):
		out["roster"] = roster
	if include.has("actions"):
		out["actions"] = picked
	if include.has("timeline"):
		out["timeline"] = DebugTraceFormat.timeline(picked, roster)
	if include.has("frames"):
		out["frames"] = frames(since, until)
	return out


func _keeps(entry: Dictionary, since: float, until: float, since_tick: int, until_tick: int,
		types: Array, player: int) -> bool:
	var clock := float(entry.get("clock", 0.0))
	var tick := int(entry.get("sim_tick", 0))
	if clock < since or clock > until or tick < since_tick or tick > until_tick:
		return false
	if not types.is_empty() and not types.has(str(entry.get("kind", ""))):
		return false
	return player < 0 or int(entry.get("player", -1)) == player


func export_all() -> Dictionary:
	return {"meta": meta, "roster": roster, "actions": actions.duplicate(),
		"timeline": DebugTraceFormat.timeline(actions, roster), "frames": frames()}
