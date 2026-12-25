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


static func _arsenal_shield(inset_x: float, inset_top: float, inset_bot: float) -> Array:
	var lx := 0.12 + inset_x
	var rx := 0.88 - inset_x
	var ty := 0.10 + inset_top
	var top_mid := 0.04 + inset_top
	var mid_y := 0.44
	var by := 0.96 - inset_bot
	return LogoGeometry.bezier_path([
		[Vector2(lx, ty), Vector2(0.32, top_mid), Vector2(0.68, top_mid), Vector2(rx, ty)],
		[Vector2(rx, ty), Vector2(rx + 0.025, 0.28), Vector2(rx + 0.01, mid_y), Vector2(rx - 0.04, 0.58)],
		[Vector2(rx - 0.04, 0.58), Vector2(rx - 0.12, 0.76), Vector2(0.66, 0.88), Vector2(0.50, by)],
		[Vector2(0.50, by), Vector2(0.34, 0.88), Vector2(lx + 0.12, 0.76), Vector2(lx + 0.04, 0.58)],
		[Vector2(lx + 0.04, 0.58), Vector2(lx - 0.01, mid_y), Vector2(lx - 0.025, 0.28), Vector2(lx, ty)],
	], 12)


static func _arsenal() -> Dictionary:
	var gold := "#998249"
	var navy := "#1f3c73"
	var red_l := "#ec2028"
	var red_r := "#cf1f44"
	var outer := _arsenal_shield(0.0, 0.0, 0.0)
	var navy_sh := _arsenal_shield(0.032, 0.036, 0.028)
	var white_sh := _arsenal_shield(0.084, 0.034, 0.034)
	var red_sh := _arsenal_shield(0.102, 0.032, 0.042)
	var right_half := [Vector2(0.50, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.50, 1.0)]
	var layers: Array = [
		{"t": "poly", "pts": outer, "fill": gold},
		{"t": "poly", "pts": navy_sh, "fill": navy},
		{"t": "poly", "pts": white_sh, "fill": "#ffffff"},
		{"t": "poly", "pts": red_sh, "fill": red_l},
		{"t": "poly", "pts": right_half, "fill": red_r, "clip": red_sh},
		{"t": "line", "pts": outer, "color": gold, "width": 0.024, "closed": true},
		{
			"t": "text", "text": "Arsenal", "cx": 0.50, "cy": 0.255, "w": 0.68, "h": 0.24,
			"size": 0.195, "color": "#ffffff", "bold": true,
			"outline_color": gold, "outline_w": 0.024,
		},
	]
	_append_arsenal_cannon(layers, outer)
	return {"id": "ENG-ARS1", "kind": "club", "bespoke": true, "layers": layers}


static func _append_arsenal_cannon(layers: Array, outer: Array) -> void:
	var gold := "#998249"
	var white := "#ffffff"
	var tail := [
		Vector2(0.20, 0.69), Vector2(0.28, 0.64), Vector2(0.38, 0.55),
		Vector2(0.75, 0.49), Vector2(0.73, 0.535), Vector2(0.42, 0.60),
		Vector2(0.29, 0.695), Vector2(0.22, 0.715),
	]
	var barrel := [
		Vector2(0.24, 0.44), Vector2(0.89, 0.43), Vector2(0.88, 0.505),
		Vector2(0.24, 0.52), Vector2(0.215, 0.495), Vector2(0.215, 0.465),
	]
	layers.append({"t": "poly", "pts": tail, "fill": gold, "stroke": white, "stroke_w": 0.012, "clip": outer})
	layers.append({"t": "poly", "pts": LogoGeometry.circle(0.225, 0.48, 0.024, 16), "fill": gold, "stroke": white, "stroke_w": 0.010})
	layers.append({"t": "poly", "pts": barrel, "fill": gold, "stroke": white, "stroke_w": 0.012, "clip": outer})
	var wx := 0.50
	var wy := 0.56
	var wr := 0.148
	var rim_w := 0.024
	layers.append({"t": "line", "pts": LogoGeometry.circle(wx, wy, wr, 32), "color": white, "width": rim_w + 0.016, "closed": true})
	for i in range(6):
		var a := TAU * float(i) / 6.0 + 0.18
		layers.append({
			"t": "line",
			"pts": [Vector2(wx, wy), Vector2(wx + cos(a) * wr, wy + sin(a) * wr)],
			"color": white, "width": 0.028,
		})
	for i in range(6):
		var a := TAU * float(i) / 6.0 + 0.18
		layers.append({
			"t": "line",
			"pts": [Vector2(wx, wy), Vector2(wx + cos(a) * wr, wy + sin(a) * wr)],
			"color": gold, "width": 0.018,
		})
	layers.append({"t": "line", "pts": LogoGeometry.circle(wx, wy, wr, 32), "color": gold, "width": rim_w, "closed": true})
	layers.append({"t": "poly", "pts": LogoGeometry.circle(wx, wy, 0.034, 18), "fill": gold, "stroke": white, "stroke_w": 0.010})
	layers.append({"t": "poly", "pts": LogoGeometry.circle(wx, wy, 0.014, 14), "fill": white})


