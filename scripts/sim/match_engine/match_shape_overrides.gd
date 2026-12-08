class_name MatchShapeOverrides
extends RefCounted


static func build(overrides: Dictionary) -> Dictionary:
	var kind := str(overrides.get("kind", ""))
	var held: float = float(overrides.get("held", 25.0))
	var ball_depth: float = float(overrides.get("ball_depth", 52.5))
	var ball := Vector2(MatchShapeBreaches.HALF_WAY, MatchShapeBreaches.FIELD_WIDTH * 0.5)
	var own := Vector2(0.0, MatchShapeBreaches.FIELD_WIDTH * 0.5)
	var axis := (own - ball).normalized()
	match kind:
		"line":
			return {"line_pairs": overrides.get("pairs", []), "teams": {}}
		"press":
			return _press(overrides, held, ball_depth, ball, axis)
		"cover":
			return _cover(overrides, held, ball_depth, ball, axis)
		"flat":
			return _flat(overrides, held, ball_depth)
		"goalside":
			return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": false,
				"held": held, "ball_depth": ball_depth, "presser": -1, "cover": -1,
				"bodies": []}}}
	return {"line_pairs": [], "teams": {}}


static func _press(overrides: Dictionary, held: float, ball_depth: float,
		ball: Vector2, axis: Vector2) -> Dictionary:
	var near: int = int(overrides.get("near", 1))
	var budget: int = int(overrides.get("budget", near))
	var bodies: Array = []
	for i in near:
		bodies.append({"id": 100 + i, "role": "CM", "state": "press",
			"target": ball, "depth": ball_depth})
	return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": true,
		"held": held, "ball_depth": ball_depth, "presser": 100,
		"budget": budget, "shading": false,
		"cover": -1, "carrier_pos": ball, "ball_pos": ball, "axis": axis,
		"bodies": bodies}}}


static func _cover(overrides: Dictionary, held: float, ball_depth: float,
		ball: Vector2, axis: Vector2) -> Dictionary:
	var behind: float = float(overrides.get("behind", 8.0))
	var lateral: float = float(overrides.get("lateral", 0.0))
	var cover: Vector2 = ball + axis * behind + Vector2(-axis.y, axis.x) * lateral
	if bool(overrides.get("on_carrier", false)):
		cover = ball
	return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": true,
		"held": held, "ball_depth": ball_depth, "presser": 100, "cover": 101,
		"budget": 1, "shading": bool(overrides.get("shading", false)),
		"cover_pos": cover, "carrier_pos": ball, "ball_pos": ball,
		"axis": axis, "bodies": []}}}


static func _flat(overrides: Dictionary, held: float, ball_depth: float) -> Dictionary:
	var depths: Array = overrides.get("depths", [])
	var backs: Array = []
	for i in depths.size():
		backs.append({"id": 200 + i, "role": "CB", "state": "shape",
			"target": Vector2.ZERO, "depth": float(depths[i])})
	return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": false,
		"held": held, "ball_depth": ball_depth, "presser": -1, "cover": -1,
		"bodies": backs}}}
