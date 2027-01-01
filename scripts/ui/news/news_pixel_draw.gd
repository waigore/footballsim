class_name NewsPixelDraw
extends RefCounted


static func fill_rect(img: Image, rect: Rect2i, color: Color) -> void:
	var r := clamp_rect(img, rect)
	if r.size.x <= 0 or r.size.y <= 0:
		return
	if color.a >= 0.999:
		img.fill_rect(r, color)
		return
	for y in range(r.position.y, r.position.y + r.size.y):
		for x in range(r.position.x, r.position.x + r.size.x):
			blend_pixel(img, x, y, color)


static func fill_vertical(img: Image, rect: Rect2i, top: Color, bottom: Color) -> void:
	var r := clamp_rect(img, rect)
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var span := float(maxi(r.size.y - 1, 1))
	for y in range(r.position.y, r.position.y + r.size.y):
		var t := float(y - r.position.y) / span
		img.fill_rect(Rect2i(r.position.x, y, r.size.x, 1), top.lerp(bottom, t))


static func fill_diagonal(img: Image, rect: Rect2i, left: Color, right: Color,
		slant: float = 0.0) -> void:
	var r := clamp_rect(img, rect)
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var span := float(maxi(r.size.y - 1, 1))
	for y in range(r.position.y, r.position.y + r.size.y):
		var t := float(y - r.position.y) / span
		var edge := 0.5 + slant * (0.5 - t)
		var split := r.position.x + int(round(clampf(edge, 0.0, 1.0) * float(r.size.x)))
		var left_w := clampi(split - r.position.x, 0, r.size.x)
		if left_w > 0:
			img.fill_rect(Rect2i(r.position.x, y, left_w, 1), left)
		if left_w < r.size.x:
			img.fill_rect(Rect2i(r.position.x + left_w, y, r.size.x - left_w, 1), right)


static func rounded_rect(img: Image, rect: Rect2i, radius: int, color: Color) -> void:
	var r := clamp_rect(img, rect)
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var rad := float(clampi(radius, 0, mini(r.size.x, r.size.y) / 2))
	if rad <= 0.0:
		fill_rect(img, r, color)
		return
	for y in range(r.position.y, r.position.y + r.size.y):
		var span := _span(r, rad, y)
		if span.y > span.x:
			img.fill_rect(Rect2i(span.x, y, span.y - span.x, 1), color)


static func rounded_outline(img: Image, rect: Rect2i, radius: int, width: int,
		color: Color) -> void:
	var r := clamp_rect(img, rect)
	if r.size.x <= 0 or r.size.y <= 0 or width <= 0:
		return
	var rad := float(clampi(radius, 0, mini(r.size.x, r.size.y) / 2))
	var inset := mini(width, mini(r.size.x, r.size.y) / 2)
	var inner := Rect2i(r.position + Vector2i(inset, inset),
		r.size - Vector2i(inset * 2, inset * 2))
	var inner_rad := maxf(rad - float(inset), 0.0)
	for y in range(r.position.y, r.position.y + r.size.y):
		var outer := _span(r, rad, y)
		if inner.size.x <= 0 or inner.size.y <= 0 \
				or y < inner.position.y or y >= inner.position.y + inner.size.y:
			if outer.y > outer.x:
				img.fill_rect(Rect2i(outer.x, y, outer.y - outer.x, 1), color)
			continue
		var hole := _span(inner, inner_rad, y)
		if hole.x > outer.x:
			img.fill_rect(Rect2i(outer.x, y, hole.x - outer.x, 1), color)
		if outer.y > hole.y:
			img.fill_rect(Rect2i(hole.y, y, outer.y - hole.y, 1), color)


static func outline_rect(img: Image, rect: Rect2i, width: int, color: Color) -> void:
	if width <= 0:
		return
	var r := clamp_rect(img, rect)
	if r.size.x <= 0 or r.size.y <= 0:
		return
	fill_rect(img, Rect2i(r.position.x, r.position.y, r.size.x, width), color)
	fill_rect(img, Rect2i(r.position.x, r.position.y + r.size.y - width, r.size.x, width),
		color)
	fill_rect(img, Rect2i(r.position.x, r.position.y + width, width,
		maxi(r.size.y - width * 2, 0)), color)
	fill_rect(img, Rect2i(r.position.x + r.size.x - width, r.position.y + width, width,
		maxi(r.size.y - width * 2, 0)), color)


static func bar(img: Image, rect: Rect2i, frac: float, fill: Color, track: Color,
		marker_frac: float, marker: Color) -> void:
	var r := clamp_rect(img, rect)
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var rad := mini(r.size.y / 2, 4)
	rounded_rect(img, r, rad, track)
	var amount := clampf(frac, 0.0, 1.0)
	var fill_w := int(round(float(r.size.x) * amount))
	if fill_w > 0:
		rounded_rect(img, Rect2i(r.position.x, r.position.y, fill_w, r.size.y), rad, fill)
	if marker_frac >= 0.0:
		var mx := r.position.x + int(round(float(r.size.x) * clampf(marker_frac, 0.0, 1.0)))
		mx = clampi(mx - 1, r.position.x, r.position.x + r.size.x - 2)
		img.fill_rect(Rect2i(mx, r.position.y - 2, 2, r.size.y + 4), marker)


