class_name Kits
extends RefCounted


const WHITE := Color("#f4f4f2")
const BLACK := Color("#141a1f")
const CHANGE_YELLOW := Color("#f2d24b")


static func assign(teams: Array) -> void:
	var home: Dictionary = teams[0]["data"]
	var away: Dictionary = teams[1]["data"]
	var home_kit := _primary(home)
	var away_kit := _away_kit(away, home_kit["shirt"])
	teams[0]["kit"] = home_kit
	teams[1]["kit"] = away_kit


static func _primary(data: Dictionary) -> Dictionary:
	var shirt: Color = data.get("color", WHITE)
	var shorts: Color = data.get("shorts", WHITE)
	return {"shirt": shirt, "shorts": shorts}


static func _away_kit(data: Dictionary, avoid: Color) -> Dictionary:
	var configured: Variant = data.get("away_kits", [])
	if configured is Array and not (configured as Array).is_empty():
		for raw in (configured as Array):
			if raw is Dictionary:
				var shirt: Color = (raw as Dictionary).get("shirt", WHITE)
				var shorts: Color = (raw as Dictionary).get("shorts", WHITE)
				if not clash(shirt, avoid):
					return {"shirt": shirt, "shorts": shorts,
						"pattern": str((raw as Dictionary).get("pattern", "solid"))}
		var home_kit := _primary(data)
		if not clash(home_kit["shirt"], avoid):
			return home_kit
		return _change_kit(data, avoid)
	var primary := _primary(data)
	if not clash(primary["shirt"], avoid):
		return primary
	return _change_kit(data, avoid)


static func shirt(team: Dictionary) -> Color:
	var kit: Dictionary = team.get("kit", {})
	if kit.has("shirt"):
		return kit["shirt"]
	return team["data"]["color"]


static func clash(a: Color, b: Color) -> bool:
	var la: float = a.get_luminance()
	var lb: float = b.get_luminance()
	if absf(la - lb) >= 0.22:
		return false
	var dh: float = absf(a.h - b.h)
	dh = minf(dh, 1.0 - dh)
	if a.s < 0.16 and b.s < 0.16:
		return absf(la - lb) < 0.12
	return dh < 0.10 and a.s > 0.25 and b.s > 0.25


static func _change_kit(data: Dictionary, avoid: Color) -> Dictionary:
	var primary: Color = data.get("color", WHITE)
	var shorts: Color = data.get("shorts", WHITE)
	var dark: Color = data.get("color_dark", BLACK)
	var light: Color = data.get("color_light", WHITE)
	var cands := [
		{"shirt": shorts, "shorts": primary},
		{"shirt": light.lightened(0.25), "shorts": dark},
		{"shirt": WHITE, "shorts": dark},
		{"shirt": CHANGE_YELLOW, "shorts": dark},
		{"shirt": BLACK, "shorts": WHITE},
	]
	for c in cands:
		if not clash(c["shirt"], avoid):
			return c
	return {"shirt": CHANGE_YELLOW, "shorts": dark}


static func ink(shirt: Color) -> Color:
	return Color(0.08, 0.12, 0.16, 0.96) if shirt.get_luminance() > 0.55 else Color(1, 1, 1, 0.96)
