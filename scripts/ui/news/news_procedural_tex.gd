class_name NewsProceduralTex
extends RefCounted


const SIZES := {
	"hero_wide": Vector2i(512, 288),
	"hero_narrow": Vector2i(400, 250),
	"thumb": Vector2i(320, 180),
}
const KINDS := ["transfer_route", "match_shotmap", "match_banner", "dugout", "medical",
	"trophy", "milestone", "editorial"]
const TRANSFER_CHEVRON := Vector2(0.45, 0.055)
const MAX_PIPS := 8
const CLUB_PREFIXES := ["club_", "other_club_", "home_club_", "to_club_", "from_club_",
	"away_club_"]


static func size_for(bucket: String) -> Vector2i:
	return SIZES.get(bucket, SIZES["thumb"]) as Vector2i


static func normalize_kind(visual_kind: String, facts: Dictionary) -> String:
	var key := visual_kind.strip_edges().to_lower()
	match key:
		"transfer", "transfer_route":
			return "transfer_route"
		"match", "match_shotmap":
			return "match_shotmap" if shotmap_ok(facts) else "match_banner"
		"match_banner":
			return "match_banner"
		"manager", "dugout":
			return "dugout"
		"medical", "trophy", "milestone", "editorial":
			return key
	return "editorial"


static func shotmap_ok(facts: Dictionary) -> bool:
	if truthy(facts.get("summary_only", false)):
		return false
	if not truthy(facts.get("has_shot_map", false)):
		return false
	return valid_shots(facts).size() > 0


static func valid_shots(facts: Dictionary) -> Array:
	var raw: Variant = facts.get("shots", [])
	if not (raw is Array):
		return []
	var out: Array = []
	for item in raw:
		if not (item is Dictionary):
			continue
		var shot: Dictionary = item
		var x: Variant = shot.get("x", null)
		var y: Variant = shot.get("y", null)
		if not (x is int or x is float) or not (y is int or y is float):
			continue
		if not is_finite(float(x)) or not is_finite(float(y)):
			continue
		out.append(shot)
	return out


static func number(facts: Dictionary, key: String, fallback: float = 0.0) -> float:
	return _to_number(facts.get(key, fallback), fallback)


static func truthy(value: Variant) -> bool:
	if value is bool:
		return value as bool
	if value is int or value is float:
		return float(value) != 0.0
	var text := str(value).strip_edges().to_lower()
	return text == "true" or text == "1"


static func bake(article: Dictionary, facts: Dictionary, size_bucket: String,
		kind: String = "") -> ImageTexture:
	var resolved := kind
	if resolved == "":
		resolved = normalize_kind(str(article.get("visual_kind", "")), facts)
	var img := build_image(resolved, facts, size_for(size_bucket),
		int(article.get("seed", 0)), article)
	return ImageTexture.create_from_image(img)


static func build_image(kind: String, facts: Dictionary, size: Vector2i, seed: int,
		article: Dictionary = {}) -> Image:
	var w := maxi(size.x, 1)
	var h := maxi(size.y, 1)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(_opaque(UiTheme.color(&"bg")))
	var px := Vector2i(w, h)
	match kind:
		"transfer_route":
			_transfer_route(img, px, facts, seed, article)
		"match_shotmap":
			_match_shotmap(img, px, facts)
		"match_banner":
			_match_banner(img, px, facts)
		"dugout", "medical", "trophy", "milestone":
			_club_motif(img, px, facts, kind)
		_:
			_club_motif(img, px, facts, "editorial")
	return img


