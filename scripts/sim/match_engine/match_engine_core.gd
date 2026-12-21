extends RefCounted


signal event_fired(e: Dictionary)
signal ball_kicked(strength: float)
signal trace_fired(entry: Dictionary)
signal trace_frame(tick: int)

const L := MatchPitchSheet.L
const W := MatchPitchSheet.W
const GOAL_W := MatchPitchSheet.GOAL_W
const GOAL_H := MatchPitchSheet.GOAL_H
const GOAL_D := MatchPitchSheet.GOAL_D
const BOX_D := MatchPitchSheet.BOX_D
const BOX_W := MatchPitchSheet.BOX_W
const SIX_D := MatchPitchSheet.SIX_D
const SIX_W := MatchPitchSheet.SIX_W
const PEN_D := MatchPitchSheet.PEN_D
const CENTER := MatchPitchSheet.CENTER
const DT := 1.0 / 60.0
const OUT_RUNOFF_M := 3.0
const OUT_STOP_SPEED := 0.05
const OUT_PLAYER_STEP := 0.75

const FAST_FORWARD_TICKS := 60 * 60 * 200


const REF_TRAIL := 12.0
const REF_SIDE := 6.5
const REF_JOG := 7.6
const REF_SPRINT := 8.8
const OFFICIAL_MARGIN := 3.0


const HANDBALL_P := 0.055
const KEEPER_FEET_GUARD := 2.0


const SUB_WINDOWS := 3
const SUB_LIMIT := 5

var rng = RandomNumberGenerator.new()
var home_team := 0
var home_advantage := 0.05
var neutral_venue := false
var venue_name := ""
var condition_weather := "clear"
var condition_home := 1.0
var condition_away := 1.0
var condition_total := 1.0
var condition_pass_sigma := 1.0
var condition_shot_sigma := 1.0
var condition_speed := 1.0
var team_finishing_mean := [50.0, 50.0]
var condition_parry := 0.0
var seed_value = 4242
var squad_sides: Dictionary = {}
var directed := false
var clip_ai := false
var clip_guard := -1
var keeper_feet_guard_id := -1
var keeper_feet_guard_until := -1.0
var duel_state: Dictionary = {}
var recovery_until: Dictionary = {}
var recovery_breaches := 0

var teams: Array = []
var players: Array = []
var appeared: Array = []
var by_id: Dictionary = {}
var ball = MatchBall.new()
var referee = MatchOfficial.new()
var referee_name: String = TeamData.REFEREE
var brain = null
var manager = null
var live_style: Array = [{}, {}]
var shape_pass: Dictionary = {}
var pressing: Array = [{"id": -1, "since": -1.0}, {"id": -1, "since": -1.0}]
var stoppage_seq := 0

var clock = 0.0
var half = 1
var phase = "play"
var phase_audit: Dictionary = {}
var goal_line_audit: Dictionary = {}
var woodwork_audit: Dictionary = {}
var restart: Dictionary = {}
var restart_timer = 0.0
var out_of_play := false
var out_state: Dictionary = {}

var added: Array = [-1.0, -1.0, 0.0, 0.0]


var decider: MatchDeciderSheet = MatchDeciderSheet.new()
var requires_winner: bool:
	get:
		return decider.requires_winner
	set(value):
		decider.requires_winner = value
var bench_rules: Dictionary = {}
var et_grant_done: bool:
	get:
		return decider.et_grant_done
	set(value):
		decider.et_grant_done = value

var winner: int:
	get:
		return decider.winner
	set(value):
		decider.winner = value
var kickoff_team = 0
var possession_team = 0
var possession_loose = true
var score: Array = [0, 0]
var stats: Array = []
var events: Array = []
var ev_seq = 0
var sim_tick = 0
var goal_timer = 0.0
var last_goal: Dictionary = {}
var finished = false
var abandoned := false
var abandon_side := -1
var abandon_reason := ""
var abandon_count: Array = []
var abandon_live: Array = []
var _sub_short_at_kickoff := false
var half_break_timer = 0.0
var momentum: Array = [0.0, 0.0]
var last_pass_time = 0.0
var flash = 0.0
var stoppage_events = 0
var second_half_jitter := 0.0
var injury_timer := 45.0
var commentary_key = 0
var verbose := false
var trace_enabled := false
var trace_seq := 0
var record_trails := true
var shot_buckets := {}
var gk_debug := []


