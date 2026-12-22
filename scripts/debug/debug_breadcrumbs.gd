class_name DebugBreadcrumbs
extends RefCounted


const CAPACITY := 500
const KINDS := ["screen", "page", "action", "key", "god_action", "match"]

var capacity := CAPACITY
var slots: Array = []
var head := 0
var count := 0
var seq := 0


func _init(size: int = CAPACITY) -> void:
	capacity = maxi(1, size)
	slots.resize(capacity)


func add(kind: String, screen: String, target: String, detail: Variant = null) -> Dictionary:
	seq += 1
	var entry := {
		"seq": seq,
		"t_ms": Time.get_ticks_msec(),
		"wall": Time.get_datetime_string_from_system(true),
		"kind": kind if KINDS.has(kind) else "action",
		"screen": screen,
		"target": target,
		"detail": detail,
	}
	slots[head] = entry
	head = (head + 1) % capacity
	count = mini(count + 1, capacity)
	return entry


func snapshot(limit: int = -1) -> Array:
	var take: int = count if limit < 0 else mini(limit, count)
	var out: Array = []
	var start: int = head - take
	for i in range(take):
		out.append((slots[posmod(start + i, capacity)] as Dictionary).duplicate(true))
	return out


func last() -> Dictionary:
	if count == 0:
		return {}
	return slots[posmod(head - 1, capacity)]
