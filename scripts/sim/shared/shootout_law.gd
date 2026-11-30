class_name ShootoutLaw
extends RefCounted


const ROUND := 5


static func pen_score(sho: float, ovr: float) -> float:
	return sho * 1.4 + ovr


static func conversion(sho: float) -> float:
	return clampf(0.74 + sho * 0.0016, 0.55, 0.94)


static func best_of(n_home: int, n_away: int) -> int:
	return maxi(1, mini(ROUND, mini(n_home, n_away)))


static func decided(score: Array, taken: Array, n_home: int, n_away: int) -> bool:
	var a: int = int(score[0])
	var b: int = int(score[1])
	var ta: int = int(taken[0])
	var tb: int = int(taken[1])
	var rounds := best_of(n_home, n_away)
	if ta < rounds or tb < rounds:
		if a > b + (rounds - tb):
			return true
		if b > a + (rounds - ta):
			return true
		return false
	return ta == tb and a != b