var penalty_awarded_period := false
var penalty_taken_period := false
var period_extension := false
var period_extension_added := 0.0
var end_of_period_kick := false
var period_completion := ""
var period_penalty_take_clock := -1.0
var period_penalty_team := -1
var period_penalty_taker_id := -1
var period_goal_by_taker := false
var kickoff_after_period_goal := false
var taker_second_touch := false
var penalty_double_pending := false

var penalty_live := false
var penalty_live_taker_id := -1
var penalty_live_team := -1


func _trace(kind: String, fields: Dictionary) -> void:
	trace_seq += 1
	trace_fired.emit(MatchTrace.entry(self, kind, fields))


func _period_added() -> float:
	return float(added[clampi(half - 1, 0, 3)])


func _period_limit() -> float:
	match half:
		1:
			return 2700.0 + float(added[0])
		2:
			return 5400.0 + float(added[1])
		3:
			return 6300.0 + float(added[2])
	return 7200.0 + float(added[3])


func penalty_taker_score(p: MatchPlayer) -> float:
	return float(p.attr["sho"]) * 1.4 + float(p.attr["ovr"])


func _penalty_touch_by(p: MatchPlayer) -> bool:
	if not penalty_live or p == null:
		return false
	if p.id != penalty_live_taker_id:
		penalty_live = false
		return false
	penalty_live = false
	taker_second_touch = true
	penalty_double_pending = true
	p.has_ball = false
	ball.owner_id = -1
	ball.vel = Vector2.ZERO
	ball.vz = 0.0
	ball.z = 0.0
	return true


func _note_touch(p: MatchPlayer) -> void:
	if p == null:
		return
	if penalty_live and p.id != penalty_live_taker_id:
		penalty_live = false
	var team: int = clampi(int(p.team), 0, 1)
	ball.last_touch_id = p.id
	ball.last_touch_team = team
	ball.last_touch_fair = true
	ball.fair_touch_id = p.id
	ball.fair_touch_team = team
	ball.last_touch_time = clock
	ball.shot_save_p = -1.0
	ball.shot_branch = ""
	(ball.last_touch_by_team as Array)[team] = p.id
	(ball.last_touch_time_by_team as Array)[team] = clock
	if clock < float(recovery_until.get(p.id, -1.0)) - MatchContact.LOCKOUT_EPS:
		recovery_breaches += 1
	if phase == "play" and not out_of_play:
		_note_duel_touch(p)


func _note_duel_touch(p: MatchPlayer) -> void:
	if directed:
		return
	var a: int = int(duel_state.get("a", -1))
	var b: int = int(duel_state.get("b", -1))
	var team: int = int(duel_state.get("team", -1))
	if a >= 0 and p.id != a and (b < 0 or p.id != b) \
			and (b >= 0 or p.team == team):
		_reset_duel()
	duel_state = MatchContact.duel_touch(duel_state, p.id, p.team, clock)


func _reset_duel(resolved: bool = false, backstop: String = "",
		reason: String = "event", extra: Dictionary = {}) -> void:
	var b: int = int(duel_state.get("b", -1))
	if b >= 0 and MatchContactConstraints.enabled and not directed:
		var record: Dictionary = {
			"active": true, "resolved": resolved, "backstop": backstop,
			"reason": reason,
			"elapsed": clock - float(duel_state.get("started", clock)),
			"transfers": int(duel_state.get("transfers", 0)),
		}
		for key in extra.keys():
			record[key] = extra[key]
		MatchContactConstraints.audit("duel", record)
	duel_state = {}


