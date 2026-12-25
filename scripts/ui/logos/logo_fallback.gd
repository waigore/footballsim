class_name LogoFallback
extends RefCounted


const CLUB_PATTERNS := ["stripes", "halves", "sash", "hoops", "chevron", "solid"]
const SHIELD_KINDS := ["classic", "modern", "rounded"]


static func club_spec(club_id: String, club: Dictionary = {}) -> Dictionary:
	var primary := _hex(club.get("color", "#c8102e"), "#c8102e")
	var dark := _hex(club.get("color_dark", ""), "")
	var secondary := _hex(club.get("shorts", "#ffffff"), "#ffffff")
	var p_col := Color.from_string(primary, Color(0.78, 0.06, 0.18))
	var s_col := Color.from_string(secondary, Color.WHITE)
	if Kits.clash(p_col, s_col):
		secondary = Kits.ink(p_col).to_html(false)
	var border := dark if dark != "" else p_col.darkened(0.35).to_html(false)
	var h := _stable_hash(club_id)
	var pattern := str(club.get("pattern", ""))
	if pattern == "":
		pattern = CLUB_PATTERNS[h % CLUB_PATTERNS.size()]
	var shield_kind: String = SHIELD_KINDS[(h / 7) % SHIELD_KINDS.size()]
	var abbr := str(club.get("abbr", club.get("short", club_id))).strip_edges().to_upper().left(4)
	var shield_pts := LogoGeometry.shield(shield_kind, 0.0)
	var inner_pts := LogoGeometry.shield(shield_kind, 0.05)
	var layers: Array = [
		{"t": "poly", "pts": shield_pts, "fill": border},
		{"t": "poly", "pts": inner_pts, "fill": primary},
	]
	for band in LogoGeometry.band_polys(pattern):
		layers.append({"t": "poly", "pts": band, "fill": secondary, "clip": inner_pts})
	layers.append({
		"t": "line", "pts": shield_pts, "color": "#f5f5f5", "width": 0.024, "closed": true,
	})
	if abbr != "":
		layers.append({
			"t": "poly",
			"pts": [Vector2(0.18, 0.34), Vector2(0.82, 0.34), Vector2(0.82, 0.58), Vector2(0.18, 0.58)],
			"fill": "#0d131a", "alpha": 0.82, "clip": inner_pts,
		})
		layers.append({
			"t": "text", "text": abbr, "cx": 0.5, "cy": 0.46, "w": 0.62, "h": 0.24,
			"size": 0.20, "color": "#f7f9fb", "bold": true,
		})
	return {"id": club_id, "kind": "club", "bespoke": false, "layers": layers}


static func competition_spec(comp_id: String, comp: Dictionary = {}) -> Dictionary:
	var kind := str(comp.get("kind", ""))
	if kind == "":
		kind = "cup" if _looks_like_cup(comp_id, str(comp.get("name", ""))) else "league"
	var short_name := str(comp.get("short_name", comp.get("name", comp_id))).strip_edges().to_upper()
	var code := _comp_code(comp_id, short_name)
	var accent := _comp_accent(comp_id, kind)
	if kind == "cup":
		return _cup_fallback(comp_id, code, accent)
	return _league_fallback(comp_id, code, accent)


