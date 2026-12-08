class_name HostPort
extends RefCounted


var game: Object = null


func _init(host: Object = null) -> void:
	game = host


func alive() -> bool:
	return is_instance_valid(game)


func _has(field: String) -> bool:
	return is_instance_valid(game) and field in game


func _field(field: String) -> Variant:
	return game.get(field) if _has(field) else null


func _flag(field: String) -> bool:
	return bool(game.get(field)) if _has(field) else false


func _control_shown(target: Variant) -> bool:
	return target != null and bool(target.get("visible"))


func _show(target: Variant, on: bool) -> void:
	if target != null:
		target.set("visible", on)
