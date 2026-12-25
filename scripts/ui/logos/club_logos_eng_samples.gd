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
	var gold := "#9c824a"
	var navy := "#063672"
	var red_l := "#ef0107"
	var red_r := "#c8102e"
	var outer := _arsenal_shield(0.0, 0.0, 0.0)
	var navy_sh := _arsenal_shield(0.032, 0.030, 0.028)
	var white_sh := _arsenal_shield(0.080, 0.030, 0.036)
	var red_sh := _arsenal_shield(0.098, 0.032, 0.044)
	var right_half := [Vector2(0.50, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.50, 1.0)]
	var layers: Array = [
		{"t": "poly", "pts": outer, "fill": gold},
		{"t": "poly", "pts": navy_sh, "fill": navy},
		{"t": "poly", "pts": white_sh, "fill": "#ffffff"},
		{"t": "poly", "pts": red_sh, "fill": red_l},
		{"t": "poly", "pts": right_half, "fill": red_r, "clip": red_sh},
		{"t": "line", "pts": outer, "color": gold, "width": 0.022, "closed": true},
		{
			"t": "text", "text": "Arsenal", "cx": 0.50, "cy": 0.258, "w": 0.64, "h": 0.22,
			"size": 0.168, "color": gold, "bold": true,
		},
		{
			"t": "text", "text": "Arsenal", "cx": 0.50, "cy": 0.248, "w": 0.64, "h": 0.22,
			"size": 0.168, "color": "#ffffff", "bold": true,
		},
	]
	_append_arsenal_cannon(layers, outer)
	return {"id": "ENG-ARS1", "kind": "club", "bespoke": true, "layers": layers}


static func _append_arsenal_cannon(layers: Array, outer: Array) -> void:
	var gold := "#9c824a"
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
	var red := "#da291c"
	var gold := "#fbe122"
	var ink := "#161616"
	var top_curl := LogoGeometry.symmetric_poly(LogoGeometry.bezier_path([
		[Vector2(0.36, 0.14), Vector2(0.39, 0.06), Vector2(0.46, 0.04), Vector2(0.50, 0.04)],
	], 8))
	var bot_curl := LogoGeometry.symmetric_poly(LogoGeometry.bezier_path([
		[Vector2(0.38, 0.87), Vector2(0.41, 0.94), Vector2(0.46, 0.96), Vector2(0.50, 0.96)],
	], 8))
	var scroll_left := [
		Vector2(0.06, 0.28), Vector2(0.14, 0.21), Vector2(0.18, 0.26), Vector2(0.10, 0.33),
	]
	var scroll_right := LogoGeometry.mirror_x(scroll_left)
	var top_outer := LogoGeometry.arc(0.50, 0.52, 0.435, -155.0, -25.0, 28)
	var top_inner := LogoGeometry.arc(0.50, 0.52, 0.285, -25.0, -155.0, 28)
	var top_banner: Array = []
	top_banner.append_array(top_outer)
	top_banner.append_array(top_inner)
	var bot_outer := LogoGeometry.arc(0.50, 0.49, 0.435, 30.0, 150.0, 28)
	var bot_inner := LogoGeometry.arc(0.50, 0.49, 0.285, 150.0, 30.0, 28)
	var bot_banner: Array = []
	bot_banner.append_array(bot_outer)
	bot_banner.append_array(bot_inner)
	var layers: Array = [
		{"t": "poly", "pts": top_curl, "fill": gold, "stroke": ink, "stroke_w": 0.014},
		{"t": "poly", "pts": bot_curl, "fill": gold, "stroke": ink, "stroke_w": 0.014},
		{"t": "poly", "pts": scroll_left, "fill": gold, "stroke": ink, "stroke_w": 0.012},
		{"t": "poly", "pts": scroll_right, "fill": gold, "stroke": ink, "stroke_w": 0.012},
		{"t": "poly", "pts": top_banner, "fill": gold, "stroke": ink, "stroke_w": 0.018},
		{"t": "poly", "pts": top_banner, "fill": red, "stroke": gold, "stroke_w": 0.014},
		{"t": "poly", "pts": bot_banner, "fill": gold, "stroke": ink, "stroke_w": 0.018},
		{"t": "poly", "pts": bot_banner, "fill": red, "stroke": gold, "stroke_w": 0.014},
		{
			"t": "arc_text", "text": "MANCHESTER", "cx": 0.50, "cy": 0.52, "r": 0.362,
			"start_deg": -142.0, "end_deg": -38.0, "size": 0.095, "color": gold, "bold": true,
		},
		{
			"t": "arc_text", "text": "UNITED", "cx": 0.50, "cy": 0.49, "r": 0.362,
			"start_deg": 124.0, "end_deg": 56.0, "size": 0.105, "color": gold,
			"bold": true, "inward": true,
		},
	]
	_append_football(layers, 0.12, 0.535, 0.075)
	_append_football(layers, 0.88, 0.535, 0.075)
	_append_man_utd_shield(layers)
	return {"id": "ENG-MUN1", "kind": "club", "bespoke": true, "layers": layers}


