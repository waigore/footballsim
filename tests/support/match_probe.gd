class_name TestMatchProbe
extends RefCounted


static func match(seed_in: int, home: String = "ENG-MUN1", away: String = "ENG-MCI1",
		narrator: Callable = Callable(), rules: Dictionary = {}) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, home, away, narrator, rules)
	eng.verbose = false
	return eng


static func parry_away(attack_dir: int, ball_y: float, field_width: float) -> Vector2:
	return MatchEngine.parry_away(attack_dir, ball_y, field_width)