static func _man_utd() -> Dictionary:
	var red := "#e11f26"
	var gold := "#fae80c"
	var ink := "#231f20"
	var top_ornament := LogoGeometry.symmetric_poly([
		Vector2(0.36, 0.115), Vector2(0.375, 0.048), Vector2(0.415, 0.040),
		Vector2(0.445, 0.072), Vector2(0.470, 0.036), Vector2(0.50, 0.018),
	])
	var bot_ornament := LogoGeometry.symmetric_poly([
		Vector2(0.365, 0.885), Vector2(0.380, 0.952), Vector2(0.418, 0.960),
		Vector2(0.448, 0.928), Vector2(0.472, 0.964), Vector2(0.50, 0.982),
	])
	var scroll_left := [
		Vector2(0.068, 0.275), Vector2(0.135, 0.205), Vector2(0.195, 0.255),
		Vector2(0.145, 0.335), Vector2(0.088, 0.320),
	]
	var scroll_right := LogoGeometry.mirror_x(scroll_left)
	var scroll_tip_left := [
		Vector2(0.068, 0.275), Vector2(0.098, 0.245), Vector2(0.125, 0.285), Vector2(0.088, 0.320),
	]
	var scroll_tip_right := LogoGeometry.mirror_x(scroll_tip_left)
	var top_outer := LogoGeometry.arc(0.50, 0.51, 0.435, -152.0, -28.0, 36)
	var top_inner := LogoGeometry.arc(0.50, 0.51, 0.305, -28.0, -152.0, 36)
	var top_banner: Array = []
	top_banner.append_array(top_outer)
	top_banner.append_array(top_inner)
	var bot_outer := LogoGeometry.arc(0.50, 0.49, 0.435, 28.0, 152.0, 36)
	var bot_inner := LogoGeometry.arc(0.50, 0.49, 0.310, 152.0, 28.0, 36)
	var bot_banner: Array = []
	bot_banner.append_array(bot_outer)
	bot_banner.append_array(bot_inner)
	var layers: Array = [
		{"t": "poly", "pts": top_ornament, "fill": gold, "stroke": ink, "stroke_w": 0.011},
		{"t": "poly", "pts": bot_ornament, "fill": gold, "stroke": ink, "stroke_w": 0.011},
		{"t": "poly", "pts": scroll_left, "fill": gold, "stroke": ink, "stroke_w": 0.012},
		{"t": "poly", "pts": scroll_tip_left, "fill": red, "stroke": ink, "stroke_w": 0.010},
		{"t": "poly", "pts": scroll_right, "fill": gold, "stroke": ink, "stroke_w": 0.012},
		{"t": "poly", "pts": scroll_tip_right, "fill": red, "stroke": ink, "stroke_w": 0.010},
		{"t": "poly", "pts": top_banner, "fill": ink, "stroke": ink, "stroke_w": 0.036},
		{"t": "poly", "pts": top_banner, "fill": gold, "stroke": gold, "stroke_w": 0.018},
		{"t": "poly", "pts": top_banner, "fill": red},
		{"t": "poly", "pts": bot_banner, "fill": ink, "stroke": ink, "stroke_w": 0.036},
		{"t": "poly", "pts": bot_banner, "fill": gold, "stroke": gold, "stroke_w": 0.018},
		{"t": "poly", "pts": bot_banner, "fill": red},
		{
			"t": "arc_text", "text": "MANCHESTER", "cx": 0.50, "cy": 0.51, "r": 0.370,
			"start_deg": -140.0, "end_deg": -40.0, "size": 0.110, "color": gold, "bold": true,
		},
		{
			"t": "arc_text", "text": "UNITED", "cx": 0.50, "cy": 0.49, "r": 0.374,
			"start_deg": 122.0, "end_deg": 58.0, "size": 0.118, "color": gold,
			"bold": true, "inward": true,
		},
	]
	_append_football(layers, 0.115, 0.515, 0.082, false)
	_append_football(layers, 0.885, 0.515, 0.082, true)
	_append_man_utd_shield(layers)
	return {"id": "ENG-MUN1", "kind": "club", "bespoke": true, "layers": layers}


