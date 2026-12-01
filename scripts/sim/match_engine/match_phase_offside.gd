class_name MatchPhaseOffside
extends RefCounted


const MARGIN_BALL := 0.35
const MARGIN_LINE := 0.45

const ID_POSITION := "C-PHASE-07"
const ID_INVOLVEMENT := "C-PHASE-08"
const ID_RESET := "C-PHASE-09"
const ID_RESTART := "C-PHASE-10"
const ID_ONE_WHISTLE := "C-PHASE-11"

const EXEMPT_RESTARTS := ["goal_kick", "throw_in", "corner"]
const INVOLVEMENTS := ["play", "challenge", "sight", "run"]

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []


static func position_of(engine: MatchEngine, team: int, pos: Vector2, ball: Vector2,
		line_ax: float) -> bool:
	var ax: float = engine.attacking_x(team, pos)
	var ax_ball: float = engine.attacking_x(team, ball)
	return ax > ax_ball + MARGIN_BALL and ax > engine.L * 0.5 and ax > line_ax + MARGIN_LINE


static func audit(engine: MatchEngine, scope: String, ctx: Dictionary = {}) -> Array:
	if not MatchPhaseOffside.enabled:
		return []
	var found: Array = []
	match scope:
		"mark":
			found.append_array(_mark(engine, int(ctx.get("kicker", -1))))
		"whistle":
			found.append_array(_whistle(engine, ctx))
		"restart":
			found.append_array(_restart(engine, str(ctx.get("kind", ""))))
		"claim":
			found.append_array(_claim(engine, int(ctx.get("claimant", -1)),
				int(ctx.get("phase_team", -1))))
		"keep":
			found.append_array(_keep(engine, ctx))
		"exempt":
			found.append_array(_exempt(engine, str(ctx.get("kind", "")),
				int(ctx.get("phases", engine.offside_phases))))
	if not found.is_empty():
		_record(found)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "match phase offside breach: %s" % JSON.stringify(found[0]))
	return found


static func _mark(engine: MatchEngine, kicker: int) -> Array:
	var team: int = int(engine.offside_phase_team)
	if team < 0:
		return []
	var defenders: Array = engine.offside_xs(team)
	if defenders.size() < 2:
		return []
	var line_ax := float(defenders[1])
	var found: Array = []
	for q in engine.players:
		if q.team != team or q.id == kicker or q.sent_off or q.is_gk:
			continue
		var expected := position_of(engine, team, q.pos, engine.ball.pos, line_ax)
		if bool(q.offside_flag) != expected:
			found.append(breach(ID_POSITION, "%s flag %s against position %s"
				% [q.name, str(bool(q.offside_flag)), str(expected)]))
	return found


static func _whistle(engine: MatchEngine, ctx: Dictionary) -> Array:
	var found: Array = []
	for q in engine.players:
		if bool(q.offside_flag):
			found.append(breach(ID_ONE_WHISTLE, "%s kept the flag after the whistle" % q.name))
	found.append_array(position_only_whistle(INVOLVEMENTS.has(str(ctx.get("reason", "")))))
	found.append_array(_free_kick(engine, int(ctx.get("player", -1))))
	return found


static func _free_kick(engine: MatchEngine, player_id: int) -> Array:
	var p = engine.by_id.get(player_id, null)
	if p == null:
		return []
	var restart: Dictionary = engine.restart
	var found: Array = []
	if str(restart.get("type", "")) != "free_kick":
		found.append(breach(ID_ONE_WHISTLE, "the whistle left a %s, not one free kick"
			% str(restart.get("type", ""))))
		return found
	if int(restart.get("team", -1)) == int(p.team):
		found.append(breach(ID_ONE_WHISTLE, "the offside free kick went to the offending side %d"
			% int(p.team)))
	if not bool(restart.get("indirect", false)):
		found.append(breach(ID_ONE_WHISTLE, "the offside free kick was not indirect"))
	return found


static func _restart(engine: MatchEngine, kind: String) -> Array:
	var found: Array = []
	for q in engine.players:
		if bool(q.offside_flag):
			found.append(breach(ID_RESTART, "%s kept the flag into the %s" % [q.name, kind]))
	if int(engine.offside_phase_team) >= 0:
		found.append(breach(ID_RESTART, "the %s reopened the offside phase" % kind))
	return found


static func _exempt(engine: MatchEngine, kind: String, phases_before: int) -> Array:
	if not EXEMPT_RESTARTS.has(kind):
		return []
	if int(engine.offside_phases) == phases_before:
		return []
	return [breach(ID_RESTART, "the direct %s opened offside phase %d"
		% [kind, int(engine.offside_phases)])]


static func _keep(engine: MatchEngine, ctx: Dictionary) -> Array:
	var team := int(ctx.get("phase_team", -1))
	if team < 0:
		return []
	var found: Array = []
	if int(engine.offside_phase_team) != team:
		found.append(breach(ID_RESET, "a block or a save reset offside phase %d" % team))
	for raw in ctx.get("flags", []):
		var q = engine.by_id.get(int(raw), null)
		if q == null:
			found.append(breach(ID_RESET, "player %d left the match on a block or a save"
				% int(raw)))
		elif not bool(q.offside_flag):
			found.append(breach(ID_RESET, "%s lost the flag on a block or a save" % q.name))
	return found


static func _claim(engine: MatchEngine, claimant: int, phase_team: int) -> Array:
	var q = engine.by_id.get(claimant, null)
	if q == null:
		return []
	if phase_team < 0:
		return []
	if q.team == phase_team:
		return []
	if int(engine.offside_phase_team) >= 0:
		return [breach(ID_RESET, "%s claimed without resetting the offside phase" % q.name)]
	return []


static func position_only_whistle(flagged_involved: bool) -> Array:
	if flagged_involved:
		return []
	return [breach(ID_INVOLVEMENT, "a whistle fired without defined involvement")]


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func checked_ids() -> Array:
	return [ID_POSITION, ID_INVOLVEMENT, ID_RESET, ID_RESTART, ID_ONE_WHISTLE]


static func _record(found: Array) -> void:
	var known := {}
	for item in _log:
		known["%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]] = true
	for item in found:
		var key := "%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]
		if known.has(key):
			continue
		known[key] = true
		_log.append(item)
	while _log.size() > ConstraintBreaches.CAP:
		_log.pop_front()
