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
	var dark_red := "#9c1910"
	var outer_ring := LogoGeometry.circle(0.50, 0.50, 0.46, 40)
	var inner_ring := LogoGeometry.circle(0.50, 0.50, 0.425, 40)
	var top_banner := LogoGeometry.bezier_path([
		[Vector2(0.14, 0.25), Vector2(0.32, 0.05), Vector2(0.68, 0.05), Vector2(0.86, 0.25)],
		[Vector2(0.86, 0.25), Vector2(0.79, 0.32)],
		[Vector2(0.79, 0.32), Vector2(0.64, 0.17), Vector2(0.36, 0.17), Vector2(0.21, 0.32)],
		[Vector2(0.21, 0.32), Vector2(0.14, 0.25)],
	], 10)
	var bot_banner := LogoGeometry.bezier_path([
		[Vector2(0.21, 0.69), Vector2(0.36, 0.83), Vector2(0.64, 0.83), Vector2(0.79, 0.69)],
		[Vector2(0.79, 0.69), Vector2(0.86, 0.76)],
		[Vector2(0.86, 0.76), Vector2(0.68, 0.95), Vector2(0.32, 0.95), Vector2(0.14, 0.76)],
		[Vector2(0.14, 0.76), Vector2(0.21, 0.69)],
	], 10)
	var layers: Array = [
		{"t": "poly", "pts": outer_ring, "fill": gold, "stroke": dark_red, "stroke_w": 0.012},
		{"t": "poly", "pts": inner_ring, "fill": red},
		{"t": "poly", "pts": top_banner, "fill": gold, "stroke": dark_red, "stroke_w": 0.012},
		{"t": "poly", "pts": bot_banner, "fill": gold, "stroke": dark_red, "stroke_w": 0.012},
		{
			"t": "text", "text": "MANCHESTER", "cx": 0.50, "cy": 0.145, "w": 0.64, "h": 0.11,
			"size": 0.072, "color": red, "bold": true,
		},
		{
			"t": "text", "text": "UNITED", "cx": 0.50, "cy": 0.855, "w": 0.54, "h": 0.11,
			"size": 0.082, "color": red, "bold": true,
		},
	]
	_append_football(layers, 0.145, 0.50, 0.062)
	_append_football(layers, 0.855, 0.50, 0.062)
	_append_man_utd_shield(layers)
	return {"id": "ENG-MUN1", "kind": "club", "bespoke": true, "layers": layers}


static func _append_football(layers: Array, cx: float, cy: float, r: float) -> void:
	layers.append({"t": "poly", "pts": LogoGeometry.circle(cx, cy, r, 18), "fill": "#ffffff", "stroke": "#1b1b1b", "stroke_w": 0.010})
	layers.append({"t": "poly", "pts": LogoGeometry.circle(cx, cy, r * 0.42, 5), "fill": "#1b1b1b"})


static func _append_man_utd_shield(layers: Array) -> void:
	var red := "#da291c"
	var gold := "#fbe122"
	var dark_red := "#7d120b"
	var shield_outer := LogoGeometry.bezier_path([
		[Vector2(0.25, 0.26), Vector2(0.75, 0.26)],
		[Vector2(0.75, 0.26), Vector2(0.75, 0.52)],
		[Vector2(0.75, 0.52), Vector2(0.74, 0.66), Vector2(0.62, 0.74), Vector2(0.50, 0.78)],
		[Vector2(0.50, 0.78), Vector2(0.38, 0.74), Vector2(0.26, 0.66), Vector2(0.25, 0.52)],
		[Vector2(0.25, 0.52), Vector2(0.25, 0.26)],
	], 10)
	var shield_inner := LogoGeometry.bezier_path([
		[Vector2(0.275, 0.282), Vector2(0.725, 0.282)],
		[Vector2(0.725, 0.282), Vector2(0.725, 0.52)],
		[Vector2(0.725, 0.52), Vector2(0.715, 0.645), Vector2(0.605, 0.718), Vector2(0.50, 0.755)],
		[Vector2(0.50, 0.755), Vector2(0.395, 0.718), Vector2(0.285, 0.645), Vector2(0.275, 0.52)],
		[Vector2(0.275, 0.52), Vector2(0.275, 0.282)],
	], 10)
	var sky_band := [Vector2(0.25, 0.26), Vector2(0.75, 0.26), Vector2(0.75, 0.445), Vector2(0.25, 0.445)]
	layers.append({"t": "poly", "pts": shield_outer, "fill": gold, "stroke": dark_red, "stroke_w": 0.010})
	layers.append({"t": "poly", "pts": shield_inner, "fill": red})
	layers.append({"t": "poly", "pts": sky_band, "fill": gold, "clip": shield_inner})
	layers.append({"t": "line", "pts": [Vector2(0.28, 0.445), Vector2(0.72, 0.445)], "color": red, "width": 0.012})
	_append_man_utd_ship(layers)
	_append_man_utd_devil(layers)


