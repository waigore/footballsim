class_name WikiRowChart
extends RefCounted


static func paint(parent: Control, kind: String, row: Dictionary,
		palette: Dictionary = {}) -> void:
	var pal := palette if not palette.is_empty() else WikiClubPalette.neutral()
	match kind:
		"spark":
			_spark(parent, row, pal)
		"curve":
			_curve(parent, row, pal)


static func _spark(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var points: Array = row.get("points", [])
	var clubs: int = maxi(int(row.get("clubs", 0)), 2)
	if points.size() < 2:
		return
	var dim := UiTheme.color(&"dim")
	var gold := UiTheme.color(&"gold")
	var room: Vector2 = parent.size
	var cap_font: Font = UiTheme.medium()
	var cap_box: float = ChromeRhythm.box_h(cap_font, &"caption")
	var cap_asc: float = ChromeRhythm.ascent(cap_font, &"caption")
	var cap_desc: float = ChromeRhythm.descent(cap_font, &"caption")
	var header_y: float = ChromeRhythm.INSET_Y + cap_asc
	var pad_x: float = ChromeRhythm.INSET_Y
	var left_w: float = pad_x + maxf(24.0,
		ChromeRhythm.width(cap_font, "POS", &"caption") + 4.0)
	var label_room: float = maxf(left_w - pad_x - 4.0, 1.0)
	WikiRowPaint.text(parent, "Best", &"caption", true, dim,
		"BEST " + PreMatchCopy.place(int(row.get("best", 0))),
		Vector2(pad_x, header_y), maxf(room.x * 0.44 - pad_x, 1.0))
	WikiRowPaint.text_right(parent, "Worst", &"caption", true, dim,
		"WORST " + PreMatchCopy.place(int(row.get("worst", 0))), room.x - pad_x, header_y)
	var now_text := "NOW"
	var now_w: float = WikiText.width(UiTheme.bold(), now_text, &"caption")
	var now_group := 7.0 + 4.0 + now_w
	var now_x: float = maxf((room.x - now_group) * 0.5, 0.0)
	WikiText.dot(parent, "NowKey", gold, Vector2(now_x + 3.5, header_y - cap_asc * 0.3), 3.5)
	WikiRowPaint.text(parent, "NowKeyLabel", &"caption", true, gold, now_text,
		Vector2(now_x + 11.0, header_y), now_w + 4.0)
	var pos_y: float = header_y + cap_box + 2.0
	WikiRowPaint.text(parent, "Pos", &"caption", true, dim, "POS",
		Vector2(pad_x, pos_y), label_room)
	var plot_top: float = pos_y + cap_desc + 2.0
	var axis_y: float = room.y - ChromeRhythm.INSET_Y - cap_desc
	var plot_bottom: float = axis_y - cap_desc - cap_box - 2.0
	var place_text := PreMatchCopy.place(int(row.get("place", 0)))
	var place_w: float = ChromeRhythm.width(UiTheme.medium(), place_text, &"meta")
	var right_reserve: float = maxf(48.0, place_w + 18.0)
	var plot := Rect2(left_w - 2.0, plot_top,
		maxf(room.x - (left_w - 2.0) - right_reserve, 20.0),
		maxf(plot_bottom - plot_top, 12.0))
	WikiRowPaint.text(parent, "Top", &"caption", true, dim, "1",
		Vector2(pad_x, plot.position.y + cap_asc), label_room)
	WikiRowPaint.text(parent, "Bottom", &"caption", true, dim, str(clubs),
		Vector2(pad_x, plot.end.y), label_room)
	WikiText.segment(parent, "T1", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.position.y), Vector2(plot.end.x, plot.position.y), 1.0)
	WikiText.segment(parent, "T2", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), 1.0)
	var accent: Color = palette.get("bar", WikiRowPaint.fill()) \
		if bool(palette.get("themed", false)) else WikiRowPaint.accent(row, WikiRowPaint.fill())
	var laid: Array = []
	for i in range(points.size()):
		var position: int = clampi(int((points[i] as Dictionary).get("position", 1)), 1, clubs)
		var x: float = plot.position.x + plot.size.x * float(i) / float(points.size() - 1)
		var y: float = plot.position.y + plot.size.y * float(position - 1) / float(clubs - 1)
		laid.append(Vector2(x, y))
	for i in range(1, laid.size()):
		WikiText.segment(parent, "Seg%d" % i, accent, laid[i - 1], laid[i], 2.0)
	for i in range(laid.size() - 1):
		WikiText.dot(parent, "Pt%d" % i, accent, laid[i], 2.0)
	var end: Vector2 = laid[laid.size() - 1]
	WikiText.dot(parent, "End", gold, end, 4.0)
	WikiText.dot(parent, "EndInk", Color(0.02, 0.03, 0.04), end, 1.8)
	var meta_font: Font = UiTheme.medium()
	var meta_asc: float = ChromeRhythm.ascent(meta_font, &"meta")
	var place_x: float = plot.end.x + 10.0
	var place_room: float = maxf(room.x - 8.0 - place_x, 1.0)
	WikiRowPaint.text(parent, "Place", &"meta", true, gold, place_text,
		Vector2(place_x, clampf(end.y + ChromeRhythm.descent(meta_font, &"meta"),
			plot.position.y + meta_asc, maxf(plot.position.y + meta_asc, plot.end.y))),
		place_room)
	var bottom_y: float = axis_y
	WikiRowPaint.text(parent, "DayOne", &"caption", true, dim, "DAY 1",
		Vector2(plot.position.x, bottom_y), 70.0)
	var mid := "FIXTURE DAYS"
	var mid_w: float = WikiText.width(UiTheme.bold(), mid, &"caption")
	WikiRowPaint.text(parent, "FixtureDays", &"caption", true, dim, mid,
		Vector2(plot.position.x + (plot.size.x - mid_w) * 0.5, bottom_y), mid_w + 4.0)
	WikiRowPaint.text_right(parent, "Now", &"caption", true, dim, "NOW", plot.end.x, bottom_y)


