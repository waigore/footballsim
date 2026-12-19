class_name AttrKeeper
extends RefCounted


const STRETCH_CAP := 2.4
const STRETCH_PAD := 1.05
const SAVE_FLOOR := 0.18
const SAVE_CEIL := 0.985


static func reach(p: Variant) -> float:
	var ref: float = float(p.gk["ref"])
	return 0.95 + ref * 0.0105


static func reaction(p: Variant) -> float:
	var ref: float = float(p.gk["ref"])
	return maxf(0.10, 0.34 - ref * 0.0024)


static func dive_reach(p: Variant) -> float:
	var div: float = float(p.gk["div"])
	return 0.85 + div * 0.0115


static func stretch(p: Variant) -> float:
	return minf(STRETCH_CAP, dive_reach(p) + STRETCH_PAD)


static func line_save(stretch: float, distance: float, handling: float,
		speed: float) -> float:
	if distance >= stretch:
		return 0.0
	var save_p: float = 0.91 + (stretch - distance) * 0.06 \
		+ (handling - 0.8) * 0.25 - speed * 0.003
	return clampf(save_p, SAVE_FLOOR, SAVE_CEIL)


static func handling(p: Variant) -> float:
	return float(p.gk["han"]) / 100.0
