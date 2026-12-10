class_name InterestSet
extends RefCounted


static func set_of(ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		out[str(id)] = true
	return out