static func _curve(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var dim := UiTheme.color(&"dim")
	var ink := UiTheme.color(&"text")
	var gold := UiTheme.color(&"gold")
	var accent: Color = palette.get("bar", WikiRowPaint.fill()) \
		if bool(palette.get("themed", false)) else WikiRowPaint.accent(row, WikiRowPaint.fill())
	var room: Vector2 = parent.size
	var mini := bool(row.get("mini", false))
	var potential := int(row.get("potential", 0))
	var y_min := int(row.get("y_min", 0))
	var y_max := maxi(int(row.get("y_max", 100)), y_min + 1)
	var age_min := float(row.get("age_min", 16.0))
	var age_max := maxf(float(row.get("age_max", 38.0)), age_min + 1.0)
	var font: Font = UiTheme.bold()
	var asc: float = ChromeRhythm.ascent(font, &"caption")
	var box_h: float = ChromeRhythm.box_h(font, &"caption")
	var pad_x: float = WikiText.grow_pad(&"caption")
	var legend_bottom := 16.0
	if mini:
		var title := str(row.get("title", ""))
		if title != "":
			WikiRowPaint.text(parent, "Title", &"caption", true, ink, title,
				Vector2(pad_x, WikiText.top_baseline(12.0, font, &"caption", 4.0)),
				maxf(room.x - pad_x * 2.0, 1.0))
	else:
		legend_bottom = _legend(parent, room.x, accent, potential > 0)
	var tick_w: float = maxf(26.0, WikiText.width(font, str(y_max), &"caption") + 4.0)
	WikiRowPaint.text(parent, "OvrCaption", &"caption", true, dim, "OVR",
		Vector2(pad_x, legend_bottom + asc + 1.0), tick_w)
	var plot_top := legend_bottom + box_h + 8.0
	var axis_y: float = WikiText.bottom_baseline(room.y - 5.0, room.y,
		font, &"caption", 4.0)
	var plot_bottom := maxf(axis_y - asc - 7.0, plot_top + 12.0)
	var plot_x: float = pad_x + maxf(30.0, tick_w + 2.0)
	var plot := Rect2(plot_x, plot_top, maxf(room.x - plot_x - 14.0, 20.0),
		maxf(plot_bottom - plot_top, 12.0))
	var top_base: float = plot.position.y + asc - 1.0
	WikiRowPaint.text(parent, "Top", &"caption", true, dim, str(y_max),
		Vector2(pad_x, top_base), tick_w)
	WikiRowPaint.text(parent, "Bottom", &"caption", true, dim, str(y_min),
		Vector2(pad_x, plot.end.y), tick_w)
	WikiText.segment(parent, "T1", Color(1, 1, 1, 0.05),
		plot.position, Vector2(plot.end.x, plot.position.y), 1.0)
	WikiText.segment(parent, "T2", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.end.y), plot.end, 1.0)
	var pot_y := 0.0
	if not mini and potential > 0:
		pot_y = plot.position.y + plot.size.y * (1.0 - clampf(
			(float(potential) - float(y_min)) / float(y_max - y_min), 0.0, 1.0))
		_ceiling(parent, plot, pot_y, gold)
	_curve_axes(parent, row, plot, axis_y, top_base, tick_w, age_min, age_max)
	var current: Array = row.get("current", [])
	_paint_series(parent, row, plot, age_min, age_max, y_min, y_max, accent, current)
	if current.size() == 2:
		var cx: float = plot.position.x + plot.size.x * clampf(
			(float(current[0]) - age_min) / (age_max - age_min), 0.0, 1.0)
		var cy: float = plot.position.y + plot.size.y * (1.0 - clampf(
			float(int(current[1]) - y_min) / float(y_max - y_min), 0.0, 1.0))
		var centre := Vector2(cx, cy)
		WikiText.dot(parent, "Now", gold, centre, 4.0)
		WikiText.dot(parent, "NowInk", Color(0.02, 0.03, 0.04), centre, 1.8)
		if cx >= plot.end.x - 40.0:
			WikiRowPaint.text_right(parent, "NowLabel", &"label", true, gold,
				str(int(current[1])), cx - 7.0, cy + 4.0)
		else:
			WikiRowPaint.text(parent, "NowLabel", &"label", true, gold,
				str(int(current[1])), Vector2(cx + 7.0, cy + 4.0), 34.0)
	if not mini and potential > 0:
		_potential_marker(parent, plot, potential, pot_y, gold)


