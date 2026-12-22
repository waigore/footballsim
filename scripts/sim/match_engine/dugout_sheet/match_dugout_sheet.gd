class_name MatchDugoutSheet
extends RefCounted


const SUB_LIMIT := 5
const SUB_WINDOWS := 3

var clock := 0.0
var phase := "play"
var score: Array = [0, 0]
var momentum: Array = [0.0, 0.0]
var teams: Array = []
var players: Array = []
var live_style: Array = [{}, {}]
var rng := RandomNumberGenerator.new()
var stoppage_seq := 0
var bench_rules: Dictionary = {}
var seed_value := 0
var manager: MatchManager = null

func _init(seed_in: int = 9901, minute: float = 0.0, score_in: Array = [0, 0],
		home_id: String = "ENG-MUN1", away_id: String = "ENG-MCI1") -> void:
	seed_value = seed_in
	rng.seed = seed_in
	clock = minute * 60.0
	for t in range(2):
		score[t] = int(score_in[t]) if score_in.size() > t else 0
	teams = [
		_team_row(home_id, 1, score[0]),
		_team_row(away_id, -1, score[1]),
	]
	_build_players()
	manager = MatchManager.new(self)

func _team_row(club_id: String, dir: int, goals: int) -> Dictionary:
	return {
		"id": club_id, "data": TeamData.get_team(club_id), "dir": dir, "score": goals,
		"subs_left": SUB_LIMIT, "subs_made": 0, "windows_used": 0, "window_token": -1,
		"sub_limit": SUB_LIMIT, "window_limit": SUB_WINDOWS, "bench_named": 0,
		"bench_out": 0,
	}

func _build_players() -> void:
	players = []
	for t in range(2):
		var formation: String = str(teams[t]["data"].get("formation", TeamData.DEFAULT_FORMATION))
		var jobs: Array = TeamData.jobs(formation)
		for idx in range(jobs.size()):
			var p := MatchPlayer.new()
			p.id = t * 100 + idx + 1
			p.key = "%s-%d" % [str(teams[t]["id"]), idx + 1]
			p.name = "Player %d" % p.id
			p.team = t
			p.number = idx + 1
			p.role = str(jobs[idx]) if idx < jobs.size() else "CM"
			p.pos_label = p.role
			p.is_gk = idx == 0
			p.shirt = idx + 1
			p.base = TeamData.slot_at(formation, idx)
			p.pos = p.base
			p.target = p.base
			p.attr = {"ovr": 75}
			p.gk = {"div": 70, "han": 70, "ref": 70, "kic": 70, "spd": 70}
			players.append(p)

func minute_of(t: float) -> int:
	return clampi(int(ceil(t / 60.0)), 1, 120)

func style_of(t: int) -> Dictionary:
	return live_style[t]

func sub_window_available(t: int, at_half_time: bool = false) -> bool:
	if int(teams[t]["subs_left"]) <= 0:
		return false
	if at_half_time or phase == "half_time" or phase == "et_break":
		return true
	if stoppage_seq > 0 and int(teams[t]["window_token"]) == stoppage_seq:
		return true
	return int(teams[t]["windows_used"]) < int(teams[t]["window_limit"])

func _unused_outfield(_t: int) -> Array:
	return []

func _bring_on(_t: int, _off: Variant, _for_gk: bool = false, _at_half_time: bool = false,
		_meta: Dictionary = {}) -> bool:
	return false

func _injure(p: MatchPlayer) -> void:
	p.injured = true

func _narrate(_kind: String, _fields: Dictionary, steps: int = 1) -> String:
	if steps > 0:
		rng.randi()
		for _i in range(steps - 1):
			rng.randi()
	return ""

func _emit(_kind: String, _text: String, _team: int, _player: Variant,
		_extra: Dictionary = {}) -> void:
	pass
