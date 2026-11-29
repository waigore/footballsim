class_name MenuStills
extends RefCounted

const PATHS := [
	"res://assets/menu/stadium.jpg",
	"res://assets/menu/duel.jpg",
	"res://assets/menu/keeper.jpg",
	"res://assets/menu/trophy.jpg",
	"res://assets/menu/celebrate.jpg",
]

const COUNT := 5

const SLOT := 11.0
const FADE := 1.8


static func fade_alpha(t: float) -> float:
	var local: float = fmod(t, SLOT)
	var start: float = SLOT - FADE
	if local <= start:
		return 0.0
	var u: float = clampf((local - start) / FADE, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


static func current(t: float) -> int:
	return posmod(int(floor(t / SLOT)), COUNT)


static func next(t: float) -> int:
	return posmod(current(t) + 1, COUNT)


static func ken_rect(vp: Vector2, index: int, t: float) -> Rect2:
	var u: float = clampf(fmod(t, SLOT) / SLOT, 0.0, 1.0)
	var zoom: float = lerpf(1.06, 1.16, u)
	var dir: float = 1.0 if index % 2 == 0 else -1.0
	var drift := Vector2(dir * lerpf(-0.02, 0.02, u) * vp.x, lerpf(0.015, -0.015, u) * vp.y)
	var size: Vector2 = vp * zoom
	return Rect2(vp * 0.5 + drift - size * 0.5, size)
