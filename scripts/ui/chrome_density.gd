class_name ChromeDensity
extends RefCounted


const BASE := 1.25

const REF_H := 900.0

const MAX := 1.6

const FLOOR := 1.0

const MIN_READ := 10

const MIN_STEP := 3

static var _scale := BASE
static var _hud_scale := BASE
static var _stretch := 1.0
static var _density := 1.0


static func scale_for(points: Vector2) -> float:
	return clampf(BASE * points.y / REF_H, FLOOR, MAX)


static func sync(scale: float, view: Viewport, density: float = -1.0,
		hud_scale: float = -1.0) -> void:
	_scale = maxf(scale, FLOOR)
	_stretch = TypeDensity.window_stretch(view)
	_density = density if density > 0.0 else maxf(DisplayCaps.screen_scale(), 1.0)
	_hud_scale = maxf(hud_scale, FLOOR) if hud_scale > 0.0 else _scale
	UiTypography.reapply_all()


static func min_units_for(layer_scale: float) -> int:
	var px_per_unit: float = maxf(layer_scale * _stretch, 0.001)
	return maxi(MIN_READ, ceili(MIN_READ * maxf(_density, 1.0) / px_per_unit))


static func min_units() -> int:
	return min_units_for(_scale)


static func hud_min_units() -> int:
	return min_units_for(_hud_scale)


static func read_size(size: int) -> int:
	return maxi(size, min_units())


static func read_pair(primary: int, secondary: int) -> Vector2i:
	var low: int = maxi(secondary, min_units())
	var high: int = maxi(primary, low + MIN_STEP)
	return Vector2i(high, low)


static func window_points() -> Vector2:
	var px := DisplayCaps.window_size()
	var missing: int = int(px.x <= 0.0) + int(px.y <= 0.0) \
		+ int(not DisplayCaps.window_metrics_ready())
	if missing > 0:
		return Vector2(REF_H * 16.0 / 9.0, REF_H)
	return px / maxf(DisplayCaps.screen_scale(), 1.0)


static func non_match_scale() -> float:
	return scale_for(window_points())
