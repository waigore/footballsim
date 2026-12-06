extends "res://scripts/sim/match_engine/match_engine_pitch.gd"


var _sep_x := PackedFloat64Array()
var _sep_y := PackedFloat64Array()
var _sep_count := 0


func _rebuild_separation_grid() -> void:
	_sep_x.resize(players.size())
	_sep_y.resize(players.size())
	var idx := 0
	for q: MatchPlayer in players:
		if q.sent_off:
			continue
		_sep_x[idx] = q.pos.x
		_sep_y[idx] = q.pos.y
		q._sep_idx = idx
		idx += 1
	_sep_count = idx


func _separation(p: MatchPlayer, self_idx: int) -> Vector2:
	var push := Vector2.ZERO
	var px: float = p.pos.x
	var py: float = p.pos.y
	for j in _sep_count:
		if j == self_idx:
			continue


		var dx: float = px - _sep_x[j]
		if dx > 1.7 or dx < -1.7:
			continue
		var dy: float = py - _sep_y[j]
		if dy > 1.7 or dy < -1.7:
			continue
		var d2: float = dx * dx + dy * dy
		if d2 < 1.7 * 1.7 and d2 > 0.0001:
			var d := sqrt(d2)
			var w := (1.7 - d) / 1.7
			push += Vector2(dx, dy) / d * w * 0.55
	return push