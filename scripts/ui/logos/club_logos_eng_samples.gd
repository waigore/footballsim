class_name ClubLogosEngSamples
extends RefCounted


static func has_club(club_id: String) -> bool:
	return club_id == "ENG-ARS1" or club_id == "ENG-MUN1"


static func club_spec(club_id: String) -> Dictionary:
	if club_id == "ENG-ARS1":
		return _arsenal()
	if club_id == "ENG-MUN1":
		return _man_utd()
	return {}


static func _arsenal() -> Dictionary:
	var outer := LogoGeometry.shield("modern", 0.0)
	var gold_rim := LogoGeometry.shield("modern", 0.032)
	var navy_rim := LogoGeometry.shield("modern", 0.068)
	var inner_red := LogoGeometry.shield("modern", 0.098)
	var right_half := [Vector2(0.50, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.50, 1.0)]
	var layers: Array = [
		{"t": "poly", "pts": outer, "fill": "#ffffff", "stroke": "#d8dce0", "stroke_w": 0.012},
		{"t": "poly", "pts": gold_rim, "fill": "#9c824a"},
		{"t": "poly", "pts": navy_rim, "fill": "#063672"},
		{"t": "poly", "pts": inner_red, "fill": "#ef0107"},
		{"t": "poly", "pts": right_half, "fill": "#db0007", "clip": inner_red},
		{"t": "line", "pts": inner_red, "color": "#d4af37", "width": 0.014, "closed": true},
		{
			"t": "text", "text": "ARSENAL", "cx": 0.50, "cy": 0.265, "w": 0.68, "h": 0.16,
			"size": 0.125, "color": "#5a0004", "bold": true,
		},
		{
			"t": "text", "text": "ARSENAL", "cx": 0.50, "cy": 0.256, "w": 0.68, "h": 0.16,
			"size": 0.125, "color": "#ffffff", "bold": true,
		},
	]
	_append_arsenal_cannon(layers)
	return {"id": "ENG-ARS1", "kind": "club", "bespoke": true, "layers": layers}


static func _append_arsenal_cannon(layers: Array) -> void:
	var gold := "#d4af37"
	var gold_hi := "#f0d268"
	var outline := "#6e5216"
	var carriage := [
		Vector2(0.28, 0.545), Vector2(0.57, 0.538), Vector2(0.59, 0.595),
		Vector2(0.42, 0.625), Vector2(0.34, 0.705), Vector2(0.28, 0.705),
		Vector2(0.28, 0.650), Vector2(0.32, 0.595),
	]
	var barrel := [
		Vector2(0.27, 0.462), Vector2(0.73, 0.482), Vector2(0.75, 0.468),
		Vector2(0.775, 0.468), Vector2(0.775, 0.540), Vector2(0.75, 0.540),
		Vector2(0.73, 0.526), Vector2(0.27, 0.544),
	]
	var barrel_hi := [
		Vector2(0.29, 0.474), Vector2(0.72, 0.490), Vector2(0.72, 0.504), Vector2(0.29, 0.492),
	]
	layers.append({"t": "poly", "pts": carriage, "fill": gold, "stroke": outline, "stroke_w": 0.012})
	layers.append({"t": "poly", "pts": LogoGeometry.circle(0.255, 0.503, 0.025, 16), "fill": gold, "stroke": outline, "stroke_w": 0.010})
	layers.append({"t": "poly", "pts": barrel, "fill": gold, "stroke": outline, "stroke_w": 0.012})
	layers.append({"t": "poly", "pts": barrel_hi, "fill": gold_hi})
	layers.append({"t": "line", "pts": [Vector2(0.39, 0.466), Vector2(0.39, 0.540)], "color": outline, "width": 0.012})
	layers.append({"t": "line", "pts": [Vector2(0.55, 0.474), Vector2(0.55, 0.534)], "color": outline, "width": 0.012})
	var wx := 0.53
	var wy := 0.620
	var wr := 0.118
	layers.append({"t": "poly", "pts": LogoGeometry.circle(wx, wy, wr, 28), "fill": "#063672", "alpha": 0.35})
	for i in range(8):
		var a := TAU * float(i) / 8.0
		layers.append({
			"t": "line",
			"pts": [Vector2(wx, wy), Vector2(wx + cos(a) * wr, wy + sin(a) * wr)],
			"color": gold, "width": 0.015,
		})
	layers.append({"t": "line", "pts": LogoGeometry.circle(wx, wy, wr, 28), "color": outline, "width": 0.032, "closed": true})
	layers.append({"t": "line", "pts": LogoGeometry.circle(wx, wy, wr, 28), "color": gold, "width": 0.022, "closed": true})
	layers.append({"t": "poly", "pts": LogoGeometry.circle(wx, wy, 0.030, 16), "fill": gold_hi, "stroke": outline, "stroke_w": 0.010})
	layers.append({"t": "poly", "pts": LogoGeometry.circle(wx, wy, 0.012, 12), "fill": outline})


