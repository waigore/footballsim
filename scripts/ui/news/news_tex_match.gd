class_name NewsTexMatch
extends RefCounted


static func draw_banner(img: Image, size: Vector2i, facts: Dictionary) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg := NewsTexPalette.opaque(UiTheme.color(&"bg"))
	var home := NewsTexPalette.palette(facts, "home_club_")
	var away := NewsTexPalette.palette(facts, "away_club_")
	var left := Color(home.bar.r, home.bar.g, home.bar.b, 0.94)
	var right := Color(away.bar.r, away.bar.g, away.bar.b, 0.94)
	NewsPixelDraw.fill_diagonal(img, Rect2i(0, 0, size.x, size.y), left, right, 0.10)
	var stripe := maxi(int(w / 12.0), 5)
	var left_stripe := NewsTexPalette.mix(home.bar, bg, 0.16)
	var right_stripe := NewsTexPalette.mix(away.bar, bg, 0.16)
	for i in range(1, 12, 2):
		var x := i * stripe
		var color := left_stripe if float(x) < float(size.x) * 0.5 else right_stripe
		NewsPixelDraw.fill_rect(img, Rect2i(x, 0, maxi(stripe / 2, 1), size.y), color)
	var glow := NewsTexPalette.mix(home.bar, NewsTexPalette.opaque(UiTheme.color(&"text")),
		0.35)
	NewsPixelDraw.stroke_line(img, Vector2(w * 0.40, h), Vector2(w * 0.60, 0.0),
		maxf(w * 0.012, 2.0), glow)
	var stats := NewsTexFacts.stats_pair(facts)
	if not stats.is_empty():
		var total := float(stats["home"]) + float(stats["away"])
		var frac := clampf(float(stats["home"]) / total, 0.0, 1.0) if total > 0.0 else 0.5
		var rect := Rect2i(int(w * 0.26), int(h * 0.82), int(w * 0.48), maxi(int(h * 0.035), 4))
		var track := NewsTexPalette.mix(UiTheme.color(&"panel_light"), bg, 0.30)
		NewsPixelDraw.bar(img, rect, frac, NewsTexPalette.opaque(home.active),
			NewsTexPalette.opaque(away.active), -1.0,
			NewsTexPalette.opaque(UiTheme.color(&"gold")))


static func draw_shotmap(img: Image, size: Vector2i, facts: Dictionary) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg_color := UiTheme.color(&"bg")
	var dark := Color(bg_color.r, bg_color.g, bg_color.b, 0.66)
	img.fill(dark)
	var pitch := Rect2i(int(w * 0.04), int(h * 0.14), int(w * 0.50), int(h * 0.72))
	var line := NewsTexPalette.mix(UiTheme.color(&"soft"), NewsTexPalette.opaque(bg_color),
		0.45)
	var lw := maxi(int(h * 0.008), 1)
	var pitch_fill := NewsTexPalette.mix(NewsTexPalette.opaque(bg_color),
		NewsTexPalette.opaque(UiTheme.color(&"panel")), 0.55)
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
	var home: Color = NewsTexPalette.palette(facts, "home_club_").active
	var away: Color = NewsTexPalette.palette(facts, "away_club_").active
	var gold := NewsTexPalette.opaque(UiTheme.color(&"gold"))
	var bright := NewsTexPalette.opaque(UiTheme.color(&"text"))
	var base := minf(float(pw), float(ph)) * 0.045
	for raw in NewsTexFacts.valid_shots(facts):
		var shot: Dictionary = raw
		var home_side := NewsTexFacts.shot_home(shot, facts)
		var sx := clampf(NewsTexFacts.to_number(shot.get("x", 0.5), 0.5), 0.0, 1.0)
		if not home_side:
			sx = 1.0 - sx
		var sy := clampf(NewsTexFacts.to_number(shot.get("y", 0.5), 0.5), 0.0, 1.0)
		var center := Vector2(px0 + sx * float(pw), py0 + sy * float(ph))
		var xg := clampf(NewsTexFacts.to_number(shot.get("xg", 0.0), 0.0), 0.0, 1.0)
		var radius := maxf(base * (0.45 + 0.85 * xg), 2.0)
		var club := NewsTexPalette.opaque(home if home_side else away)
		var goal := NewsTexFacts.truthy(shot.get("goal", false))
		var on_target := NewsTexFacts.truthy(shot.get("on_target", false)) or goal
		if goal:
			NewsPixelDraw.fill_circle(img, center, radius, bright)
			NewsPixelDraw.stroke_ring(img, center, radius + 2.0, 2.0, gold)
		elif on_target:
			NewsPixelDraw.fill_circle(img, center, radius, club)
		else:
			NewsPixelDraw.stroke_ring(img, center, radius, maxf(radius * 0.4, 1.5), club)
