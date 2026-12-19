class_name PassVolumeCalibration
extends RefCounted

## Full-match pass-volume sample for the combined-attempt envelope: plays real
## engine matches head to head, reads both sides' attempt counters back out at
## full time, and gates the pooled percentiles plus the rare-high tail.
##
## The CLI (`tools/sim/pass_volume.gd`) prints the report; the regression suite
## reads the same functions, so the envelope, the percentile read and the tail
## rule cannot drift between the harness and the gate.

const ENVELOPE_PATH := "res://data/pl_pass_volume_envelope.json"
const FIXTURES := [
	["ENG-ARS1", "ENG-CHE1"], ["ENG-LIV1", "ENG-MUN1"], ["ENG-MCI1", "ENG-TOT1"],
	["ENG-NEW1", "ENG-AVL1"], ["ENG-BHA1", "ENG-CRY1"], ["ENG-FUL1", "ENG-BRE1"],
	["ENG-BOU1", "ENG-EVE1"], ["ENG-COV1", "ENG-NFO1"], ["ENG-HUL1", "ENG-LEE1"],
	["ENG-IPS1", "ENG-SUN1"],
]

## The round rotates one fixture per sample slot, so a 40-seed sample carries
## every pairing four times and club style, not one derby, sets the spread.
static func fixture_for(index: int) -> Array:
	var pair: Array = FIXTURES[index % FIXTURES.size()]
	return [str(pair[0]), str(pair[1])]

## The checked-in envelope. Empty when the file is missing or unreadable, which
## the caller treats as "no gate" rather than inventing bands.
static func load_envelope(path: String = ENVELOPE_PATH) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}

## Regulation full time: the league engine never plays extra time, so one match
## from kickoff to `full_time` is the 90 minutes plus added time the envelope
## counts. A match that never reaches full time is reported, not silently
## folded into the sample.
static func play(seed_in: int, home: String = "", away: String = "",
		minutes: float = 0.0, index: int = 0) -> Dictionary:
	var pair: Array = fixture_for(index) if home.is_empty() or away.is_empty() \
		else [home, away]
	var eng := MatchEngine.new(seed_in, str(pair[0]), str(pair[1]))
	eng.verbose = false
	eng.record_trails = false
	var guard := 0
	var max_ticks := int(60 * 60 * 125)
	var limit: float = minutes * 60.0
	while eng.phase != "full_time" and guard < max_ticks:
		if limit > 0.0 and eng.clock >= limit:
			break
		if eng.phase == "half_time":
			eng.begin_second_half()
		eng.tick()
		guard += 1
	var s0: Dictionary = eng.stats[0]
	var s1: Dictionary = eng.stats[1]
	var finished: bool = eng.phase == "full_time"
	return {
		"seed": seed_in,
		"finished": finished,
		"home_id": str(pair[0]),
		"away_id": str(pair[1]),
		"home": int(s0["passes"]),
		"away": int(s1["passes"]),
		"combined": int(s0["passes"]) + int(s1["passes"]),
		"shots": int(s0["shots"]) + int(s1["shots"]),
		"goals": int(eng.score[0]) + int(eng.score[1]),
		"seconds": float(eng.clock),
		"minutes": float(eng.clock) / 60.0,
	}

## Linear-interpolated percentile over a sorted copy, matching the
## numpy default the envelope's pooled figures were read with.
static func percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var rows: Array = values.duplicate()
	rows.sort()
	var k: float = float(rows.size() - 1) * clampf(p, 0.0, 100.0) / 100.0
	var lo: int = int(floor(k))
	var hi: int = mini(lo + 1, rows.size() - 1)
	return float(rows[lo]) + (float(rows[hi]) - float(rows[lo])) * (k - float(lo))