static func _man_utd() -> Dictionary:
	var red := "#da291c"
	var gold := "#fbe122"
	var ink := "#1c1412"
	var side_gold := LogoGeometry.ellipse(0.50, 0.50, 0.455, 0.34, 0.0, 36)
	var side_inner := LogoGeometry.ellipse(0.50, 0.50, 0.43, 0.315, 0.0, 36)
	var top_ribbon_out := LogoGeometry.bezier_path([
		[Vector2(0.08, 0.28), Vector2(0.28, 0.02), Vector2(0.72, 0.02), Vector2(0.92, 0.28)],
		[Vector2(0.92, 0.28), Vector2(0.84, 0.37)],
		[Vector2(0.84, 0.37), Vector2(0.67, 0.19), Vector2(0.33, 0.19), Vector2(0.16, 0.37)],
		[Vector2(0.16, 0.37), Vector2(0.08, 0.28)],
	], 14)
	var top_ribbon_in := LogoGeometry.bezier_path([
		[Vector2(0.11, 0.28), Vector2(0.29, 0.048), Vector2(0.71, 0.048), Vector2(0.89, 0.28)],
		[Vector2(0.89, 0.28), Vector2(0.835, 0.342)],
		[Vector2(0.835, 0.342), Vector2(0.67, 0.166), Vector2(0.33, 0.166), Vector2(0.165, 0.342)],
		[Vector2(0.165, 0.342), Vector2(0.11, 0.28)],
	], 14)
	var bot_ribbon_out := LogoGeometry.bezier_path([
		[Vector2(0.16, 0.63), Vector2(0.33, 0.81), Vector2(0.67, 0.81), Vector2(0.84, 0.63)],
		[Vector2(0.84, 0.63), Vector2(0.92, 0.72)],
		[Vector2(0.92, 0.72), Vector2(0.72, 0.98), Vector2(0.28, 0.98), Vector2(0.08, 0.72)],
		[Vector2(0.08, 0.72), Vector2(0.16, 0.63)],
	], 14)
	var bot_ribbon_in := LogoGeometry.bezier_path([
		[Vector2(0.165, 0.658), Vector2(0.33, 0.834), Vector2(0.67, 0.834), Vector2(0.835, 0.658)],
		[Vector2(0.835, 0.658), Vector2(0.89, 0.72)],
		[Vector2(0.89, 0.72), Vector2(0.71, 0.952), Vector2(0.29, 0.952), Vector2(0.11, 0.72)],
		[Vector2(0.11, 0.72), Vector2(0.165, 0.658)],
	], 14)
	var layers: Array = [
		{"t": "poly", "pts": side_gold, "fill": gold, "stroke": ink, "stroke_w": 0.010},
		{"t": "poly", "pts": side_inner, "fill": red},
		{"t": "poly", "pts": top_ribbon_out, "fill": gold, "stroke": ink, "stroke_w": 0.010},
		{"t": "poly", "pts": top_ribbon_in, "fill": red},
		{"t": "poly", "pts": bot_ribbon_out, "fill": gold, "stroke": ink, "stroke_w": 0.010},
		{"t": "poly", "pts": bot_ribbon_in, "fill": red},
	]
	layers.append_array(LogoGeometry.arc_text_layers(
		"MANCHESTER", 0.50, 0.50, 0.378, -133.0, -47.0, 0.068, gold, false))
	layers.append_array(LogoGeometry.arc_text_layers(
		"UNITED", 0.50, 0.50, 0.376, 120.0, 60.0, 0.074, gold, true))
	_append_football(layers, 0.155, 0.50, 0.068)
	_append_football(layers, 0.845, 0.50, 0.068)
	_append_man_utd_shield(layers)
	return {"id": "ENG-MUN1", "kind": "club", "bespoke": true, "layers": layers}