static func _cup_fallback(comp_id: String, code: String, accent: String) -> Dictionary:
	var outer := LogoGeometry.circle(0.5, 0.5, 0.45, 36)
	var inner := LogoGeometry.circle(0.5, 0.5, 0.39, 36)
	var cup_bowl := [
		Vector2(0.33, 0.23), Vector2(0.67, 0.23), Vector2(0.62, 0.45),
		Vector2(0.54, 0.53), Vector2(0.46, 0.53), Vector2(0.38, 0.45),
	]
	var cup_base := [
		Vector2(0.46, 0.53), Vector2(0.54, 0.53), Vector2(0.56, 0.64),
		Vector2(0.63, 0.68), Vector2(0.63, 0.72), Vector2(0.37, 0.72),
		Vector2(0.37, 0.68), Vector2(0.44, 0.64),
	]
	var layers: Array = [
		{"t": "poly", "pts": outer, "fill": accent},
		{"t": "poly", "pts": inner, "fill": "#101a26"},
		{"t": "line", "pts": LogoGeometry.arc(0.32, 0.34, 0.075, 95.0, 265.0, 12), "color": accent, "width": 0.030},
		{"t": "line", "pts": LogoGeometry.arc(0.68, 0.34, 0.075, -85.0, 85.0, 12), "color": accent, "width": 0.030},
		{"t": "poly", "pts": cup_bowl, "fill": accent},
		{"t": "poly", "pts": cup_base, "fill": accent},
		{"t": "poly", "pts": LogoGeometry.star(0.5, 0.16, 0.050, 0.022, 5), "fill": "#fff4cc"},
		{"t": "text", "text": code, "cx": 0.5, "cy": 0.80, "w": 0.56, "h": 0.14, "size": 0.115, "color": "#f7f9fb", "bold": true},
	]
	return {"id": comp_id, "kind": "competition", "bespoke": false, "layers": layers}


static func _league_fallback(comp_id: String, code: String, accent: String) -> Dictionary:
	var shield_pts := LogoGeometry.shield("modern", 0.0)
	var inner_pts := LogoGeometry.shield("modern", 0.055)
	var crown := [
		Vector2(0.32, 0.32), Vector2(0.36, 0.19), Vector2(0.44, 0.27),
		Vector2(0.50, 0.17), Vector2(0.56, 0.27), Vector2(0.64, 0.19),
		Vector2(0.68, 0.32),
	]
	var layers: Array = [
		{"t": "poly", "pts": shield_pts, "fill": accent},
		{"t": "poly", "pts": inner_pts, "fill": "#121d2b"},
		{"t": "poly", "pts": crown, "fill": accent},
		{"t": "poly", "pts": LogoGeometry.circle(0.5, 0.67, 0.11, 20), "fill": "#f4f6f8"},
		{"t": "poly", "pts": LogoGeometry.star(0.5, 0.67, 0.06, 0.03, 5), "fill": "#121d2b"},
		{"t": "text", "text": code, "cx": 0.5, "cy": 0.45, "w": 0.64, "h": 0.20, "size": 0.18, "color": "#ffffff", "bold": true},
	]
	return {"id": comp_id, "kind": "competition", "bespoke": false, "layers": layers}


static func _comp_accent(comp_id: String, kind: String) -> String:
	var palette := ["#f7c948", "#3b82f6", "#e11d48", "#10b981", "#8b5cf6", "#f97316"]
	if kind == "cup":
		return "#f7c948"
	return palette[_stable_hash(comp_id) % palette.size()]


static func _comp_code(comp_id: String, short_name: String) -> String:
	var clean := comp_id.strip_edges().to_upper()
	if clean != "" and clean.length() <= 5:
		return clean
	var words := short_name.split(" ", false)
	var out := ""
	for w in words:
		out += w.left(1)
		if out.length() >= 4:
			break
	return out if out != "" else clean.left(4)


static func _looks_like_cup(comp_id: String, comp_name: String) -> bool:
	var joined := (comp_id + " " + comp_name).to_lower()
	for token in ["cup", "pokal", "copa", "coppa", "coupe", "taça", "taca", "beker", "shield", "super", "trofeo", "trophy", "kupa", "puchar"]:
		if joined.contains(token):
			return true
	return false


static func _hex(value: Variant, fallback: String) -> String:
	if value is Color:
		return "#" + (value as Color).to_html(false)
	var s := str(value).strip_edges()
	if s == "":
		return fallback
	return s if s.begins_with("#") else "#" + s


static func _stable_hash(text: String) -> int:
	var h := 2166136261
	for i in range(text.length()):
		h = int((h ^ text.unicode_at(i)) * 16777619) & 0x7fffffff
	return h
