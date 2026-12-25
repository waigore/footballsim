class_name LogoGeometry
extends RefCounted


static func scale_points(pts: Array, box: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	var side := minf(box.x, box.y)
	var ox := (box.x - side) * 0.5
	var oy := (box.y - side) * 0.5
	for i in range(pts.size()):
		var p: Variant = pts[i]
		var v := p as Vector2 if p is Vector2 else Vector2(float(p[0]), float(p[1]))
		out[i] = Vector2(ox + v.x * side, oy + v.y * side)
	return out


static func circle(cx: float, cy: float, r: float, segments: int = 36) -> Array:
	var n := maxi(segments, 8)
	var out: Array = []
	for i in range(n):
		var a := TAU * float(i) / float(n)
		out.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	return out


static func ellipse(cx: float, cy: float, rx: float, ry: float,
		rot_deg: float = 0.0, segments: int = 36) -> Array:
	var n := maxi(segments, 8)
	var rot := deg_to_rad(rot_deg)
	var c := cos(rot)
	var s := sin(rot)
	var out: Array = []
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var lx := cos(a) * rx
		var ly := sin(a) * ry
		out.append(Vector2(cx + lx * c - ly * s, cy + lx * s + ly * c))
	return out


static func arc(cx: float, cy: float, r: float, start_deg: float, end_deg: float,
		segments: int = 24) -> Array:
	var n := maxi(segments, 4)
	var a0 := deg_to_rad(start_deg)
	var a1 := deg_to_rad(end_deg)
	var out: Array = []
	for i in range(n + 1):
		var t := float(i) / float(n)
		var a := lerpf(a0, a1, t)
		out.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	return out


static func star(cx: float, cy: float, r_outer: float, r_inner: float,
		points: int = 5, rot_deg: float = -90.0) -> Array:
	var n := maxi(points, 3)
	var base := deg_to_rad(rot_deg)
	var out: Array = []
	for i in range(n * 2):
		var a := base + PI * float(i) / float(n)
		var r := r_outer if (i % 2) == 0 else r_inner
		out.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	return out


static func cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
		steps: int = 12) -> Array:
	var n := maxi(steps, 2)
	var out: Array = []
	for i in range(n + 1):
		var t := float(i) / float(n)
		var u := 1.0 - t
		var pt := (u * u * u) * p0 + (3.0 * u * u * t) * p1 + (3.0 * u * t * t) * p2 + (t * t * t) * p3
		out.append(pt)
	return out


static func bezier_path(segments: Array, steps: int = 10) -> Array:
	var out: Array = []
	for seg_v in segments:
		var seg: Array = seg_v
		if seg.size() == 2:
			var a := _vec(seg[0])
			var b := _vec(seg[1])
			if out.is_empty() or (out[out.size() - 1] as Vector2).distance_to(a) > 0.0001:
				out.append(a)
			out.append(b)
		elif seg.size() == 4:
			var curve := cubic_bezier(_vec(seg[0]), _vec(seg[1]), _vec(seg[2]), _vec(seg[3]), steps)
			var start_i := 1 if (not out.is_empty() and (out[out.size() - 1] as Vector2).distance_to(curve[0]) <= 0.0001) else 0
			for i in range(start_i, curve.size()):
				out.append(curve[i])
	return out


static func shield(kind: String = "classic", inset: float = 0.0) -> Array:
	var s := clampf(1.0 - inset * 2.0, 0.2, 1.0)
	var raw: Array = []
	match kind:
		"modern":
			raw = bezier_path([
				[Vector2(0.14, 0.14), Vector2(0.32, 0.07), Vector2(0.68, 0.07), Vector2(0.86, 0.14)],
				[Vector2(0.86, 0.14), Vector2(0.87, 0.56), Vector2(0.76, 0.80), Vector2(0.50, 0.94)],
				[Vector2(0.50, 0.94), Vector2(0.24, 0.80), Vector2(0.13, 0.56), Vector2(0.14, 0.14)],
			], 12)
		"rounded":
			raw = bezier_path([
				[Vector2(0.16, 0.12), Vector2(0.84, 0.12)],
				[Vector2(0.84, 0.12), Vector2(0.86, 0.62), Vector2(0.76, 0.86), Vector2(0.50, 0.92)],
				[Vector2(0.50, 0.92), Vector2(0.24, 0.86), Vector2(0.14, 0.62), Vector2(0.16, 0.12)],
			], 10)
		"diamond":
			raw = [
				Vector2(0.50, 0.06), Vector2(0.90, 0.50),
				Vector2(0.50, 0.94), Vector2(0.10, 0.50),
			]
		_:
			raw = bezier_path([
				[Vector2(0.14, 0.10), Vector2(0.86, 0.10)],
				[Vector2(0.86, 0.10), Vector2(0.86, 0.50)],
				[Vector2(0.86, 0.50), Vector2(0.85, 0.72), Vector2(0.69, 0.85), Vector2(0.50, 0.94)],
				[Vector2(0.50, 0.94), Vector2(0.31, 0.85), Vector2(0.15, 0.72), Vector2(0.14, 0.50)],
				[Vector2(0.14, 0.50), Vector2(0.14, 0.10)],
			], 10)
	if inset <= 0.0:
		return raw
	var scaled: Array = []
	for p in raw:
		var v: Vector2 = p
		scaled.append(Vector2(0.5 + (v.x - 0.5) * s, 0.5 + (v.y - 0.5) * s))
	return scaled


static func band_polys(pattern: String) -> Array:
	var out: Array = []
	match pattern:
		"halves":
			out.append([Vector2(0.5, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.5, 1.0)])
		"stripes":
			for i in range(1, 5, 2):
				var x0 := float(i) / 5.0
				var x1 := float(i + 1) / 5.0
				out.append([Vector2(x0, 0.0), Vector2(x1, 0.0), Vector2(x1, 1.0), Vector2(x0, 1.0)])
		"hoops":
			for i in range(1, 5, 2):
				var y0 := float(i) / 5.0
				var y1 := float(i + 1) / 5.0
				out.append([Vector2(0.0, y0), Vector2(1.0, y0), Vector2(1.0, y1), Vector2(0.0, y1)])
		"sash":
			out.append([
				Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(1.0, 0.76),
				Vector2(1.0, 1.0), Vector2(0.76, 1.0), Vector2(0.0, 0.24),
			])
		"chevron":
			out.append([
				Vector2(0.0, 0.34), Vector2(0.5, 0.56), Vector2(1.0, 0.34),
				Vector2(1.0, 0.50), Vector2(0.5, 0.72), Vector2(0.0, 0.50),
			])
		_:
			pass
	return out


static func _vec(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	return Vector2(float(v[0]), float(v[1]))


static func arc_text_layers(text: String, cx: float, cy: float, r: float,
		start_deg: float, end_deg: float, size: float, color: String,
		bottom: bool = false) -> Array:
	var out: Array = []
	var n := text.length()
	if n == 0:
		return out
	for i in range(n):
		var ch := text.substr(i, 1)
		if ch == " ":
			continue
		var t := 0.5 if n == 1 else float(i) / float(n - 1)
		var deg := lerpf(start_deg, end_deg, t)
		var rad := deg_to_rad(deg)
		var rot := deg - 90.0 if bottom else deg + 90.0
		out.append({
			"t": "text",
			"text": ch,
			"cx": cx + cos(rad) * r,
			"cy": cy + sin(rad) * r,
			"w": size * 1.4,
			"h": size * 1.4,
			"size": size,
			"color": color,
			"bold": true,
			"rot": rot,
		})
	return out