static func _ball_pt(cx: float, cy: float, r: float, lx: float, ly: float, flip_x: bool) -> Vector2:
	var sx: float = -1.0 if flip_x else 1.0
	return Vector2(cx + lx * sx * r, cy + ly * r)


static func _append_football(layers: Array, cx: float, cy: float, r: float, flip_x: bool = false) -> void:
	var gold := "#fae80c"
	var red := "#e11f26"
	var ink := "#231f20"
	var outer := LogoGeometry.circle(cx, cy, r, 28)
	var inner := LogoGeometry.circle(cx, cy, r * 0.80, 28)
	layers.append({"t": "poly", "pts": outer, "fill": gold, "stroke": ink, "stroke_w": 0.013})
	layers.append({"t": "poly", "pts": inner, "fill": gold, "stroke": red, "stroke_w": 0.010})
	var seams: Array = [
		LogoGeometry.cubic_bezier(
			_ball_pt(cx, cy, r, -0.78, -0.25, flip_x), _ball_pt(cx, cy, r, -0.25, -0.45, flip_x),
			_ball_pt(cx, cy, r, 0.25, -0.45, flip_x), _ball_pt(cx, cy, r, 0.78, -0.25, flip_x), 12),
		LogoGeometry.cubic_bezier(
			_ball_pt(cx, cy, r, -0.18, -0.38, flip_x), _ball_pt(cx, cy, r, -0.34, 0.05, flip_x),
			_ball_pt(cx, cy, r, -0.26, 0.48, flip_x), _ball_pt(cx, cy, r, -0.12, 0.80, flip_x), 12),
		LogoGeometry.cubic_bezier(
			_ball_pt(cx, cy, r, 0.24, -0.38, flip_x), _ball_pt(cx, cy, r, 0.14, 0.05, flip_x),
			_ball_pt(cx, cy, r, 0.18, 0.48, flip_x), _ball_pt(cx, cy, r, 0.30, 0.80, flip_x), 12),
		LogoGeometry.cubic_bezier(
			_ball_pt(cx, cy, r, -0.80, 0.08, flip_x), _ball_pt(cx, cy, r, -0.56, 0.24, flip_x),
			_ball_pt(cx, cy, r, -0.40, 0.24, flip_x), _ball_pt(cx, cy, r, -0.28, 0.14, flip_x), 10),
		LogoGeometry.cubic_bezier(
			_ball_pt(cx, cy, r, 0.16, 0.14, flip_x), _ball_pt(cx, cy, r, 0.42, 0.26, flip_x),
			_ball_pt(cx, cy, r, 0.62, 0.16, flip_x), _ball_pt(cx, cy, r, 0.80, -0.02, flip_x), 10),
	]
	for seam_v in seams:
		layers.append({"t": "line", "pts": seam_v, "color": red, "width": 0.009})