static func _curve_axes(parent: Control, row: Dictionary, plot: Rect2, axis_y: float,
		top_base: float, tick_w: float, age_min: float, age_max: float) -> void:
	var font: Font = UiTheme.bold()
	var dim := UiTheme.color(&"dim")
	WikiRowPaint.text(parent, "AgeLo", &"caption", true, dim, "%d" % int(age_min),
		Vector2(plot.position.x, axis_y), maxf(30.0, tick_w))
	WikiRowPaint.text_right(parent, "AgeHi", &"caption", true, dim, "%d" % int(age_max),
		plot.end.x, axis_y)
	var age_label := "AGE"
	var age_w: float = WikiText.width(font, age_label, &"caption")
	WikiRowPaint.text(parent, "AgeCaption", &"caption", true, dim, age_label,
		Vector2(plot.position.x + (plot.size.x - age_w) * 0.5, axis_y), age_w + 4.0)
	if float(row.get("peak", 0.0)) <= 0.0:
		return
	var peak_x: float = plot.position.x + plot.size.x * clampf(
		(float(row["peak"]) - age_min) / (age_max - age_min), 0.0, 1.0)
	WikiText.segment(parent, "PeakTick", Color(1, 1, 1, 0.10),
		Vector2(peak_x, plot.position.y), Vector2(peak_x, plot.end.y), 1.0)
	var peak_room: float = maxf(44.0, WikiText.width(font, "PEAK", &"caption") + 4.0)
	if peak_x >= plot.end.x - 44.0:
		WikiRowPaint.text_right(parent, "Peak", &"caption", true, dim, "PEAK",
			peak_x - 3.0, top_base)
	else:
		WikiRowPaint.text(parent, "Peak", &"caption", true, dim, "PEAK",
			Vector2(peak_x + 3.0, top_base), peak_room)


static func _ceiling(parent: Control, plot: Rect2, pot_y: float, gold: Color) -> void:
	var ink := Color(gold.r, gold.g, gold.b, 0.32)
	var x := plot.position.x
	var index := 0
	while x < plot.end.x - 0.0001:
		var step := minf(3.0, plot.end.x - x)
		WikiText.segment(parent, "PotentialLine%d" % index, ink,
			Vector2(x, pot_y), Vector2(x + step, pot_y), 1.0)
		index += 1
		x += 7.0


