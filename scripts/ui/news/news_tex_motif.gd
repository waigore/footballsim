class_name NewsTexMotif
extends RefCounted


static func render(img: Image, size: Vector2i, facts: Dictionary, motif: String) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg := NewsTexPalette.opaque(UiTheme.color(&"bg"))
	var prefix := NewsTexPalette.club_prefix(facts)
	var pal := NewsTexPalette.palette(facts, prefix) if prefix != "" else WikiClubPalette.neutral()
	var bar: Color = pal.bar
	var active: Color = pal.active
	var top := NewsTexPalette.mix(bg, bar, 0.30)
	top.a = 0.94
	var bottom := NewsTexPalette.mix(bg, bar, 0.08)
	bottom.a = 0.94
	NewsPixelDraw.fill_vertical(img, Rect2i(0, 0, size.x, size.y), top, bottom)
	var radius := maxf(w * 0.012, 3.0)
	var edge := NewsTexPalette.mix(bg, bar, 0.45)
	NewsPixelDraw.rounded_outline(img, Rect2i(1, 1, size.x - 2, size.y - 2), int(radius),
		1, edge)
	NewsPixelDraw.rounded_rect(img, Rect2i(int(w * 0.028), int(h * 0.12),
		maxi(int(w * 0.016), 4), int(h * 0.76)), 2, NewsTexPalette.opaque(active))
	var gold := NewsTexPalette.opaque(UiTheme.color(&"gold"))
	var bright := NewsTexPalette.opaque(UiTheme.color(&"text"))
	var x0 := w * 0.52
	var x1 := w * 0.94
	var y0 := h * 0.18
	var y1 := h * 0.82
	match motif:
		"dugout":
			var grid := NewsTexPalette.mix(NewsTexPalette.opaque(UiTheme.color(&"soft")),
				bg, 0.45)
			for i in range(1, 4):
				var gx := lerpf(x0, x1, float(i) / 4.0)
				NewsPixelDraw.stroke_line(img, Vector2(gx, y0), Vector2(gx, y1),
					maxf(h * 0.006, 1.0), grid)
			for j in range(1, 4):
				var gy := lerpf(y0, y1, float(j) / 4.0)
				NewsPixelDraw.stroke_line(img, Vector2(x0, gy), Vector2(x1, gy),
					maxf(h * 0.006, 1.0), grid)
		"medical":
			var track := NewsTexPalette.mix(NewsTexPalette.opaque(UiTheme.color(&"panel_light")),
				bg, 0.30)
			NewsPixelDraw.bar(img, Rect2i(int(x0), int(h * 0.64), int(x1 - x0),
				maxi(int(h * 0.05), 5)), 0.62, NewsTexPalette.opaque(active), track, -1.0,
				gold)
			for i in range(1, 4):
				var tx := lerpf(x0, x1, float(i) / 4.0)
				NewsPixelDraw.stroke_line(img, Vector2(tx, h * 0.58),
					Vector2(tx, h * 0.75), maxf(h * 0.008, 1.0),
					NewsTexPalette.mix(gold, bg, 0.35))
		"trophy":
			var center := Vector2(w * 0.73, h * 0.44)
			for i in range(12):
				var ang := TAU * float(i) / 12.0
				var dir := Vector2(cos(ang), sin(ang))
				var inner := h * 0.11
				var outer: float = h * (0.25 if i % 2 == 0 else 0.19)
				NewsPixelDraw.stroke_line(img, center + dir * inner, center + dir * outer,
					maxf(h * 0.014, 1.5), NewsTexPalette.mix(gold, bg, 0.18))
			NewsPixelDraw.stroke_ring(img, center, h * 0.075, maxf(h * 0.02, 2.0), gold)
			NewsPixelDraw.fill_circle(img, center, h * 0.035, bright)
		"milestone":
			for i in range(6):
				var bw := (x1 - x0) / 6.0 * 0.62
				var bx := x0 + float(i) * (x1 - x0) / 6.0
				var bh := h * (0.10 + 0.10 * float(i))
				var color := NewsTexPalette.mix(active, gold, float(i) / 5.0 * 0.55)
				NewsPixelDraw.rounded_rect(img, Rect2i(int(bx), int(h * 0.80 - bh),
					maxi(int(bw), 3), int(bh)), 2, NewsTexPalette.opaque(color))
		_:
			var ring_color := NewsTexPalette.mix(gold, bg, 0.35)
			NewsPixelDraw.stroke_ring(img, Vector2(w * 0.80, h * 0.34), h * 0.26,
				maxf(h * 0.014, 1.5), ring_color)
			NewsPixelDraw.stroke_ring(img, Vector2(w * 0.80, h * 0.34), h * 0.15,
				maxf(h * 0.012, 1.5), NewsTexPalette.mix(active, bg, 0.35))
			NewsPixelDraw.stroke_line(img, Vector2(w * 0.56, h * 0.82),
				Vector2(w * 0.94, h * 0.18), maxf(h * 0.012, 1.5),
				NewsTexPalette.mix(bar, bg, 0.30))