static func _append_man_utd_ship(layers: Array) -> void:
	var hull := [Vector2(0.36, 0.395), Vector2(0.64, 0.395), Vector2(0.59, 0.432), Vector2(0.41, 0.432)]
	layers.append({"t": "poly", "pts": hull, "fill": "#8c1d18"})
	for mx in [0.43, 0.50, 0.57]:
		layers.append({"t": "line", "pts": [Vector2(mx, 0.305), Vector2(mx, 0.395)], "color": "#5c110d", "width": 0.010})
		var sail := [
			Vector2(mx - 0.028, 0.322), Vector2(mx + 0.028, 0.322),
			Vector2(mx + 0.034, 0.376), Vector2(mx - 0.022, 0.376),
		]
		layers.append({"t": "poly", "pts": sail, "fill": "#ffffff", "stroke": "#8c1d18", "stroke_w": 0.007})


static func _append_man_utd_devil(layers: Array) -> void:
	var gold := "#fbe122"
	var torso := [
		Vector2(0.46, 0.535), Vector2(0.54, 0.535),
		Vector2(0.525, 0.625), Vector2(0.475, 0.625),
	]
	var legs := [
		Vector2(0.475, 0.620), Vector2(0.525, 0.620),
		Vector2(0.56, 0.710), Vector2(0.53, 0.715),
		Vector2(0.50, 0.655), Vector2(0.47, 0.715),
		Vector2(0.44, 0.710),
	]
	layers.append({"t": "poly", "pts": LogoGeometry.circle(0.50, 0.505, 0.028, 14), "fill": gold})
	layers.append({"t": "line", "pts": [Vector2(0.482, 0.485), Vector2(0.468, 0.465)], "color": gold, "width": 0.011})
	layers.append({"t": "line", "pts": [Vector2(0.518, 0.485), Vector2(0.532, 0.465)], "color": gold, "width": 0.011})
	layers.append({"t": "poly", "pts": torso, "fill": gold})
	layers.append({"t": "poly", "pts": legs, "fill": gold})
	layers.append({"t": "line", "pts": [Vector2(0.465, 0.555), Vector2(0.42, 0.605)], "color": gold, "width": 0.018})
	layers.append({"t": "line", "pts": [Vector2(0.535, 0.555), Vector2(0.585, 0.540)], "color": gold, "width": 0.018})
	layers.append({"t": "line", "pts": [Vector2(0.475, 0.635), Vector2(0.405, 0.655), Vector2(0.375, 0.625)], "color": gold, "width": 0.011})
	layers.append({"t": "line", "pts": [Vector2(0.385, 0.680), Vector2(0.640, 0.495)], "color": gold, "width": 0.013})
	layers.append({"t": "line", "pts": [Vector2(0.610, 0.480), Vector2(0.655, 0.482), Vector2(0.652, 0.525)], "color": gold, "width": 0.011})
	layers.append({"t": "line", "pts": [Vector2(0.628, 0.504), Vector2(0.665, 0.476)], "color": gold, "width": 0.011})