static func _potential_marker(parent: Control, plot: Rect2, potential: int, pot_y: float,
		gold: Color) -> void:
	var peak := parent.get_node_or_null("Peak") as Control
	var now := parent.get_node_or_null("NowLabel") as Control
	var peak_rect := peak.get_rect().grow(2.0) if peak != null else Rect2()
	var now_rect := now.get_rect().grow(2.0) if now != null else Rect2()
	_place_potential_label(parent, plot, potential, pot_y, gold, peak_rect, now_rect)


static func _place_potential_label(parent: Control, plot: Rect2, potential: int,
		pot_y: float, gold: Color, peak_rect: Rect2, now_rect: Rect2) -> void:
	var ink := Color(gold.r, gold.g, gold.b, 0.82)
	var text := "POT %d" % potential
	var role: StringName = &"caption"
	var label := WikiText.label(parent, "PotentialLabel", role, true, ink)
	var width := WikiText.width(UiTheme.bold(), text, role)
	var ascent := WikiText.ascent(label, role)
	var height := 14.0
	var above := pot_y - 3.0
	var below := pot_y + 11.0
	var above_fits := above - ascent >= plot.position.y \
		and above - ascent + height <= plot.end.y
	var baselines: Array = [above, below] if above_fits else [below, above]
	var right := plot.end.x - 2.0
	var left := plot.position.x + 4.0
	var slots: Array = [
		{"right": right, "baseline": baselines[0]},
		{"right": right, "baseline": baselines[1]},
		{"left": left, "baseline": baselines[0]},
		{"left": left, "baseline": baselines[1]},
	]
	for raw in slots:
		var slot: Dictionary = raw
		if slot.has("right"):
			WikiText.right(label, text, float(slot["right"]), float(slot["baseline"]))
		else:
			WikiText.fill(label, text,
				Vector2(float(slot["left"]), float(slot["baseline"])), width)
		var rect := Rect2(label.position, label.size)
		if rect.position.x >= plot.position.x and rect.end.x <= plot.end.x \
				and rect.position.y >= plot.position.y and rect.end.y <= plot.end.y \
				and not rect.intersects(peak_rect) and not rect.intersects(now_rect):
			return
	label.free()


static func _legend(parent: Control, width: float, accent: Color,
		has_potential: bool = false) -> float:
	var items := [
		{"kind": "solid", "text": "HISTORY"},
		{"kind": "dash", "text": "PROJECTION"},
		{"kind": "dot", "text": "NOW"},
		{"kind": "tick", "text": "PEAK"},
	]
	if has_potential:
		items.append({"kind": "ceiling", "text": "POTENTIAL"})
	var font: Font = UiTheme.bold()
	var dim := UiTheme.color(&"dim")
	var gold := UiTheme.color(&"gold")
	var tick_ink := Color(1, 1, 1, 0.35)
	var swatch := 14.0
	var line_h: float = WikiChartLayout.curve_legend_line()
	var first_base: float = WikiText.top_baseline(13.0, font, &"caption", 4.0)
	var pad_x: float = WikiText.grow_pad(&"caption")
	var x := pad_x
	var line := 0
	var baseline := first_base
	for i in range(items.size()):
		var item: Dictionary = items[i]
		var text := str(item.get("text", ""))
		var text_w: float = WikiText.width(font, text, &"caption")
		var item_w := swatch + 4.0 + text_w
		if (width < 420.0 and i == 2) or (x > pad_x and x + item_w > width - pad_x):
			x = pad_x
			line += 1
		baseline = first_base + float(line) * line_h
		var key := "Key%d" % i
		match str(item.get("kind", "")):
			"solid":
				WikiText.block(parent, key, accent,
					Vector2(x, baseline - 4.0), Vector2(swatch, 2.0))
			"dash":
				var dash_ink := Color(accent.r, accent.g, accent.b, 0.72)
				WikiText.block(parent, key + "A", dash_ink,
					Vector2(x, baseline - 4.0), Vector2(5.0, 2.0))
				WikiText.block(parent, key + "B", dash_ink,
					Vector2(x + 9.0, baseline - 4.0), Vector2(5.0, 2.0))
			"dot":
				WikiText.dot(parent, key, gold, Vector2(x + 7.0, baseline - 3.0), 3.5)
			"tick":
				WikiText.block(parent, key, tick_ink,
					Vector2(x + 6.5, baseline - 11.0), Vector2(1.0, 11.0))
			"ceiling":
				var ceiling_ink := Color(gold.r, gold.g, gold.b, 0.72)
				WikiText.block(parent, key + "A", ceiling_ink,
					Vector2(x, baseline - 4.0), Vector2(4.0, 1.0))
				WikiText.block(parent, key + "B", ceiling_ink,
					Vector2(x + 8.0, baseline - 4.0), Vector2(4.0, 1.0))
		WikiRowPaint.text(parent, "Legend%d" % i, &"caption", true, dim, text,
			Vector2(x + swatch + 4.0, baseline), text_w + 4.0)
		x += item_w + 12.0
	return first_base + float(line) * line_h + ChromeRhythm.descent(font, &"caption")