static func _append_man_utd_shield(layers: Array) -> void:
	var red := "#e11f26"
	var gold := "#fae80c"
	var ink := "#231f20"
	var shield_outer := LogoGeometry.bezier_path([
		[Vector2(0.32, 0.29), Vector2(0.68, 0.29)],
		[Vector2(0.68, 0.29), Vector2(0.68, 0.65)],
		[Vector2(0.68, 0.65), Vector2(0.61, 0.72), Vector2(0.54, 0.755), Vector2(0.50, 0.785)],
		[Vector2(0.50, 0.785), Vector2(0.46, 0.755), Vector2(0.39, 0.72), Vector2(0.32, 0.65)],
		[Vector2(0.32, 0.65), Vector2(0.32, 0.29)],
	], 10)
	var top_band := [Vector2(0.32, 0.29), Vector2(0.68, 0.29), Vector2(0.68, 0.42), Vector2(0.32, 0.42)]
	layers.append({"t": "poly", "pts": shield_outer, "fill": gold, "stroke": ink, "stroke_w": 0.014})
	layers.append({"t": "poly", "pts": top_band, "fill": red, "clip": shield_outer})
	layers.append({"t": "line", "pts": [Vector2(0.326, 0.296), Vector2(0.674, 0.296)], "color": gold, "width": 0.008})
	layers.append({"t": "line", "pts": [Vector2(0.326, 0.394), Vector2(0.674, 0.394)], "color": gold, "width": 0.014})
	layers.append({"t": "line", "pts": [Vector2(0.326, 0.414), Vector2(0.674, 0.414)], "color": red, "width": 0.014})
	layers.append({"t": "line", "pts": shield_outer, "color": ink, "width": 0.014, "closed": true})
	_append_man_utd_ship(layers)
	_append_man_utd_devil(layers)


static func _append_man_utd_ship(layers: Array) -> void:
	var gold := "#fae80c"
	var hull := [Vector2(0.382, 0.372), Vector2(0.605, 0.372), Vector2(0.588, 0.396), Vector2(0.396, 0.396)]
	layers.append({"t": "poly", "pts": hull, "fill": gold})
	var jib := [Vector2(0.386, 0.368), Vector2(0.432, 0.312), Vector2(0.426, 0.368)]
	layers.append({"t": "poly", "pts": jib, "fill": gold})
	for mx in [0.460, 0.512, 0.562]:
		var sail := [
			Vector2(mx - 0.020, 0.318), Vector2(mx + 0.020, 0.318),
			Vector2(mx + 0.022, 0.368), Vector2(mx - 0.018, 0.368),
		]
		layers.append({"t": "poly", "pts": sail, "fill": gold})
		layers.append({"t": "line", "pts": [Vector2(mx, 0.304), Vector2(mx, 0.320)], "color": gold, "width": 0.008})
		var pennant := [Vector2(mx, 0.304), Vector2(mx + 0.016, 0.310), Vector2(mx, 0.315)]
		layers.append({"t": "poly", "pts": pennant, "fill": gold})


