class_name HostProbe
extends RefCounted


var host: Variant = null


func _init(target: Variant = null) -> void:
	host = target


func alive() -> bool:
	return is_instance_valid(host)


func has(field: String) -> bool:
	return alive() and field in host


func field(name: String) -> Variant:
	return host.get(name) if has(name) else null


func flag(name: String, fallback: bool = false) -> bool:
	var value: Variant = field(name)
	return bool(value) if value != null else fallback


func number(name: String, fallback: float = 0.0) -> float:
	var value: Variant = field(name)
	return float(value) if value != null else fallback


func text(name: String) -> String:
	var value: Variant = field(name)
	return str(value) if value != null else ""


func write(name: String, value: Variant) -> bool:
	if not has(name):
		return false
	host.set(name, value)
	return true


func shown(target: Variant) -> bool:
	return target != null and bool(target.get("visible"))


func set_shown(target: Variant, on: bool) -> void:
	if target != null:
		target.set("visible", on)