static func _transfer_route(img: Image, size: Vector2i, facts: Dictionary, _seed: int,
		article: Dictionary) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg := _opaque(UiTheme.color(&"bg"))
	var seller := "from_club_" if str(facts.get("from_club_id", "")) != "" else ""
	var buyer := _buyer_prefix(facts)
	var left := _opaque(UiTheme.color(&"panel_light"))
	if seller != "":
		left = _palette(facts, seller).bar
	var right := _opaque(UiTheme.color(&"panel"))
	if buyer != "":
		right = _palette(facts, buyer).bar
	var left_fill := Color(left.r, left.g, left.b, 0.94)
	var right_fill := Color(right.r, right.g, right.b, 0.94)
	NewsPixelDraw.fill_diagonal(img, Rect2i(0, 0, size.x, size.y), left_fill, right_fill,
		0.10)
	var accent := Color(bg.r, bg.g, bg.b, 0.10)
	var stripe := maxi(int(w / 14.0), 4)
	for i in range(1, 14, 2):
		NewsPixelDraw.fill_rect(img, Rect2i(i * stripe, 0, maxi(stripe / 2, 1), size.y),
			accent)
	var gold := _opaque(UiTheme.color(&"gold"))
	var chev_y := h * TRANSFER_CHEVRON.x
	for i in range(-1, 2):
		NewsPixelDraw.stroke_chevron(img, Vector2(w * 0.5 + float(i) * h * 0.075, chev_y),
			h * TRANSFER_CHEVRON.y, maxf(h * 0.024, 2.0), gold)
	var fee := number(facts, "fee", 0.0)
	var bid := number(facts, "bid", 0.0)
	if bid <= 0.0:
		bid = number(facts, "lead_bid", 0.0)
	var amount := fee if fee > 0.0 else bid
	var ask := number(facts, "ask", 0.0)
	if amount > 0.0 or ask > 0.0:
		var scale := maxf(maxf(amount, ask), 1.0)
		var fill_frac := clampf(amount / scale, 0.0, 1.0)
		var marker := clampf(ask / scale, 0.0, 1.0) if ask > 0.0 else -1.0
		var bar_rect := Rect2i(int(w * 0.12), int(h * 0.58), int(w * 0.76),
			maxi(int(h * 0.05), 5))
		var track := _mix(UiTheme.color(&"panel_light"), bg, 0.35)
		NewsPixelDraw.bar(img, bar_rect, fill_frac, gold, track, marker,
			_opaque(UiTheme.color(&"text")))
	var stages := _stage_count(article, facts)
	var radius := maxf(minf(w, h) * 0.018, 2.0)
	NewsPixelDraw.pips(img, Vector2(w * 0.12, h * 0.74), stages, MAX_PIPS, stages,
		radius, radius * 1.6, gold, _mix(UiTheme.color(&"soft"), bg, 0.55))


static func _match_banner(img: Image, size: Vector2i, facts: Dictionary) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg := _opaque(UiTheme.color(&"bg"))
	var home := _palette(facts, "home_club_")
	var away := _palette(facts, "away_club_")
	var left := Color(home.bar.r, home.bar.g, home.bar.b, 0.94)
	var right := Color(away.bar.r, away.bar.g, away.bar.b, 0.94)
	NewsPixelDraw.fill_diagonal(img, Rect2i(0, 0, size.x, size.y), left, right, 0.10)
	var stripe := maxi(int(w / 12.0), 5)
	var left_stripe := _mix(home.bar, bg, 0.16)
	var right_stripe := _mix(away.bar, bg, 0.16)
	for i in range(1, 12, 2):
		var x := i * stripe
		var color := left_stripe if float(x) < float(size.x) * 0.5 else right_stripe
		NewsPixelDraw.fill_rect(img, Rect2i(x, 0, maxi(stripe / 2, 1), size.y), color)
	var glow := _mix(home.bar, _opaque(UiTheme.color(&"text")), 0.35)
	NewsPixelDraw.stroke_line(img, Vector2(w * 0.40, h), Vector2(w * 0.60, 0.0),
		maxf(w * 0.012, 2.0), glow)
	var stats := _stats_pair(facts)
	if not stats.is_empty():
		var total := float(stats["home"]) + float(stats["away"])
		var frac := clampf(float(stats["home"]) / total, 0.0, 1.0) if total > 0.0 else 0.5
		var rect := Rect2i(int(w * 0.26), int(h * 0.82), int(w * 0.48), maxi(int(h * 0.035), 4))
		var track := _mix(UiTheme.color(&"panel_light"), bg, 0.30)
		NewsPixelDraw.bar(img, rect, frac, _opaque(home.active), _opaque(away.active),
			-1.0, _opaque(UiTheme.color(&"gold")))


