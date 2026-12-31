class_name MatchPricingSheet
extends RefCounted


const XG_SCALE := 0.50
const XG_CONTEST_ELASTICITY := 0.13
const XG_HOME_EDGE := 0.0
const UNDERDOG_OPENNESS := 0.70
const XG_ON_TARGET_BASE := 0.26
const PENALTY_BASE := 0.76
const PENALTY_PER_SHOOTING := 0.0018


static func conditions_of(conditions: Dictionary) -> Dictionary:
	var weather := str(conditions.get("weather", "clear"))
	return {
		"weather": weather,
		"home": float(conditions.get("home", 1.0)),
		"away": float(conditions.get("away", 1.0)),
		"total": float(conditions.get("total", 1.0)),
		"pass_sigma": FixtureConditions.pass_sigma_factor(weather),
		"shot_sigma": FixtureConditions.shot_sigma_factor(weather),
		"speed": FixtureConditions.speed_factor(weather),
		"parry": FixtureConditions.parry_factor(weather),
	}


static func shot_split(xg: float, save_chance: float) -> Array:
	var save: float = clampf(save_chance, 0.0, 1.0)
	var land: float = 1.0 - save
	var on_target: float = clampf(minf(XG_ON_TARGET_BASE + xg, xg / maxf(land, 0.0001)), 0.0, 0.92)
	var planned: float = clampf((xg - on_target * land) / maxf(save, 0.06), 0.0, on_target)
	return [planned, maxf(0.0, on_target - planned)]


static func shot_branch(xg: float, save_chance: float, force_goal: bool, roll: float) -> Dictionary:
	var save: float = clampf(save_chance, 0.0, 1.0)
	if force_goal:
		return {"branch": "planned", "planned_goal": true, "save_p": -1.0, "speed_scale": 0.96}
	var split := shot_split(xg, save)
	if roll < float(split[0]):
		return {"branch": "planned", "planned_goal": true, "save_p": save, "speed_scale": 1.0}
	if roll < float(split[0]) + float(split[1]):
		return {"branch": "save", "planned_goal": false, "save_p": save, "speed_scale": 0.97}
	return {"branch": "miss", "planned_goal": false, "save_p": save, "speed_scale": 1.0}


static func woodwork_hit(roll: float) -> bool:
	return roll < MatchStats.WOODWORK_P


static func frame_aim(roll: float) -> String:
	return "bar" if roll < 0.25 else "post"


static func penalty_conversion(shooting: int) -> float:
	return clampf(PENALTY_BASE + float(shooting) * PENALTY_PER_SHOOTING, 0.05, 0.95)


static func xg_form(home_id: String, away_id: String, conditions: Dictionary) -> Array:
	var terms := PoissonModel.exponent_terms(home_id, away_id)
	var attack: Vector2 = terms["attack"]
	var defence: Vector2 = terms["defence"]
	var ex := PoissonModel.side_exponents(home_id, away_id)
	var total: float = PoissonModel.HOME_XG + PoissonModel.AWAY_XG
	var open_total: float = (PoissonModel.HOME_XG * exp(ex.x) + PoissonModel.AWAY_XG * exp(ex.y)) / total
	var open_home: float = minf(open_total, sqrt(open_total * exp(ex.x)))
	var ratio: float = exp(ex.y) / maxf(open_total, 0.0001)
	var open_away: float = minf(open_total, open_total * pow(ratio, UNDERDOG_OPENNESS))
	var venue: float = exp(XG_HOME_EDGE)
	var base_home: float = exp(XG_CONTEST_ELASTICITY * (attack.x + defence.x)) * venue * open_home
	var base_away: float = exp(XG_CONTEST_ELASTICITY * (attack.y + defence.y)) / venue * open_away
	var weather := str(conditions.get("weather", "clear"))
	var home_mod := float(conditions.get("home", 1.0))
	var away_mod := float(conditions.get("away", 1.0))
	var total_mod := float(conditions.get("total", 1.0))
	var factor := FixtureConditions.multiplier(weather) * total_mod
	var form := [base_home * factor * home_mod, base_away * factor * away_mod]
	if ConditionsConstraints.enabled:
		ConditionsConstraints.audit("price", {
			"conditions": {
				"weather": weather, "home": home_mod,
				"away": away_mod, "total": total_mod,
			},
			"base_home": base_home, "base_away": base_away,
			"xg_form_home": form[0], "xg_form_away": form[1],
		})
	return form


static func specialist_factor(shooter: Variant, team_mean: float) -> float:
	if shooter == null:
		return 1.0
	var skill: float = Attrs.shooting_skill(shooter)
	var factor: float = LiveAttrs.specialist_multiplier(skill, team_mean)
	if AttrLiveConstraints.enabled:
		AttrLiveConstraints.audit("specialist", {"shooter": skill, "mean": team_mean, "mult": factor})
	return factor
