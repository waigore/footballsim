class_name MatchCadenceSheet
extends RefCounted


const PRESSURE_RELEASE := 0.50
const PASS_RELIEF_PRESSURE := PRESSURE_RELEASE
const PASS_RELIEF_MARGIN := 0.00
const RECEIPT_PRESSURE := PRESSURE_RELEASE
const RECEIPT_HOLD_CAP := 0.35
const PRESSURE_CONFIRM := 1.30
const PRESSURE_HOLD_CAP := 3.00
const CADENCE_JITTER := MatchAIPlanning.CADENCE_JITTER

var clock := 0.0
var tempo := 0.5
var field_l := MatchPitchSheet.L
var dirs: Array = [1, -1]
var decide_cd: Dictionary = {}
var control_at: Dictionary = {}
var calm: Dictionary = {}
var pressed_at: Dictionary = {}
var rng := RandomNumberGenerator.new()
var players: Array = []
var stats: Array = [
	{"passes": 0, "passes_ok": 0},
	{"passes": 0, "passes_ok": 0},
]
var seed_value := 0

func _init(seed_in: int = 0) -> void:
	seed_value = seed_in
	rng.seed = seed_in

static func pressure_on(pos: Vector2, team: int, roster: Array) -> float:
	var pressure := 0.0
	for q in roster:
		if q.team == team or q.sent_off:
			continue
		var d: float = pos.distance_to(q.pos)
		if d < 6.0:
			pressure += 1.0 - d / 6.0
	return clampf(pressure, 0.0, 2.5)

static func receipt_wait(cadence: float, pressure: float) -> float:
	if pressure >= PRESSURE_RELEASE:
		return minf(cadence, RECEIPT_HOLD_CAP)
	return cadence

static func pass_margin_for(pressure: float, final_third: bool, kind: String) -> float:
	if final_third or kind in ["cross", "through"]:
		return MatchAIPlanning.PASS_FINAL_THIRD_MARGIN
	if pressure >= PRESSURE_RELEASE:
		return PASS_RELIEF_MARGIN
	return MatchAIPlanning.PASS_DRIBBLE_MARGIN

static func hold_into(decide_cd: Dictionary, control_at: Dictionary, calm: Dictionary,
		pressed_at: Dictionary, clock: float, player_id: int, cadence: float,
		pressure: float) -> float:
	control_at[player_id] = clock
	pressed_at.erase(player_id)
	if pressure >= PRESSURE_RELEASE:
		calm.erase(player_id)
	else:
		calm[player_id] = true
	decide_cd[player_id] = clock + receipt_wait(cadence, pressure)
	return float(decide_cd[player_id]) - clock

static func due_check(decide_cd: Dictionary, control_at: Dictionary, calm: Dictionary,
		pressed_at: Dictionary, clock: float, player_id: int, action_t: float,
		pressure: float, cadence: float, rng: RandomNumberGenerator) -> bool:
	if action_t > 0.0:
		return false
	var cd: float = float(decide_cd.get(player_id, 0.0))
	if clock < cd:
		if pressure < PRESSURE_RELEASE:
			pressed_at.erase(player_id)
			return false
		if not calm.has(player_id):
			return false
		if not pressed_at.has(player_id):
			pressed_at[player_id] = clock
		if clock < float(control_at.get(player_id, -1.0e9)) + RECEIPT_HOLD_CAP \
				or clock < float(pressed_at[player_id]) + PRESSURE_CONFIRM:
			return false
	var wait: float = cadence + rng.randf_range(0.0, CADENCE_JITTER)
	if pressure >= PRESSURE_RELEASE:
		wait = minf(wait, PRESSURE_HOLD_CAP)
		calm.erase(player_id)
		pressed_at.erase(player_id)
	else:
		calm[player_id] = true
		pressed_at.erase(player_id)
	decide_cd[player_id] = clock + wait
	control_at[player_id] = clock
	return true

func attacking_x(team: int, pos: Vector2) -> float:
	var dir: int = int(dirs[clampi(team, 0, dirs.size() - 1)])
	return pos.x if dir == 1 else field_l - pos.x

func pressure(p: Variant) -> float:
	return pressure_on(p.pos, int(p.team), players)

func cadence(p: Variant, pressure_in: float) -> float:
	var deep: bool = attacking_x(int(p.team), p.pos) > field_l * 0.62
	return MatchAIPlanning.decide_cadence(tempo, pressure_in, deep,
		MatchAIPlanning.CADENCE_OPEN_SCALE)

func hold_after_receive(p: Variant) -> float:
	var pressure_now := pressure(p)
	return hold_into(decide_cd, control_at, calm, pressed_at, clock, int(p.id),
		cadence(p, pressure_now), pressure_now)

func due(p: Variant) -> bool:
	var pressure_now := pressure(p)
	return due_check(decide_cd, control_at, calm, pressed_at, clock, int(p.id),
		float(p.action_t), pressure_now, cadence(p, pressure_now), rng)

func wait_left(p: Variant) -> float:
	return float(decide_cd.get(int(p.id), clock)) - clock
