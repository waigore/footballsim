class_name AttrStamina
extends RefCounted


const FLOOR := 0.25
const BASE := 0.00001
const EXERTION := 0.00033


static func rating(p: Variant) -> float:
	var raw: Variant = p.attr.get("sta", p.attr.get("phy", 50))
	return clampf(float(raw) / 100.0, 0.0, 1.0)


static func factor_from(sta: float) -> float:
	return 1.30 - clampf(sta, 0.0, 100.0) / 100.0 * 0.50


static func factor(p: Variant) -> float:
	var raw: Variant = p.attr.get("sta", p.attr.get("phy", 50))
	return factor_from(float(raw))


static func move_scale(stamina: float) -> float:
	return 0.70 + 0.30 * clampf(stamina, 0.0, 1.0)


static func drain(p: Variant, speed: float, dt: float) -> float:
	var intensity: float = clampf(speed / max(1.0, Attrs.max_speed(p)), 0.0, 1.0)
	var per_sec: float = BASE + intensity * intensity * EXERTION
	return per_sec * dt * factor(p)
