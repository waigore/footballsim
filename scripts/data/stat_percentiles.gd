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
	var lower := value - EPSILON
	var upper := value + EPSILON
	var lo := 0
	var hi := count
	while lo < hi:
		var mid := lo + ((hi - lo) >> 1)
		var other := float(sorted[mid])
		if absf(other - value) > EPSILON and other < value:
			lo = mid + 1
		else:
			hi = mid
	var near_below := lo
	lo = 0
	hi = count
	while lo < hi:
		var mid := lo + ((hi - lo) >> 1)
		var other := float(sorted[mid])
		if absf(other - value) > EPSILON and other > value:
			hi = mid
		else:
			lo = mid + 1
	var near_above_start := lo
	var worse := 0
	lo = 0
	hi = count
	if direction == StatMetrics.LOWER:
		while lo < hi:
			var mid := lo + ((hi - lo) >> 1)
			var other := float(sorted[mid])
			if absf(other - value) > EPSILON and other > upper:
				hi = mid
			else:
				lo = mid + 1
		worse = count - lo
	else:
		while lo < hi:
			var mid := lo + ((hi - lo) >> 1)
			var other := float(sorted[mid])
			if absf(other - value) > EPSILON and other < lower:
				lo = mid + 1
			else:
				hi = mid
		worse = lo
	var equal := maxi(near_above_start - near_below, 0)
	return clampi(roundi(100.0 * (float(worse) + 0.5 * float(equal)) / float(count)), 0, 100)


static func rank_of(value: float, sorted: Array, direction: String) -> int:
	var count := sorted.size()
	var lo := 0
	var hi := count
	if direction == StatMetrics.LOWER:
		var lower := value - EPSILON
		while lo < hi:
			var mid := lo + ((hi - lo) >> 1)
			if float(sorted[mid]) < lower:
				lo = mid + 1
			else:
				hi = mid
		return lo + 1
	var upper := value + EPSILON
	while lo < hi:
		var mid := lo + ((hi - lo) >> 1)
		if float(sorted[mid]) > upper:
			hi = mid
		else:
			lo = mid + 1
	return count - lo + 1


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
