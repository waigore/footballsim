class_name MatchMovementConstraints
extends ConstraintDomain


const DEFERRED := ["C-MOVE-05", "C-MOVE-06", "C-MOVE-07", "C-MOVE-08", "C-MOVE-09", "C-MOVE-10"]
const SCOPES := ["open"]
const DOMAIN := "match_movement"

const ID_LINES := "C-MOVE-01"
const ID_RUN_BUDGET := "C-MOVE-02"
const ID_REST_DEFENCE := "C-MOVE-03"
const ID_OFFSIDE_COMMIT := "C-MOVE-04"

const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const ATTACK_THIRD := 0.66
const RUN_BUDGET := 3
const REST_DEFENCE_FLOOR := 2
const BEHIND_MARGIN := 1.0
const ONSIDE_MARGIN := 0.5
const LINE_MIN_GAP := 0.02
const PROACTIVE_KINDS := ["behind", "check", "overlap", "box_crash"]

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []
static var _last: Dictionary = {}


static func audit(engine: MatchEngine, scope: String) -> Dictionary:
	if not enabled:
		return _skip(scope)
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var report := _finish(scope, check(record(engine)))
	_last = report
	return report


static func audit_last() -> Dictionary:
	return _last


static func record(engine: MatchEngine) -> Dictionary:
	var teams: Dictionary = {}
	for t in range(2):
		teams[t] = _team_record(engine, t)
	return {"teams": teams}


static func _team_record(engine: MatchEngine, t: int) -> Dictionary:
	var bodies: Array = []
	var runners: Array = []
	var line_xs: Array = []
	for p in engine.players:
		if p.team != t or p.sent_off or p.is_gk:
			continue
		var run_kind := str(p.get("run_kind"))
		if run_kind in PROACTIVE_KINDS:
			var line: float = engine.L * 0.85
			if engine.offside_xs(t).size() >= 2:
				line = float(engine.offside_xs(t)[1])
			runners.append({"id": int(p.id), "kind": run_kind,
				"onside": engine.attacking_x(t, p.run_to) <= line + ONSIDE_MARGIN})
		line_xs.append(float(p.base.x))
		bodies.append({
			"id": int(p.id), "role": str(p.role), "depth": engine.attacking_x(t, p.target),
		})
	var ball_depth: float = engine.attacking_x(t, engine.ball.pos)
	return {
		"line_xs": line_xs,
		"bodies": bodies,
		"ball_depth": ball_depth,
		"runners": runners,
		"attacking": int(engine.possession_team) == t,
	}


static func line_groups(line_xs: Array) -> Array:
	var rows: Array = line_xs.duplicate()
	rows.sort()
	if rows.size() <= 1:
		return rows
	var cuts: Array = [rows.size()]
	for i in range(0, rows.size()):
		cuts.append(i)
	var gaps: Array = []
	for i in range(1, rows.size()):
		gaps.append(float(rows[i]) - float(rows[i - 1]))
	var order: Array = []
	for i in gaps.size():
		order.append(i)
	order.sort_custom(func(a, b): return float(gaps[a]) > float(gaps[b]))
	var want: int = mini(2, gaps.size())
	var chosen: Array = []
	for i in want:
		chosen.append(int(order[i]))
	chosen.sort()
	var groups: Array = []
	var start := 0
	for cut in chosen:
		groups.append(rows.slice(start, cut + 1))
		start = cut + 1
	groups.append(rows.slice(start, rows.size()))
	return groups


static func check(rec: Dictionary) -> Array:
	var found: Array = []
	var teams: Dictionary = rec.get("teams", {})
	for t in teams.keys():
		var body: Dictionary = teams[t]
		found.append_array(_lines(t, body))
		found.append_array(_runners(t, body))
		found.append_array(_rest_defence(t, body))
	return found


static func _lines(t: int, body: Dictionary) -> Array:
	var groups: Array = line_groups(body.get("line_xs", []))
	var outfield: int = (body.get("bodies", []) as Array).size()
	if outfield == 0:
		return []
	for i in range(1, groups.size()):
		var previous: Array = groups[i - 1]
		var current: Array = groups[i]
		if previous.is_empty() or current.is_empty():
			return [breach(ID_LINES, "team %d formed an empty formation line" % t)]
		var gap: float = float(current[0]) - float(previous[previous.size() - 1])
		if gap < LINE_MIN_GAP:
			return [breach(ID_LINES, "team %d split a formation line with no gap" % t)]
	if groups.size() < 2:
		return [breach(ID_LINES, "team %d collapsed its formation into one line" % t)]
	return []


static func _runners(t: int, body: Dictionary) -> Array:
	var found: Array = []
	var runners: Array = body.get("runners", [])
	if runners.size() > RUN_BUDGET:
		found.append(breach(ID_RUN_BUDGET, "team %d committed %d proactive runners, not %d"
			% [t, runners.size(), RUN_BUDGET]))
	for raw in runners:
		var run: Dictionary = raw
		if not bool(run.get("onside", true)):
			found.append(breach(ID_OFFSIDE_COMMIT,
				"team %d committed %s run by %s offside"
				% [t, str(run.get("kind", "")), str(run.get("id", ""))]))
	return found


static func _rest_defence(t: int, body: Dictionary) -> Array:
	if not bool(body.get("attacking", false)):
		return []
	var ball_depth: float = float(body.get("ball_depth", 0.0))
	if ball_depth < FIELD_LENGTH * ATTACK_THIRD:
		return []
	var behind := 0
	for raw in body.get("bodies", []):
		var item: Dictionary = raw
		if str(item.get("role", "")) == "GK":
			continue
		if float(item.get("depth", 0.0)) < ball_depth - BEHIND_MARGIN:
			behind += 1
	if behind < REST_DEFENCE_FLOOR:
		return [breach(ID_REST_DEFENCE,
			"team %d kept %d bodies behind an attacking-third ball, not %d"
			% [t, behind, REST_DEFENCE_FLOOR])]
	return []


static func from_overrides(overrides: Dictionary) -> Dictionary:
	var t: int = int(overrides.get("team", 0))
	var bodies: Array = []
	var line_xs: Array = []
	for raw in overrides.get("bodies", []):
		var item: Dictionary = raw
		bodies.append({"id": int(item.get("id", 0)),
			"role": str(item.get("role", "CM")), "depth": float(item.get("depth", 0.0))})
		line_xs.append(float(item.get("base_x", 0.5)))
	var runners: Array = []
	for raw in overrides.get("runners", []):
		var run: Dictionary = raw
		runners.append({"id": int(run.get("id", 0)),
			"kind": str(run.get("kind", "behind")), "onside": bool(run.get("onside", true))})
	var team: Dictionary = {
		"line_xs": line_xs, "bodies": bodies,
		"ball_depth": float(overrides.get("ball_depth", 0.0)),
		"runners": runners,
		"attacking": bool(overrides.get("attacking", false)),
	}
	return {"teams": {t: team}}

static func audit_record(rec: Dictionary) -> Dictionary:
	return _finish("open", check(rec))


static func checked_ids() -> Array:
	return [ID_LINES, ID_RUN_BUDGET, ID_REST_DEFENCE, ID_OFFSIDE_COMMIT]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("match_movement")


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _skip(scope: String) -> Dictionary:
	return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
		"checked": 0, "deferred": 0, "total": 0}


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "match movement constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())


static func _record(found: Array) -> void:
	_log = ConstraintRegistry.merge(_log, found)
