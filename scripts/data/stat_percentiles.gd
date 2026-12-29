class_name StatPercentiles
extends RefCounted

const EPSILON := 1e-6


static func summarize(values: Array) -> Dictionary:
	var sorted: Array = []
	for raw in values:
		sorted.append(float(raw))
	sorted.sort()
	var count := sorted.size()
	if count == 0:
		return {"sorted": [], "count": 0, "median": 0.0, "mean": 0.0}
	var median := float(sorted[count / 2])
	if count % 2 == 0:
		median = (float(sorted[count / 2 - 1]) + float(sorted[count / 2])) * 0.5
	var total := 0.0
	for value in sorted:
		total += float(value)
	return {"sorted": sorted, "count": count, "median": median,
		"mean": total / float(count)}


static func percentile_of(value: float, sorted: Array, direction: String) -> int:
	var count := sorted.size()
	if count <= 1:
		return -1
	var worse := 0
	var equal := 0
	for raw in sorted:
		var other := float(raw)
		if absf(other - value) <= EPSILON:
			equal += 1
		elif _is_worse(other, value, direction):
			worse += 1
	return clampi(roundi(100.0 * (float(worse) + 0.5 * float(equal)) / float(count)), 0, 100)


static func rank_of(value: float, sorted: Array, direction: String) -> int:
	var better := 0
	for raw in sorted:
		if _is_better(float(raw), value, direction):
			better += 1
	return better + 1


static func reading(id: String, values: Dictionary, sorted: Array,
		direction: String) -> Dictionary:
	if not values.has(id):
		return {}
	var value := float(values[id])
	var summary := summarize(sorted)
	return {
		"value": value,
		"percentile": percentile_of(value, sorted, direction),
		"rank": rank_of(value, sorted, direction),
		"count": int(summary["count"]),
		"median": float(summary["median"]),
		"mean": float(summary["mean"]),
	}


static func _is_worse(other: float, value: float, direction: String) -> bool:
	if direction == StatMetrics.LOWER:
		return other > value + EPSILON
	return other < value - EPSILON


static func _is_better(other: float, value: float, direction: String) -> bool:
	if direction == StatMetrics.LOWER:
		return other < value - EPSILON
	return other > value + EPSILON