static func _match_shotmap(img: Image, size: Vector2i, facts: Dictionary) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg_color := UiTheme.color(&"bg")
	var dark := Color(bg_color.r, bg_color.g, bg_color.b, 0.66)
	img.fill(dark)
	var pitch := Rect2i(int(w * 0.04), int(h * 0.14), int(w * 0.50), int(h * 0.72))
	var line := _mix(UiTheme.color(&"soft"), _opaque(bg_color), 0.45)
	var lw := maxi(int(h * 0.008), 1)
	var pitch_fill := _mix(_opaque(bg_color), _opaque(UiTheme.color(&"panel")), 0.55)
	pitch_fill.a = 0.80
	NewsPixelDraw.fill_rect(img, pitch, pitch_fill)
	NewsPixelDraw.outline_rect(img, pitch, lw, line)
	var px0 := pitch.position.x
	var py0 := pitch.position.y
	var pw := pitch.size.x
	var ph := pitch.size.y
	NewsPixelDraw.fill_rect(img, Rect2i(px0 + int(pw * 0.5) - int(lw * 0.5), py0 + lw,
		maxi(lw, 1), maxi(ph - lw * 2, 0)), line)
	NewsPixelDraw.stroke_ring(img, Vector2(px0 + pw * 0.5, py0 + ph * 0.5), ph * 0.14,
		maxf(float(lw) * 1.2, 1.0), line)
	var box_w := int(pw * 0.16)
	var box_y := py0 + int(ph * 0.22)
	var box_h := int(ph * 0.56)
	NewsPixelDraw.outline_rect(img, Rect2i(px0 + lw, box_y, box_w, box_h), lw, line)
	NewsPixelDraw.outline_rect(img, Rect2i(px0 + pw - lw - box_w, box_y, box_w, box_h),
		lw, line)
	var six_w := int(pw * 0.06)
	var six_y := py0 + int(ph * 0.36)
	var six_h := int(ph * 0.28)
	NewsPixelDraw.outline_rect(img, Rect2i(px0 + lw, six_y, six_w, six_h), lw, line)
	NewsPixelDraw.outline_rect(img, Rect2i(px0 + pw - lw - six_w, six_y, six_w, six_h),
		lw, line)
	var goal_h := int(ph * 0.16)
	var goal_y := py0 + int(ph * 0.42)
	NewsPixelDraw.fill_rect(img, Rect2i(px0, goal_y, lw * 2, goal_h), line)
	NewsPixelDraw.fill_rect(img, Rect2i(px0 + pw - lw * 2, goal_y, lw * 2, goal_h), line)
	var home: Color = _palette(facts, "home_club_").active
	var away: Color = _palette(facts, "away_club_").active
	var gold := _opaque(UiTheme.color(&"gold"))
	var bright := _opaque(UiTheme.color(&"text"))
	var base := minf(float(pw), float(ph)) * 0.045
	for raw in valid_shots(facts):
		var shot: Dictionary = raw
		var home_side := _shot_home(shot, facts)
		var sx := clampf(_to_number(shot.get("x", 0.5), 0.5), 0.0, 1.0)
		if not home_side:
			sx = 1.0 - sx
		var sy := clampf(_to_number(shot.get("y", 0.5), 0.5), 0.0, 1.0)
		var center := Vector2(px0 + sx * float(pw), py0 + sy * float(ph))
		var xg := clampf(_to_number(shot.get("xg", 0.0), 0.0), 0.0, 1.0)
		var radius := maxf(base * (0.45 + 0.85 * xg), 2.0)
		var club := _opaque(home if home_side else away)
		var goal := truthy(shot.get("goal", false))
		var on_target := truthy(shot.get("on_target", false)) or goal
		if goal:
			NewsPixelDraw.fill_circle(img, center, radius, bright)
			NewsPixelDraw.stroke_ring(img, center, radius + 2.0, 2.0, gold)
		elif on_target:
			NewsPixelDraw.fill_circle(img, center, radius, club)
		else:
			NewsPixelDraw.stroke_ring(img, center, radius, maxf(radius * 0.4, 1.5), club)


