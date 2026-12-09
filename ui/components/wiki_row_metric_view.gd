class_name WikiRowMetricView
extends RefCounted


static func paint_kv(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var items: Array = data["items"]
	var cols := int(data["cols"])
	var cw: float = canvas.size.x / float(maxi(cols, 1))
	for i in range(items.size()):
		var item: Array = items[i]
		var x: float = cw * float(i)
		var big: bool = item.size() > 2 and bool(item[2])
		canvas.text("Key%d" % i, 10, true, UiTheme.color(&"dim"), str(item[0]),
			Vector2(x, 12.0), cw - 4.0)
		canvas.text("Val%d" % i, 17 if big else 13, true, UiTheme.color(&"text"),
			str(item[1]), Vector2(x, 28.0), cw - 4.0)


static func paint_bar(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var label := str(data["label"])
	var value := clampf(float(data["value"]), 0.0, 1.0)
	canvas.text("Label", 10, true, UiTheme.color(&"dim"), label, Vector2(0.0, 16.0),
		minf(150.0, canvas.size.x))
	var bar_x: float = minf(150.0, canvas.size.x * 0.30)
	var bar_w: float = maxf(canvas.size.x - bar_x - 46.0, 1.0)
	canvas.block("Track", Color(1, 1, 1, 0.07), Vector2(bar_x, 8.0), Vector2(bar_w, 6.0))
	canvas.block("Fill", WikiRowCanvas.spark_fill(), Vector2(bar_x, 8.0),
		Vector2(bar_w * value, 6.0))
	canvas.text_right("Value", 12, true, UiTheme.color(&"text"),
		str(int(round(value * 100.0))), bar_x + bar_w + 8.0, 16.0)
