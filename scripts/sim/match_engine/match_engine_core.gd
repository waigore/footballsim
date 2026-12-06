extends RefCounted


signal event_fired(e: Dictionary)
signal ball_kicked(strength: float)

const L := 105.0
const W := 68.0
const GOAL_W := 7.32
const GOAL_H := 2.44
const BOX_D := 16.5
const BOX_W := 40.32
const SIX_D := 5.5
const SIX_W := 18.32
const PEN_D := 11.0
const CENTER := Vector2(52.5, 34.0)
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


const SUB_WINDOWS := 3
const SUB_LIMIT := 5

class Player:
	var id := 0


	var key := ""
	var team := 0
	var name := ""
	var number := 0
	var role := ""
	var pos_label := ""
	var shirt := 0
	var attr := {}
	var subs := {}
	var gk := {}
	var base := Vector2.ZERO
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var facing := Vector2.RIGHT
	var target := Vector2.ZERO
	var speed_scale := 1.0
	var stamina := 1.0
	var z := 0.0
	var state := "idle"
	var action_t := 0.0
	var cooldown := 0.0
	var has_ball := false
	var yellow := 0
	var red := false
	var sent_off := false
	var injured := false
	var is_gk := false
	var dive := Vector2.ZERO
	var dive_t := 0.0
	var jump_t := 0.0
	var celebrate := 0.0
	var offside_flag := false
	var mark_id := -1
	var run_until := 0.0
	var run_to := Vector2.ZERO
	var run_kind := ""
	var run_cooldown := 0.0
	var hand_since := -1.0


	var spd_max := 0.0
	var acc := 0.0
	var dri_speed := 0.0
	var ctrl_radius := 0.0
	var drain_phy := 0.0
	var stamina_start := 1.0
	var aerial := 0.0
	var _sep_idx := 0

	var stats := {
		"passes": 0, "passes_ok": 0, "shots": 0, "on_target": 0, "goals": 0,
		"assists": 0, "tackles": 0, "interceptions": 0, "dispossessions": 0,
		"fouls": 0, "saves": 0,
		"touches": 0, "distance": 0.0, "rating": 6.0, "offsides": 0,
	}
	var involvements := []
	var trail := []
	var trail_t := 0.0
	var last_action := ""
	var active := true
	var _surname := ""


	func surname_text() -> String:
		if _surname == "":
			var bits: PackedStringArray = String(name).split(" ")
			_surname = bits[bits.size() - 1].to_upper()
		return _surname

class Ball:
	var pos := Vector2(52.5, 34.0)
	var vel := Vector2.ZERO
	var z := 0.0
	var vz := 0.0
	var spin := 0.0
	var owner_id := -1
	var last_touch_id := -1
	var last_touch_team := -1
	var last_touch_by_team := [-1, -1]
	var last_touch_time_by_team := [-10.0, -10.0]
	var last_kick_id := -1
	var assist_id := -1
	var assist_time := -10.0
	var shot_team := -1
	var shot_time := -10.0
	var shot_xg := 0.0
	var shot_save_p := -1.0
	var shot_branch := ""
	var last_touch_time := -10.0
	var shot_saved := false
	var planned_goal := false
	var loose_t := 0.0
	var last_play_id := -1
	var last_play_team := -1
	var last_play_kind := ""
	var last_play_time := -10.0


class Official:
	var pos = Vector2(52.5, 24.0)
	var vel = Vector2.ZERO
	var facing = Vector2.RIGHT
	var whistle = 0.0
	var focus = Vector2.ZERO
	var focus_t = 0.0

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

var teams: Array = []
var players: Array = []
var appeared: Array = []
var by_id: Dictionary = {}
var ball = Ball.new()
var referee = Official.new()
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
var restart: Dictionary = {}
var restart_timer = 0.0
var out_of_play := false
var out_state: Dictionary = {}

var added: Array = [-1.0, -1.0, 0.0, 0.0]


var requires_winner := false
var bench_rules: Dictionary = {}
var et_grant_done := false

var winner := -1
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


func penalty_taker_score(p: Player) -> float:
	return float(p.attr["sho"]) * 1.4 + float(p.attr["ovr"])


func _penalty_touch_by(p: Player) -> bool:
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


func _note_touch(p: Player) -> void:
	if p == null:
		return
	if penalty_live and p.id != penalty_live_taker_id:
		penalty_live = false
	var team: int = clampi(int(p.team), 0, 1)
	ball.last_touch_id = p.id
	ball.last_touch_team = team
	ball.last_touch_time = clock
	ball.shot_save_p = -1.0
	ball.shot_branch = ""
	(ball.last_touch_by_team as Array)[team] = p.id
	(ball.last_touch_time_by_team as Array)[team] = clock


func _note_play(p: Player, kind: String) -> void:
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


func _credit_stoppage(cause: String, restart: String = "", injury: bool = false) -> void:
	var credited: bool = AddedTimeConstraints.catalog_has(cause)
	if credited:
		stoppage_events += 1
	if AddedTimeConstraints.enabled:
		AddedTimeConstraints.audit("credit",
			{"cause": cause, "restart": restart, "credited": credited, "injury": injury})


func _live_faces(pd: Dictionary) -> Dictionary:
	var subs: Dictionary = pd.get("subs", {})
	if subs.is_empty():
		return {
			"pac": pd["pac"], "sho": pd["sho"], "pas": pd["pas"],
			"dri": pd["dri"], "def": pd["def"], "phy": pd["phy"],
		}
	return LiveAttrs.face_blend(subs)


func _fill_attr_cache(p: Player) -> void:
	p.spd_max = Attrs.max_speed(p)
	p.acc = Attrs.accel(p)
	p.dri_speed = Attrs.dribble_speed(p)
	p.ctrl_radius = Attrs.control_radius(p)
	p.drain_phy = Attrs.stamina_factor(p)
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
