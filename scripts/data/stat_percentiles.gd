class_name StatPercentiles
extends RefCounted


const EPSILON := 1e-6

const TEST_WORSE := 0
const TEST_NEAR_BELOW := 1
const TEST_NEAR_ABOVE := 2
const TEST_BETTER := 3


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
	if direction == StatMetrics.LOWER:
		worse = count - _first_suffix(sorted, value, direction, TEST_WORSE)
	else:
		worse = _prefix_count(sorted, value, direction, TEST_WORSE)
	var near_below := _prefix_count(sorted, value, direction, TEST_NEAR_BELOW)
	var near_above_start := _first_suffix(sorted, value, direction, TEST_NEAR_ABOVE)
	var equal := maxi(near_above_start - near_below, 0)
	return clampi(roundi(100.0 * (float(worse) + 0.5 * float(equal)) / float(count)), 0, 100)


static func rank_of(value: float, sorted: Array, direction: String) -> int:
	var count := sorted.size()
	var better := 0
	if direction == StatMetrics.LOWER:
		better = _prefix_count(sorted, value, direction, TEST_BETTER)
	else:
		better = count - _first_suffix(sorted, value, direction, TEST_BETTER)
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


static func _prefix_count(sorted: Array, value: float, direction: String,
		kind: int) -> int:
	var lo := 0
	var hi := sorted.size()
	while lo < hi:
		var mid := lo + ((hi - lo) >> 1)
		if _test(float(sorted[mid]), value, direction, kind):
			lo = mid + 1
		else:
			hi = mid
	return lo


static func _first_suffix(sorted: Array, value: float, direction: String,
		kind: int) -> int:
	var lo := 0
	var hi := sorted.size()
	while lo < hi:
		var mid := lo + ((hi - lo) >> 1)
		if _test(float(sorted[mid]), value, direction, kind):
			hi = mid
		else:
			lo = mid + 1
	return lo


static func _test(other: float, value: float, direction: String, kind: int) -> bool:
	var gap := absf(other - value)
	match kind:
		TEST_WORSE:
			return gap > EPSILON and _is_worse(other, value, direction)
		TEST_NEAR_BELOW:
			return gap > EPSILON and other < value
		TEST_NEAR_ABOVE:
			return gap > EPSILON and other > value
	return _is_better(other, value, direction)


static func _is_worse(other: float, value: float, direction: String) -> bool:
	if direction == StatMetrics.LOWER:
		return other > value + EPSILON
	return other < value - EPSILON


static func _is_better(other: float, value: float, direction: String) -> bool:
	if direction == StatMetrics.LOWER:
		return other < value - EPSILON
	return other > value + EPSILON