static func _club_motif(img: Image, size: Vector2i, facts: Dictionary, motif: String) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg := _opaque(UiTheme.color(&"bg"))
	var prefix := _club_prefix(facts)
	var pal := _palette(facts, prefix) if prefix != "" else WikiClubPalette.neutral()
	var bar: Color = pal.bar
	var active: Color = pal.active
	var top := _mix(bg, bar, 0.30)
	top.a = 0.94
	var bottom := _mix(bg, bar, 0.08)
	bottom.a = 0.94
	NewsPixelDraw.fill_vertical(img, Rect2i(0, 0, size.x, size.y), top, bottom)
	var radius := maxf(w * 0.012, 3.0)
	var edge := _mix(bg, bar, 0.45)
	NewsPixelDraw.rounded_outline(img, Rect2i(1, 1, size.x - 2, size.y - 2), int(radius),
		1, edge)
	NewsPixelDraw.rounded_rect(img, Rect2i(int(w * 0.028), int(h * 0.12),
		maxi(int(w * 0.016), 4), int(h * 0.76)), 2, _opaque(active))
	var gold := _opaque(UiTheme.color(&"gold"))
	var bright := _opaque(UiTheme.color(&"text"))
	var x0 := w * 0.52
	var x1 := w * 0.94
	var y0 := h * 0.18
	var y1 := h * 0.82
	match motif:
		"dugout":
			var grid := _mix(_opaque(UiTheme.color(&"soft")), bg, 0.45)
			for i in range(1, 4):
				var gx := lerpf(x0, x1, float(i) / 4.0)
				NewsPixelDraw.stroke_line(img, Vector2(gx, y0), Vector2(gx, y1),
					maxf(h * 0.006, 1.0), grid)
			for j in range(1, 4):
				var gy := lerpf(y0, y1, float(j) / 4.0)
				NewsPixelDraw.stroke_line(img, Vector2(x0, gy), Vector2(x1, gy),
					maxf(h * 0.006, 1.0), grid)
		"medical":
			var track := _mix(_opaque(UiTheme.color(&"panel_light")), bg, 0.30)
			NewsPixelDraw.bar(img, Rect2i(int(x0), int(h * 0.64), int(x1 - x0),
				maxi(int(h * 0.05), 5)), 0.62, _opaque(active), track, -1.0, gold)
			for i in range(1, 4):
				var tx := lerpf(x0, x1, float(i) / 4.0)
				NewsPixelDraw.stroke_line(img, Vector2(tx, h * 0.58),
					Vector2(tx, h * 0.75), maxf(h * 0.008, 1.0), _mix(gold, bg, 0.35))
		"trophy":
			var center := Vector2(w * 0.73, h * 0.44)
			for i in range(12):
				var ang := TAU * float(i) / 12.0
				var dir := Vector2(cos(ang), sin(ang))
				var inner := h * 0.11
				var outer: float = h * (0.25 if i % 2 == 0 else 0.19)
				NewsPixelDraw.stroke_line(img, center + dir * inner, center + dir * outer,
					maxf(h * 0.014, 1.5), _mix(gold, bg, 0.18))
			NewsPixelDraw.stroke_ring(img, center, h * 0.075, maxf(h * 0.02, 2.0), gold)
			NewsPixelDraw.fill_circle(img, center, h * 0.035, bright)
		"milestone":
			for i in range(6):
				var bw := (x1 - x0) / 6.0 * 0.62
				var bx := x0 + float(i) * (x1 - x0) / 6.0
				var bh := h * (0.10 + 0.10 * float(i))
				var color := _mix(active, gold, float(i) / 5.0 * 0.55)
				NewsPixelDraw.rounded_rect(img, Rect2i(int(bx), int(h * 0.80 - bh),
					maxi(int(bw), 3), int(bh)), 2, _opaque(color))
		_:
			var ring_color := _mix(gold, bg, 0.35)
			NewsPixelDraw.stroke_ring(img, Vector2(w * 0.80, h * 0.34), h * 0.26,
				maxf(h * 0.014, 1.5), ring_color)
			NewsPixelDraw.stroke_ring(img, Vector2(w * 0.80, h * 0.34), h * 0.15,
				maxf(h * 0.012, 1.5), _mix(active, bg, 0.35))
			NewsPixelDraw.stroke_line(img, Vector2(w * 0.56, h * 0.82),
				Vector2(w * 0.94, h * 0.18), maxf(h * 0.012, 1.5), _mix(bar, bg, 0.30))


