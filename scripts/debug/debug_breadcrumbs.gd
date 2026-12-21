class_name DebugBreadcrumbs
extends RefCounted


const CAPACITY := 500
const KEY_LABELS := {
	KEY_SPACE: "SPACE",
	KEY_ESCAPE: "ESCAPE",
	KEY_ENTER: "ENTER",
	KEY_KP_ENTER: "ENTER",
	KEY_TAB: "TAB",
	KEY_BACKSPACE: "BACKSPACE",
	KEY_LEFT: "LEFT",
	KEY_RIGHT: "RIGHT",
	KEY_UP: "UP",
	KEY_DOWN: "DOWN",
	KEY_PAGEUP: "PAGEUP",
	KEY_PAGEDOWN: "PAGEDOWN",
	KEY_HOME: "HOME",
	KEY_END: "END",
	KEY_1: "1",
	KEY_2: "2",
	KEY_3: "3",
	KEY_4: "4",
	KEY_A: "A",
	KEY_C: "C",
	KEY_D: "D",
	KEY_F: "F",
	KEY_H: "H",
	KEY_L: "L",
	KEY_M: "M",
	KEY_N: "N",
	KEY_R: "R",
	KEY_S: "S",
	KEY_T: "T",
	KEY_U: "U",
	KEY_W: "W",
}

var _slots: Array = []
var _capacity := CAPACITY
var _head := 0
var _count := 0
var _seq := 0


func _init(capacity: int = CAPACITY) -> void:
	_capacity = maxi(capacity, 1)
	_slots.resize(_capacity)


static func shortcut_label(code: int) -> String:
	return str(KEY_LABELS.get(code, ""))


func record(kind: String, screen: String = "", target: String = "",
		detail: String = "") -> Dictionary:
	_seq += 1
	var entry: Dictionary = {
		"seq": _seq,
		"t_ms": Time.get_ticks_msec(),
		"wall": Time.get_datetime_string_from_system(true),
		"kind": kind,
		"screen": screen,
		"target": target,
		"detail": detail,
	}
	if _count < _capacity:
		_slots[(_head + _count) % _capacity] = entry
		_count += 1
	else:
		_slots[_head] = entry
		_head = (_head + 1) % _capacity
	return entry


func snapshot(limit: int = -1) -> Array:
	if _count == 0:
		return []
	var take: int = _count if limit < 0 else mini(limit, _count)
	var out: Array = []
	var start: int = _count - take
	for i in range(start, _count):
		var slot: Variant = _slots[(_head + i) % _capacity]
		var entry: Dictionary = slot
		out.append(entry.duplicate(true))
	return out


func count() -> int:
	return _count


func capacity() -> int:
	return _capacity


func clear() -> void:
	_head = 0
	_count = 0
	_seq = 0