static func metrics(rows: Array, tail_min: int = 1000) -> Dictionary:
	var combined: Array = []
	var unfinished := 0
	var shots := 0
	var goals := 0
	for raw in rows:
		var row: Dictionary = raw
		if not bool(row.get("finished", true)):
			unfinished += 1
			continue
		combined.append(int(row["combined"]))
		shots += int(row.get("shots", 0))
		goals += int(row.get("goals", 0))
	var n: int = maxi(combined.size(), 1)
	var tail := 0
	for value in combined:
		if int(value) >= tail_min:
			tail += 1
	return {
		"matches": combined.size(),
		"unfinished": unfinished,
		"p10": percentile(combined, 10.0),
		"p50": percentile(combined, 50.0),
		"p90": percentile(combined, 90.0),
		"mean": _mean(combined),
		"max": _max(combined),
		"min": _min(combined),
		"tail_count": tail,
		"tail_share": float(tail) / float(n),
		"shots_per_match": float(shots) / float(n),
		"goals_per_match": float(goals) / float(n),
	}

static func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += float(value)
	return total / float(values.size())

static func _max(values: Array) -> int:
	var best := 0
	for value in values:
		best = maxi(best, int(value))
	return best

static func _min(values: Array) -> int:
	if values.is_empty():
		return 0
	var best := int(values[0])
	for value in values:
		best = mini(best, int(value))
	return best

## The envelope bands, then the rare-high tail. Each row: name, value, target
## text, pass. p10 and p90 are soft bands so a U-shaped spread cannot pass on a
## centred median alone.
static func checks(sample_metrics: Dictionary, envelope: Dictionary) -> Array:
	var bands: Dictionary = envelope.get("bands", {}).get("combined_attempts", {})
	var gate: Dictionary = envelope.get("gate", {})
	var rows: Array = []
	rows.append(_band("p10 combined attempts", float(sample_metrics["p10"]),
		float(bands.get("p10", {}).get("min", 0.0)),
		float(bands.get("p10", {}).get("max", 0.0)), "%.0f"))
	rows.append(_band("p50 combined attempts", float(sample_metrics["p50"]),
		float(bands.get("p50", {}).get("min", 0.0)),
		float(bands.get("p50", {}).get("max", 0.0)), "%.0f"))
	rows.append(_band("p90 combined attempts", float(sample_metrics["p90"]),
		float(bands.get("p90", {}).get("min", 0.0)),
		float(bands.get("p90", {}).get("max", 0.0)), "%.0f"))
	var tail_min: int = int(gate.get("tail_min", 1000))
	var cap: int = int(gate.get("tail_max_count", 3))
	rows.append({
		"name": "matches with %d+ combined attempts" % tail_min,
		"value": float(sample_metrics["tail_count"]),
		"lo": 0.0,
		"hi": float(cap),
		"format": "%.0f",
		"pass": int(sample_metrics["tail_count"]) <= cap,
	})
	rows.append({
		"name": "unfinished matches",
		"value": float(sample_metrics["unfinished"]),
		"lo": 0.0,
		"hi": 0.0,
		"format": "%.0f",
		"pass": int(sample_metrics["unfinished"]) == 0,
	})
	return rows

static func _band(name: String, value: float, lo: float, hi: float, fmt: String) -> Dictionary:
	return {
		"name": name,
		"value": value,
		"lo": lo,
		"hi": hi,
		"format": fmt,
		"pass": value >= lo and value <= hi,
	}

## True when every gate passes. Used by the regression suite and the CLI.
static func passes(sample_metrics: Dictionary, envelope: Dictionary) -> bool:
	for row in checks(sample_metrics, envelope):
		if not bool(row["pass"]):
			return false
	return true

## The envelope's checked-in seed list, so the harness and the docs name the
## same sample. Falls back to a contiguous run when the file carries no list.
static func seeds(envelope: Dictionary) -> Array:
	var gate: Dictionary = envelope.get("gate", {})
	var listed: Variant = gate.get("seeds")
	if listed is Array and not (listed as Array).is_empty():
		return (listed as Array).duplicate()
	var n: int = int(gate.get("seeds_count", 40))
	var seed0: int = int(gate.get("seed", 20000))
	var out: Array = []
	for i in range(n):
		out.append(seed0 + i)
	return out