static func _palette(facts: Dictionary, prefix: String) -> Dictionary:
	if str(facts.get(prefix + "id", "")) == "":
		return WikiClubPalette.neutral()
	var club := {"color": facts.get(prefix + "color", "")}
	var dark := str(facts.get(prefix + "color_dark", ""))
	var light := str(facts.get(prefix + "color_light", ""))
	if dark != "":
		club["color_dark"] = dark
	if light != "":
		club["color_light"] = light
	return WikiClubPalette.from_club(club)


static func _club_prefix(facts: Dictionary) -> String:
	for prefix in CLUB_PREFIXES:
		if str(facts.get(prefix + "id", "")) != "":
			return prefix
	return ""


static func _buyer_prefix(facts: Dictionary) -> String:
	if str(facts.get("to_club_id", "")) != "":
		return "to_club_"
	if str(facts.get("other_club_id", "")) != "":
		return "other_club_"
	return ""


static func _shot_home(shot: Dictionary, facts: Dictionary) -> bool:
	var club := str(shot.get("club_id", ""))
	if club != "":
		if club == str(facts.get("home_club_id", "")):
			return true
		if club == str(facts.get("away_club_id", "")):
			return false
	var team := str(shot.get("team", "")).strip_edges().to_lower()
	if team == "away" or team == "a":
		return false
	return true


static func _stats_pair(facts: Dictionary) -> Dictionary:
	if truthy(facts.get("summary_only", false)):
		return {}
	for key in ["possession", "shots", "xg"]:
		var home := number(facts, key + "_home", 0.0)
		var away := number(facts, key + "_away", 0.0)
		if (home > 0.0 or away > 0.0) and home + away > 0.0:
			return {"home": home, "away": away, "key": key}
	return {}


static func _stage_count(article: Dictionary, facts: Dictionary) -> int:
	for source in [facts, article]:
		var stages: Variant = (source as Dictionary).get("stages", null)
		if stages is Array:
			return maxi((stages as Array).size(), 1)
		var count := int(_to_number((source as Dictionary).get("stage_count", 0), 0.0))
		if count > 0:
			return count
	return 1


static func _to_number(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value) if is_finite(float(value)) else fallback
	if value is String and (value as String).strip_edges().is_valid_float():
		return (value as String).strip_edges().to_float()
	return fallback


static func _opaque(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 1.0)


static func _mix(a: Color, b: Color, t: float) -> Color:
	var k := clampf(t, 0.0, 1.0)
	return Color(lerpf(a.r, b.r, k), lerpf(a.g, b.g, k), lerpf(a.b, b.b, k), 1.0)