static func fill_circle(img: Image, center: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.0:
		return
	var r2 := radius * radius
	var x0 := int(floor(center.x - radius))
	var x1 := int(ceil(center.x + radius))
	var y0 := int(floor(center.y - radius))
	var y1 := int(ceil(center.y + radius))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := float(x) + 0.5 - center.x
			var dy := float(y) + 0.5 - center.y
			if dx * dx + dy * dy <= r2:
				blend_pixel(img, x, y, color)


static func stroke_ring(img: Image, center: Vector2, radius: float, thickness: float,
		color: Color) -> void:
	if radius <= 0.0 or thickness <= 0.0:
		return
	var outer := radius + thickness * 0.5
	var inner := maxf(radius - thickness * 0.5, 0.0)
	var o2 := outer * outer
	var i2 := inner * inner
	var x0 := int(floor(center.x - outer))
	var x1 := int(ceil(center.x + outer))
	var y0 := int(floor(center.y - outer))
	var y1 := int(ceil(center.y + outer))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := float(x) + 0.5 - center.x
			var dy := float(y) + 0.5 - center.y
			var d2 := dx * dx + dy * dy
			if d2 <= o2 and d2 >= i2:
				blend_pixel(img, x, y, color)


static func stroke_line(img: Image, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	if width <= 0.0:
		return
	var half := width * 0.5
	var x0 := int(floor(minf(a.x, b.x) - half))
	var x1 := int(ceil(maxf(a.x, b.x) + half))
	var y0 := int(floor(minf(a.y, b.y) - half))
	var y1 := int(ceil(maxf(a.y, b.y) + half))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			if _seg_dist(p, a, b) <= half:
				blend_pixel(img, x, y, color)


static func stroke_chevron(img: Image, center: Vector2, span: float, thickness: float,
		color: Color, direction: float = 1.0) -> void:
	var back := center.x - span * direction
	var mid := center.x + span * direction
	stroke_line(img, Vector2(back, center.y - span), Vector2(mid, center.y), thickness, color)
	stroke_line(img, Vector2(mid, center.y), Vector2(back, center.y + span), thickness, color)


static func pips(img: Image, origin: Vector2, count: int, max_pips: int, filled: int,
		radius: float, gap: float, on: Color, off: Color) -> void:
	var total := mini(maxi(count, 1), maxi(max_pips, 0))
	for i in range(total):
		var center := Vector2(origin.x + float(i) * (radius * 2.0 + gap) + radius, origin.y)
		fill_circle(img, center, radius, on if i < filled else off)
	if count > max_pips and max_pips > 0:
		var cap_center := Vector2(origin.x + float(total) * (radius * 2.0 + gap) + radius,
			origin.y)
		var arm := radius * 0.7
		stroke_line(img, cap_center - Vector2(arm, 0.0), cap_center + Vector2(arm, 0.0),
			maxf(radius * 0.45, 1.0), on)
		stroke_line(img, cap_center - Vector2(0.0, arm), cap_center + Vector2(0.0, arm),
			maxf(radius * 0.45, 1.0), on)


static func blend_pixel(img: Image, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	if color.a >= 0.999:
		img.set_pixel(x, y, color)
		return
	if color.a <= 0.001:
		return
	var base := img.get_pixel(x, y)
	var a := color.a
	var out_a := a + base.a * (1.0 - a)
	if out_a <= 0.0001:
		img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
		return
	var r := (color.r * a + base.r * base.a * (1.0 - a)) / out_a
	var g := (color.g * a + base.g * base.a * (1.0 - a)) / out_a
	var b := (color.b * a + base.b * base.a * (1.0 - a)) / out_a
	img.set_pixel(x, y, Color(r, g, b, out_a))


static func clamp_rect(img: Image, rect: Rect2i) -> Rect2i:
	var x0 := maxi(rect.position.x, 0)
	var y0 := maxi(rect.position.y, 0)
	var x1 := mini(rect.position.x + rect.size.x, img.get_width())
	var y1 := mini(rect.position.y + rect.size.y, img.get_height())
	return Rect2i(x0, y0, maxi(x1 - x0, 0), maxi(y1 - y0, 0))


static func _span(rect: Rect2i, radius: float, y: int) -> Vector2i:
	var left := rect.position.x
	var right := rect.position.x + rect.size.x
	if radius <= 0.0:
		return Vector2i(left, right)
	var half_h := float(rect.size.y) * 0.5
	var dy := absf(float(y) + 0.5 - (float(rect.position.y) + half_h))
	var edge := dy - (half_h - radius)
	if edge <= 0.0:
		return Vector2i(left, right)
	if edge >= radius:
		return Vector2i(left, left)
	var inset := radius - sqrt(maxf(radius * radius - edge * edge, 0.0))
	var cut := int(ceil(inset))
	return Vector2i(left + cut, right - cut)


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 <= 0.000001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