func _arm_keeper_feet_guard(gk: MatchPlayer) -> void:
	if gk == null or ball.owner_id != gk.id:
		return
	keeper_feet_guard_id = gk.id
	keeper_feet_guard_until = clock + KEEPER_FEET_GUARD
	MatchKeeperChecks.audit("contest", {"protected": true, "stripped": false,
		"touch_transferred": false, "armed": true})


func _clear_keeper_feet_guard() -> void:
	if keeper_feet_guard_id < 0:
		return
	if ball.owner_id != keeper_feet_guard_id:
		keeper_feet_guard_id = -1
		keeper_feet_guard_until = -1.0


func _keeper_feet_protected(p: MatchPlayer) -> bool:
	if p == null or not p.is_gk:
		return false
	return p.id == keeper_feet_guard_id and clock < keeper_feet_guard_until \
		and p.hand_since < 0.0


func _keeper_held(p: MatchPlayer) -> bool:
	return p != null and p.is_gk and p.hand_since >= 0.0


func _note_play(p: MatchPlayer, kind: String) -> void:
	if p == null:
		return
	ball.last_play_id = p.id
	ball.last_play_team = p.team
	ball.last_play_kind = kind
	ball.last_play_time = clock
	if p.is_gk:
		p.hand_since = -1.0


func _forget_touches() -> void:
	(ball.last_touch_by_team as Array)[0] = -1
	(ball.last_touch_by_team as Array)[1] = -1
	(ball.last_touch_time_by_team as Array)[0] = -10.0
	(ball.last_touch_time_by_team as Array)[1] = -10.0


func _credit_stoppage(cause: String, restart_kind: String = "", injury: bool = false,
		extra: Dictionary = {}) -> void:
	var credited: bool = AddedTimeConstraints.catalog_has(cause)
	if credited:
		stoppage_events += 1
		if phase == "restart" and not restart.is_empty():
			restart["credited"] = true
	if AddedTimeConstraints.enabled:
		var record := {"cause": cause, "restart": restart_kind, "credited": credited,
			"injury": injury}
		for key in extra.keys():
			record[key] = extra[key]
		AddedTimeConstraints.audit("credit", record)


func _advance_stoppage(team: int) -> void:
	var seq_before := stoppage_seq
	stoppage_seq += 1
	SubstitutionsConstraints.audit("full_time",
		SubstitutionsConstraints.state_of(teams[team], bench_rules, {
			"stoppage_token_stale": stoppage_seq <= seq_before,
		}))


func _live_faces(pd: Dictionary) -> Dictionary:
	var subs: Dictionary = pd.get("subs", {})
	if subs.is_empty():
		return {
			"pac": pd["pac"], "sho": pd["sho"], "pas": pd["pas"],
			"dri": pd["dri"], "def": pd["def"], "phy": pd["phy"],
		}
	return LiveAttrs.face_blend(subs)


func _fill_attr_cache(p: MatchPlayer) -> void:
	p.spd_max = Attrs.max_speed(p)
	p.acc = Attrs.accel(p)
	p.dri_speed = Attrs.dribble_speed(p)
	p.ctrl_radius = Attrs.control_radius(p)
	p.drain_phy = AttrStamina.factor(p)
	p.aerial = Attrs.aerial(p)


func _carried_condition(key: String) -> float:
	var carried: Variant = bench_rules.get("stamina", {})
	if carried is Dictionary and (carried as Dictionary).has(key):
		return clampf(float((carried as Dictionary)[key]), 0.0, 1.0)
	return 1.0


func _gk_of(t: int):
	for p in players:
		if p.team == t and p.is_gk and not p.sent_off:
			return p
	return null


func venue() -> String:
	if neutral_venue and venue_name != "":
		return venue_name
	return str(teams[0]["data"].get("stadium", ""))


func venue_city() -> String:
	if neutral_venue:
		return ""
	return str(teams[0]["data"].get("city", ""))


func _last_kicker_name(not_team: int) -> String:
	var k = by_id.get(ball.last_kick_id, null)
	if k == null or k.team == not_team:
		return ""
	return k.name

func _shot_credit(gk) -> String:
	return _last_kicker_name(gk.team)
