class_name MatchStaminaSheet
extends RefCounted


const CARRIED_FLOOR := 0.25
const HALF_TIME_RETURN := 0.06

static func carried_condition(rules: Dictionary, key: String) -> float:
	var carried: Variant = rules.get("stamina", {})
	if carried is Dictionary and (carried as Dictionary).has(key):
		return clampf(float((carried as Dictionary)[key]), 0.0, 1.0)
	return 1.0

static func start_stamina(rules: Dictionary, key: String) -> float:
	return clampf(carried_condition(rules, key), CARRIED_FLOOR, 1.0)

static func substitute_stamina(rules: Dictionary, key: String) -> float:
	return start_stamina(rules, key)

static func drain(p: MatchPlayer, dt: float, venue_drain: float = 1.0) -> void:
	var intensity := clampf(p.vel.length() / maxf(1.0, p.spd_max), 0.0, 1.0)
	var per_sec := AttrStamina.BASE + intensity * intensity * AttrStamina.EXERTION
	var drop: float = per_sec * dt * p.drain_phy * venue_drain
	p.stamina = maxf(AttrStamina.FLOOR, p.stamina - drop)

static func half_time_recover(stamina: float) -> float:
	return minf(1.0, stamina + HALF_TIME_RETURN)

static func most_tired(players: Array, team: int, home_of: Callable = Callable()) -> MatchPlayer:
	var worst: MatchPlayer = null
	var worst_stamina := 1e9
	var worst_distance := -1.0
	for p in players:
		if p.team != team or p.is_gk or p.sent_off or p.celebrate > 0.0:
			continue
		var distance: float = float(home_of.call(p)) if home_of.is_valid() else 0.0
		if p.stamina < worst_stamina - 0.0001 \
				or (absf(p.stamina - worst_stamina) <= 0.0001 and distance > worst_distance):
			worst_stamina = p.stamina
			worst_distance = distance
			worst = p
	return worst