static func _append_football(layers: Array, cx: float, cy: float, r: float) -> void:
	var gold := "#fbe122"
	var ink := "#1c1412"
	layers.append({"t": "poly", "pts": LogoGeometry.circle(cx, cy, r, 22), "fill": gold, "stroke": ink, "stroke_w": 0.010})
	var pent := LogoGeometry.circle(cx, cy, r * 0.38, 5)
	layers.append({"t": "poly", "pts": pent, "fill": ink})
	for p_v in pent:
		var p: Vector2 = p_v
		var dir := (p - Vector2(cx, cy)).normalized()
		layers.append({
			"t": "line",
			"pts": [p, Vector2(cx, cy) + dir * (r * 0.92)],
			"color": ink, "width": 0.008,
		})


static func _append_man_utd_shield(layers: Array) -> void:
	var red := "#da291c"
	var gold := "#fbe122"
	var ink := "#1c1412"
	var shield_outer := LogoGeometry.bezier_path([
		[Vector2(0.245, 0.255), Vector2(0.755, 0.255)],
		[Vector2(0.755, 0.255), Vector2(0.755, 0.52)],
		[Vector2(0.755, 0.52), Vector2(0.745, 0.665), Vector2(0.625, 0.75), Vector2(0.50, 0.795)],
		[Vector2(0.50, 0.795), Vector2(0.375, 0.75), Vector2(0.255, 0.665), Vector2(0.245, 0.52)],
		[Vector2(0.245, 0.52), Vector2(0.245, 0.255)],
	], 12)
	var shield_inner := LogoGeometry.bezier_path([
		[Vector2(0.272, 0.278), Vector2(0.728, 0.278)],
		[Vector2(0.728, 0.278), Vector2(0.728, 0.52)],
		[Vector2(0.728, 0.52), Vector2(0.718, 0.648), Vector2(0.608, 0.725), Vector2(0.50, 0.768)],
		[Vector2(0.50, 0.768), Vector2(0.392, 0.725), Vector2(0.282, 0.648), Vector2(0.272, 0.52)],
		[Vector2(0.272, 0.52), Vector2(0.272, 0.278)],
	], 12)
	var sky_band := [Vector2(0.24, 0.25), Vector2(0.76, 0.25), Vector2(0.76, 0.458), Vector2(0.24, 0.458)]
	layers.append({"t": "poly", "pts": shield_outer, "fill": gold, "stroke": ink, "stroke_w": 0.010})
	layers.append({"t": "poly", "pts": shield_inner, "fill": red})
	layers.append({"t": "poly", "pts": sky_band, "fill": gold, "clip": shield_inner})
	_append_man_utd_ship(layers, shield_inner)
	_append_man_utd_devil(layers)