static func _paint_series(parent: Control, row: Dictionary, plot: Rect2,
		age_min: float, age_max: float, y_min: int, y_max: int, accent: Color,
		current: Array) -> void:
	var current_age := -1.0
	if current.size() == 2:
		current_age = float(current[0])
	var older: Array = []
	for raw in row.get("history", []):
		var point: Dictionary = raw
		var age := float(point.get("age", age_min))
		if current_age >= 0.0 and age >= current_age - 0.0001:
			continue
		older.append(Vector2(age, float(point.get("ovr", 0))))
	if not older.is_empty():
		if current_age >= 0.0:
			older.append(Vector2(current_age, float(current[1])))
		var laid: Array = []
		for point in older:
			laid.append(_screen_point(point, plot, age_min, age_max, y_min, y_max))
		_solid(parent, "History", accent, laid)
	var projected: Array = []
	if current_age >= 0.0:
		projected.append(Vector2(current_age, float(current[1])))
	for raw in row.get("projection", []):
		var point: Dictionary = raw
		var age := float(point.get("age", age_min))
		if current_age >= 0.0 and age <= current_age + 0.0001:
			continue
		projected.append(Vector2(age, float(point.get("ovr", 0))))
	if projected.size() < 2:
		return
	var laid_proj: Array = []
	for point in projected:
		laid_proj.append(_screen_point(point, plot, age_min, age_max, y_min, y_max))
	_dash(parent, "Projection", Color(accent.r, accent.g, accent.b, 0.72), laid_proj)


static func _screen_point(point: Vector2, plot: Rect2, age_min: float, age_max: float,
		y_min: int, y_max: int) -> Vector2:
	var px: float = plot.position.x + plot.size.x * clampf(
		(point.x - age_min) / (age_max - age_min), 0.0, 1.0)
	var py: float = plot.position.y + plot.size.y * (1.0 - clampf(
		(point.y - float(y_min)) / float(y_max - y_min), 0.0, 1.0))
	return Vector2(px, py)


static func _solid(parent: Control, prefix: String, colour: Color, points: Array) -> void:
	if points.size() < 2:
		return
	for i in range(1, points.size()):
		WikiText.segment(parent, "%s%d" % [prefix, i], colour,
			points[i - 1], points[i], 2.0)


static func _dash(parent: Control, prefix: String, colour: Color, points: Array) -> void:
	if points.size() < 2:
		return
	var phase := 0.0
	var index := 0
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var span := b - a
		var length := span.length()
		if length <= 0.0001:
			continue
		var dir := span / length
		var pos := 0.0
		while pos < length - 0.0001:
			var cycle := fmod(phase + pos, 10.0)
			if cycle < 6.0:
				var step := minf(6.0 - cycle, length - pos)
				var start := a + dir * pos
				var finish := a + dir * (pos + step)
				if start.distance_to(finish) > 0.01:
					WikiText.segment(parent, "%s%d" % [prefix, index], colour,
						start, finish, 2.0)
					index += 1
				pos += step
			else:
				pos += minf(10.0 - cycle, length - pos)
		phase = fmod(phase + length, 10.0)
	if index == 0:
		WikiText.segment(parent, "%s0" % prefix, colour, points[0], points[1], 2.0)
