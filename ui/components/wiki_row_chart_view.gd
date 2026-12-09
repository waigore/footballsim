class_name WikiRowChartView
extends RefCounted


static func paint_spark(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var points: Array = data.get("points", [])
	var clubs: int = maxi(int(data.get("clubs", 0)), 2)
	if points.size() < 2:
		return
	var dim := UiTheme.color(&"dim")
	canvas.text("Best", 9, true, dim,
		"BEST " + PreMatchCopy.place(int(data.get("best", 0))),
		Vector2(0.0, 12.0), canvas.size.x * 0.5)
	canvas.text_right("Worst", 9, true, dim,
		"WORST " + PreMatchCopy.place(int(data.get("worst", 0))), canvas.size.x, 12.0)
	var plot := Rect2(22.0, 24.0, maxf(canvas.size.x - 22.0 - 48.0, 20.0),
		maxf(canvas.size.y - 36.0, 12.0))
	canvas.text("Top", 10, true, dim, "1", Vector2(0.0, plot.position.y + 8.0), 20.0)
	canvas.text("Bottom", 10, true, dim, str(clubs), Vector2(0.0, plot.end.y), 20.0)
	canvas.segment("T1", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.position.y), Vector2(plot.end.x, plot.position.y), 1.0)
	canvas.segment("T2", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), 1.0)
	var accent := Color(str(data.get("accent", ""))) if str(data.get("accent", "")) != "" \
		else WikiRowCanvas.spark_fill()
	var laid: Array = []
	for i in range(points.size()):
		var position: int = clampi(int((points[i] as Dictionary).get("position", 1)), 1, clubs)
		var x: float = plot.position.x + plot.size.x * float(i) / float(points.size() - 1)
		var y: float = plot.position.y + plot.size.y * float(position - 1) / float(clubs - 1)
		laid.append(Vector2(x, y))
	for i in range(1, laid.size()):
		canvas.segment("Seg%d" % i, accent, laid[i - 1], laid[i], 2.0)
	for i in range(laid.size() - 1):
		canvas.dot("Pt%d" % i, accent, laid[i], 2.0)
	var end: Vector2 = laid[laid.size() - 1]
	canvas.dot("End", UiTheme.color(&"gold"), end, 4.0)
	canvas.dot("EndInk", Color(0.02, 0.03, 0.04), end, 1.8)
	canvas.text("Place", 12, true, UiTheme.color(&"gold"),
		PreMatchCopy.place(int(data.get("place", 0))),
		Vector2(plot.end.x + 10.0, clampf(end.y + 4.0, plot.position.y + 10.0, plot.end.y)),
		40.0)


static func paint_curve(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var dim := UiTheme.color(&"dim")
	var accent := Color(str(data.get("accent", ""))) if str(data.get("accent", "")) != "" \
		else WikiRowCanvas.spark_fill()
	var y_min := int(data.get("y_min", 0))
	var y_max := maxi(int(data.get("y_max", 100)), y_min + 1)
	var age_min := float(data.get("age_min", 16.0))
	var age_max := maxf(float(data.get("age_max", 38.0)), age_min + 1.0)
	var plot := Rect2(30.0, 22.0, maxf(canvas.size.x - 30.0 - 14.0, 20.0),
		maxf(canvas.size.y - 22.0 - 22.0, 12.0))
	canvas.text("Top", 10, true, dim, str(y_max), Vector2(0.0, plot.position.y + 8.0), 26.0)
	canvas.text("Bottom", 10, true, dim, str(y_min), Vector2(0.0, plot.end.y), 26.0)
	canvas.segment("T1", Color(1, 1, 1, 0.05),
		plot.position, Vector2(plot.end.x, plot.position.y), 1.0)
	canvas.segment("T2", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.end.y), plot.end, 1.0)
	canvas.text("AgeLo", 9, true, dim, "%d" % int(age_min),
		Vector2(plot.position.x, canvas.size.y - 14.0), 30.0)
	canvas.text_right("AgeHi", 9, true, dim, "%d" % int(age_max), plot.end.x,
		canvas.size.y - 14.0)
	if float(data.get("peak", 0.0)) > 0.0:
		var peak_x: float = plot.position.x + plot.size.x \
			* clampf((float(data["peak"]) - age_min) / (age_max - age_min), 0.0, 1.0)
		canvas.segment("PeakTick", Color(1, 1, 1, 0.10),
			Vector2(peak_x, plot.position.y), Vector2(peak_x, plot.end.y), 1.0)
		canvas.text("Peak", 9, true, dim, "PEAK",
			Vector2(peak_x + 3.0, plot.position.y + 9.0), 40.0)
	for series in [["history", false], ["projection", true]]:
		var points: Array = data.get(series[0], [])
		var dashed := bool(series[1])
		if points.size() < 2:
			continue
		var ink: Color = accent if not dashed else Color(accent.r, accent.g, accent.b, 0.55)
		var laid: Array = []
		for point in points:
			var pd: Dictionary = point
			var px: float = plot.position.x + plot.size.x * clampf(
				(float(pd.get("age", age_min)) - age_min) / (age_max - age_min), 0.0, 1.0)
			var py: float = plot.position.y + plot.size.y * (1.0 - clampf(
				float(int(pd.get("ovr", 0)) - y_min) / float(y_max - y_min), 0.0, 1.0))
			laid.append(Vector2(px, py))
		for i in range(1, laid.size()):
			if dashed and i % 2 == 0:
				continue
			canvas.segment("%s%d" % [str(series[0]), i], ink, laid[i - 1], laid[i], 2.0)
	var current: Array = data.get("current", [])
	if current.size() == 2:
		var cx: float = plot.position.x + plot.size.x * clampf(
			(float(current[0]) - age_min) / (age_max - age_min), 0.0, 1.0)
		var cy: float = plot.position.y + plot.size.y * (1.0 - clampf(
			float(int(current[1]) - y_min) / float(y_max - y_min), 0.0, 1.0))
		var centre := Vector2(cx, cy)
		canvas.dot("Now", UiTheme.color(&"gold"), centre, 4.0)
		canvas.dot("NowInk", Color(0.02, 0.03, 0.04), centre, 1.8)
		canvas.text("NowLabel", 11, true, UiTheme.color(&"gold"), str(int(current[1])),
			Vector2(cx + 7.0, cy + 4.0), 34.0)
	var label := str(data.get("label", ""))
	if label != "":
		canvas.text("CurveNote", 9, true, dim, label,
			Vector2(plot.position.x, plot.position.y + 10.0), plot.size.x)
