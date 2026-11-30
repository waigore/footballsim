class_name GoalClipDirector
extends RefCounted

const FPS := 12
const TICK_PER_SAMPLE := 5

const TARGET_LENGTH := 10.0
const CROSS_LEAD := 1.5
const CROSS_AT := TARGET_LENGTH - CROSS_LEAD
const PASS_AT := CROSS_AT - 2.0
const STRIKE_AT := CROSS_AT - 1.1

const TOTAL_TICKS := 600
const GOAL_LINE := 105.0
const PITCH_W := 68.0

var engine = null
var request: Dictionary = {}
var sides: Dictionary = {}
var seed_value := 0

var home := ""
var away := ""
var team := 0
var penalty := false

var scorer = null
var assister = null
var carrier = null

var keys: Array = []
var frames: Array = []

var pass_tick := 0
var strike_tick := 0
var goal_tick := -1
var goal_frame := -1

var tick_count := 0
var done := false


static func play(req: Dictionary, side_arrays: Dictionary, clip_seed: int) -> Dictionary:
	var director := GoalClipDirector.new()
	director.begin(req, side_arrays, clip_seed)
	while not director.advance(120):
		pass
	return director.result()


func begin(req: Dictionary, side_arrays: Dictionary, clip_seed: int) -> void:
	request = req
	sides = side_arrays
	seed_value = clip_seed
	home = str(req.get("home", ""))
	away = str(req.get("away", ""))
	team = 0 if str(req.get("club_id", home)) == home else 1
	penalty = bool(req.get("penalty", false))
	pass_tick = int(round(PASS_AT * 60.0))
	strike_tick = int(round(STRIKE_AT * 60.0))
	engine = MatchEngine.new(seed_value, home, away, Callable(), {}, sides, true)
	engine.record_trails = false
	engine.verbose = false
	var after: Array = req.get("score_after", [0, 0])
	var before := [int(after[0]), int(after[1])]
	before[team] = maxi(int(before[team]) - 1, 0)
	engine.score = before.duplicate()
	engine.teams[0]["score"] = int(before[0])
	engine.teams[1]["score"] = int(before[1])
	var minute := int(req.get("minute", 1))
	var cross_clock := float(minute) * 60.0 - 0.5
	engine.clock = cross_clock - CROSS_AT
	engine.half = 1 if engine.clock < 2700.0 else 2
	engine.phase = "play"
	engine.restart = {}
	engine.restart_timer = 0.0
	engine.possession_team = team
	engine.possession_loose = false
	scorer = GoalClipCast.find(self, str(req.get("scorer_id", "")))
	if scorer == null:
		scorer = GoalClipCast.fallback_scorer(self)
	assister = GoalClipCast.find(self, str(req.get("assist_id", "")))
	if assister != null and assister.id == scorer.id:
		assister = null
	carrier = assister if assister != null else scorer
	GoalClipCast.place_players(self)
	GoalClipCast.begin_possession(self)
	keys.clear()
	for p in engine.players:
		keys.append(str(p.key))
	GoalClipDrive.sample(self)


func advance(max_ticks: int) -> bool:
	if done:
		return true
	var stop := tick_count + maxi(max_ticks, 1)
	while tick_count < TOTAL_TICKS and tick_count < stop:
		GoalClipDrive.tick_once(self)
		if done:
			break
	return done


func result() -> Dictionary:
	return {"keys": keys, "frames": frames, "goal": GoalClipDrive.goal_block(self),
		"engine_seed": seed_value}


func goal_block() -> Dictionary:
	return GoalClipDrive.goal_block(self)