static func _append_football(layers: Array, cx: float, cy: float, r: float) -> void:
	var gold := "#fbe122"
	var red := "#da291c"
	var ink := "#161616"
	var outer := LogoGeometry.circle(cx, cy, r, 22)
	var inner := LogoGeometry.circle(cx, cy, r * 0.82, 22)
	layers.append({"t": "poly", "pts": outer, "fill": gold, "stroke": ink, "stroke_w": 0.012})
	layers.append({"t": "poly", "pts": inner, "fill": gold, "stroke": red, "stroke_w": 0.012})
	layers.append({"t": "line", "pts": [Vector2(cx - r * 0.62, cy - r * 0.22), Vector2(cx + r * 0.62, cy - r * 0.22)], "color": red, "width": 0.009})
	layers.append({"t": "line", "pts": [Vector2(cx - r * 0.22, cy - r * 0.72), Vector2(cx - r * 0.22, cy + r * 0.72)], "color": red, "width": 0.009})
	layers.append({"t": "line", "pts": [Vector2(cx + r * 0.22, cy - r * 0.72), Vector2(cx + r * 0.22, cy + r * 0.72)], "color": red, "width": 0.009})


static func _append_man_utd_shield(layers: Array) -> void:
	var red := "#da291c"
	var gold := "#fbe122"
	var ink := "#161616"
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
	layers.append({"t": "line", "pts": [Vector2(0.33, 0.405), Vector2(0.67, 0.405)], "color": gold, "width": 0.012})
	layers.append({"t": "line", "pts": [Vector2(0.33, 0.422), Vector2(0.67, 0.422)], "color": red, "width": 0.012})
	_append_man_utd_ship(layers)
	_append_man_utd_devil(layers)


static func _append_man_utd_ship(layers: Array) -> void:
	var gold := "#fbe122"
	var hull := [Vector2(0.38, 0.375), Vector2(0.60, 0.375), Vector2(0.57, 0.398), Vector2(0.40, 0.398)]
	layers.append({"t": "poly", "pts": hull, "fill": gold})
	var jib := [Vector2(0.38, 0.372), Vector2(0.435, 0.315), Vector2(0.435, 0.372)]
	layers.append({"t": "poly", "pts": jib, "fill": gold})
	for mx in [0.465, 0.515, 0.565]:
		var sail := [
			Vector2(mx - 0.020, 0.312), Vector2(mx + 0.020, 0.312),
			Vector2(mx + 0.022, 0.368), Vector2(mx - 0.018, 0.368),
		]
		layers.append({"t": "poly", "pts": sail, "fill": gold})


static func _append_man_utd_devil(layers: Array) -> void:
	var red := "#da291c"
	var head := [
		Vector2(0.455, 0.455), Vector2(0.475, 0.428), Vector2(0.488, 0.452),
		Vector2(0.512, 0.452), Vector2(0.525, 0.428), Vector2(0.545, 0.455),
		Vector2(0.535, 0.505), Vector2(0.50, 0.525), Vector2(0.465, 0.505),
	]
	var body := [
		Vector2(0.46, 0.52), Vector2(0.54, 0.52),
		Vector2(0.545, 0.62), Vector2(0.525, 0.72), Vector2(0.485, 0.745),
		Vector2(0.470, 0.68), Vector2(0.445, 0.64), Vector2(0.455, 0.56),
	]
	layers.append({"t": "poly", "pts": head, "fill": red})
	layers.append({"t": "poly", "pts": body, "fill": red})
	layers.append({"t": "line", "pts": [Vector2(0.465, 0.54), Vector2(0.42, 0.585), Vector2(0.455, 0.615)], "color": red, "width": 0.022})
	layers.append({"t": "line", "pts": [Vector2(0.535, 0.545), Vector2(0.585, 0.545)], "color": red, "width": 0.022})
	layers.append({"t": "line", "pts": [Vector2(0.455, 0.63), Vector2(0.41, 0.61), Vector2(0.40, 0.53), Vector2(0.38, 0.495)], "color": red, "width": 0.016})
	layers.append({"t": "line", "pts": [Vector2(0.582, 0.495), Vector2(0.582, 0.705)], "color": red, "width": 0.015})
	layers.append({"t": "line", "pts": [Vector2(0.552, 0.495), Vector2(0.612, 0.495)], "color": red, "width": 0.014})
	layers.append({"t": "line", "pts": [Vector2(0.552, 0.455), Vector2(0.552, 0.498)], "color": red, "width": 0.013})
	layers.append({"t": "line", "pts": [Vector2(0.582, 0.448), Vector2(0.582, 0.498)], "color": red, "width": 0.013})
	layers.append({"t": "line", "pts": [Vector2(0.612, 0.455), Vector2(0.612, 0.498)], "color": red, "width": 0.013})
