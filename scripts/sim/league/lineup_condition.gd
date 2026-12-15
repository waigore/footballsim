class_name LineupCondition
extends RefCounted


const CONDITION_PENALTY := 30.0
const CONDITION_FLOOR := 0.40

static var _conditions: Dictionary = {}
static var _loaded := false


static func reset() -> void:
	_loaded = false
	_conditions = {}


static func load(ids: Array) -> void:
	_conditions = SeasonCondition.map_for(ids)
	_loaded = true


static func score(player: Dictionary) -> float:
	var condition := _of(str(player.get("id", "")))
	var out := float(player.get("ovr", 0)) - (1.0 - condition) * CONDITION_PENALTY
	if condition < CONDITION_FLOOR:
		out -= 1000.0
	return out


static func _of(player_id: String) -> float:
	if not _loaded:
		_conditions = SeasonCondition.map_all()
		_loaded = true
	return SeasonCondition.read_in(_conditions, player_id)