static func _append_man_utd_ship(layers: Array, clip_pts: Array) -> void:
	var red := "#da291c"
	var gold := "#fbe122"
	var hull := [
		Vector2(0.34, 0.378), Vector2(0.41, 0.388), Vector2(0.60, 0.388),
		Vector2(0.66, 0.372), Vector2(0.62, 0.415), Vector2(0.38, 0.415),
	]
	layers.append({"t": "poly", "pts": hull, "fill": red})
	for mx in [0.425, 0.50, 0.575]:
		var top_y := 0.292 if absf(mx - 0.50) < 0.01 else 0.306
		layers.append({"t": "line", "pts": [Vector2(mx, top_y), Vector2(mx, 0.390)], "color": red, "width": 0.010})
		layers.append({"t": "poly", "pts": [
			Vector2(mx, top_y), Vector2(mx + 0.032, top_y + 0.008), Vector2(mx, top_y + 0.016),
		], "fill": red})
		var sail := [
			Vector2(mx - 0.026, top_y + 0.020), Vector2(mx + 0.026, top_y + 0.020),
			Vector2(mx + 0.033, 0.375), Vector2(mx - 0.019, 0.375),
		]
		layers.append({"t": "poly", "pts": sail, "fill": gold, "stroke": red, "stroke_w": 0.008})
	for wy in [0.425, 0.443]:
		layers.append({
			"t": "poly",
			"pts": [
				Vector2(0.26, wy), Vector2(0.38, wy - 0.008), Vector2(0.50, wy + 0.004),
				Vector2(0.62, wy - 0.008), Vector2(0.74, wy),
				Vector2(0.74, wy + 0.010), Vector2(0.62, wy + 0.002),
				Vector2(0.50, wy + 0.014), Vector2(0.38, wy + 0.002), Vector2(0.26, wy + 0.010),
			],
			"fill": red, "clip": clip_pts,
		})


static func _append_man_utd_devil(layers: Array) -> void:
	var gold := "#fbe122"
	var head := [
		Vector2(0.475, 0.495), Vector2(0.50, 0.486), Vector2(0.525, 0.495),
		Vector2(0.522, 0.522), Vector2(0.50, 0.535), Vector2(0.478, 0.522),
	]
	var l_horn := [Vector2(0.482, 0.494), Vector2(0.464, 0.468), Vector2(0.492, 0.488)]
	var r_horn := [Vector2(0.518, 0.494), Vector2(0.536, 0.468), Vector2(0.508, 0.488)]
	var body := [
		Vector2(0.452, 0.542), Vector2(0.548, 0.542),
		Vector2(0.525, 0.625), Vector2(0.555, 0.692), Vector2(0.535, 0.722),
		Vector2(0.514, 0.718), Vector2(0.522, 0.685), Vector2(0.50, 0.646),
		Vector2(0.478, 0.685), Vector2(0.486, 0.718), Vector2(0.465, 0.722),
		Vector2(0.445, 0.692), Vector2(0.475, 0.625),
	]
	var l_arm := [
		Vector2(0.455, 0.548), Vector2(0.412, 0.585), Vector2(0.432, 0.618),
		Vector2(0.448, 0.608), Vector2(0.436, 0.586), Vector2(0.468, 0.568),
	]
	var r_arm := [
		Vector2(0.545, 0.548), Vector2(0.588, 0.540), Vector2(0.592, 0.560),
		Vector2(0.540, 0.572),
	]
	var tail := LogoGeometry.bezier_path([
		[Vector2(0.475, 0.630), Vector2(0.415, 0.650), Vector2(0.395, 0.610), Vector2(0.365, 0.628)],
	], 10)
	var tail_tip := [Vector2(0.368, 0.616), Vector2(0.344, 0.634), Vector2(0.372, 0.640)]
	layers.append({"t": "poly", "pts": l_horn, "fill": gold})
	layers.append({"t": "poly", "pts": r_horn, "fill": gold})
	layers.append({"t": "poly", "pts": head, "fill": gold})
	layers.append({"t": "poly", "pts": body, "fill": gold})
	layers.append({"t": "poly", "pts": l_arm, "fill": gold})
	layers.append({"t": "poly", "pts": r_arm, "fill": gold})
	layers.append({"t": "line", "pts": tail, "color": gold, "width": 0.011})
	layers.append({"t": "poly", "pts": tail_tip, "fill": gold})
	layers.append({"t": "line", "pts": [Vector2(0.382, 0.688), Vector2(0.645, 0.495)], "color": gold, "width": 0.012})
	layers.append({"t": "line", "pts": [Vector2(0.612, 0.484), Vector2(0.658, 0.486), Vector2(0.654, 0.530)], "color": gold, "width": 0.011})
	layers.append({"t": "line", "pts": [Vector2(0.630, 0.506), Vector2(0.668, 0.476)], "color": gold, "width": 0.011})