static func _append_man_utd_devil(layers: Array) -> void:
	var red := "#e11f26"
	var gold := "#fae80c"
	var head := [
		Vector2(0.460, 0.455), Vector2(0.450, 0.430), Vector2(0.482, 0.448),
		Vector2(0.500, 0.446), Vector2(0.518, 0.448), Vector2(0.550, 0.430),
		Vector2(0.540, 0.455), Vector2(0.554, 0.464), Vector2(0.538, 0.478),
		Vector2(0.534, 0.508), Vector2(0.500, 0.530), Vector2(0.466, 0.508),
		Vector2(0.462, 0.478), Vector2(0.446, 0.464),
	]
	var eye_l := [Vector2(0.476, 0.470), Vector2(0.494, 0.478), Vector2(0.478, 0.484)]
	var eye_r := [Vector2(0.524, 0.470), Vector2(0.506, 0.478), Vector2(0.522, 0.484)]
	var grin := [Vector2(0.490, 0.500), Vector2(0.510, 0.500), Vector2(0.500, 0.513)]
	var torso := [
		Vector2(0.462, 0.524), Vector2(0.538, 0.524),
		Vector2(0.532, 0.585), Vector2(0.526, 0.625),
		Vector2(0.474, 0.625), Vector2(0.468, 0.585),
	]
	var arm_left := [
		Vector2(0.468, 0.530), Vector2(0.432, 0.562), Vector2(0.422, 0.592),
		Vector2(0.458, 0.620), Vector2(0.472, 0.608), Vector2(0.448, 0.588),
		Vector2(0.470, 0.558),
	]
	var arm_right := [
		Vector2(0.532, 0.532), Vector2(0.588, 0.542), Vector2(0.598, 0.560),
		Vector2(0.588, 0.578), Vector2(0.566, 0.568), Vector2(0.530, 0.562),
	]
	var leg_left := [
		Vector2(0.474, 0.618), Vector2(0.502, 0.624),
		Vector2(0.498, 0.676), Vector2(0.506, 0.722),
		Vector2(0.488, 0.742), Vector2(0.470, 0.736),
		Vector2(0.472, 0.692), Vector2(0.466, 0.654),
	]
	var leg_right := [
		Vector2(0.506, 0.618), Vector2(0.530, 0.622),
		Vector2(0.558, 0.656), Vector2(0.554, 0.694),
		Vector2(0.536, 0.696), Vector2(0.530, 0.664),
		Vector2(0.508, 0.646),
	]
	var tail := LogoGeometry.cubic_bezier(
		Vector2(0.464, 0.624), Vector2(0.412, 0.630),
		Vector2(0.398, 0.555), Vector2(0.394, 0.502), 12)
	var barb := [
		Vector2(0.362, 0.488), Vector2(0.396, 0.456),
		Vector2(0.418, 0.498), Vector2(0.386, 0.516),
	]
	var prong_l := [Vector2(0.544, 0.498), Vector2(0.552, 0.456), Vector2(0.560, 0.498)]
	var prong_c := [Vector2(0.576, 0.498), Vector2(0.585, 0.440), Vector2(0.594, 0.498)]
	var prong_r := [Vector2(0.610, 0.498), Vector2(0.618, 0.456), Vector2(0.626, 0.498)]
	layers.append({"t": "line", "pts": tail, "color": red, "width": 0.020})
	layers.append({"t": "poly", "pts": barb, "fill": red})
	layers.append({"t": "poly", "pts": leg_left, "fill": red})
	layers.append({"t": "poly", "pts": leg_right, "fill": red})
	layers.append({"t": "poly", "pts": torso, "fill": red})
	layers.append({"t": "poly", "pts": arm_left, "fill": red})
	layers.append({"t": "poly", "pts": arm_right, "fill": red})
	layers.append({"t": "poly", "pts": head, "fill": red})
	layers.append({"t": "poly", "pts": eye_l, "fill": gold})
	layers.append({"t": "poly", "pts": eye_r, "fill": gold})
	layers.append({"t": "poly", "pts": grin, "fill": gold})
	layers.append({"t": "line", "pts": [Vector2(0.585, 0.492), Vector2(0.585, 0.710)], "color": red, "width": 0.014})
	layers.append({"t": "line", "pts": [Vector2(0.548, 0.496), Vector2(0.622, 0.496)], "color": red, "width": 0.014})
	layers.append({"t": "poly", "pts": prong_l, "fill": red})
	layers.append({"t": "poly", "pts": prong_c, "fill": red})
	layers.append({"t": "poly", "pts": prong_r, "fill": red})
