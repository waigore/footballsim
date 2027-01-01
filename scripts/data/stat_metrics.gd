class_name StatMetrics
extends RefCounted

const CLUB := "club"
const PLAYER := "player"

const HIGHER := "higher"
const LOWER := "lower"
const NEUTRAL := "neutral"

const LEAGUE := "league"
const COUNTRY := "country"
const CONTINENT := "continent"
const WORLD := "world"
const POSITION_LEAGUE := "position_league"

const CLUB_FAMILIES := ["coefficients", "finances", "profile", "season"]
const PLAYER_FAMILIES := ["overall", "attributes", "value", "form", "season", "career"]

const CLUB_METRICS := {
	"club.cash": {"label": "CASH", "family": "finances", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_finance.cash"},
	"club.wage_bill": {"label": "WAGE BILL", "family": "finances", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "player_contract.wage"},
	"club.wage_budget": {"label": "WAGE BUDGET", "family": "finances", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_finance.wage_budget"},
	"club.ffp_headroom": {"label": "FFP HEADROOM", "family": "finances", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_ledger.headroom"},
	"club.reputation": {"label": "REPUTATION", "family": "finances", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_finance.reputation"},
	"club.capacity": {"label": "CAPACITY", "family": "profile", "direction": HIGHER, "default_scope": LEAGUE, "source": "club.capacity"},
	"club.uefa_five_year": {"label": "FIVE-SEASON", "family": "coefficients", "direction": HIGHER, "default_scope": CONTINENT, "source": "uefa.club_five_year"},
	"club.uefa_seeding": {"label": "SEEDING VALUE", "family": "coefficients", "direction": HIGHER, "default_scope": CONTINENT, "source": "uefa.seeding_value"},
	"club.uefa_association": {"label": "ASSOCIATION", "family": "coefficients", "direction": HIGHER, "default_scope": CONTINENT, "source": "uefa.five_year"},
	"club.conmebol_rank": {"label": "CONMEBOL RANKING", "family": "coefficients", "direction": LOWER, "default_scope": CONTINENT, "source": "conmebol_club_ranking"},
	"club.afc_rank": {"label": "AFC ORDER", "family": "coefficients", "direction": LOWER, "default_scope": CONTINENT, "source": "afc_club_order"},
	"club.academy_facilities": {"label": "FACILITIES", "family": "profile", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_academy.facilities"},
	"club.academy_coaching": {"label": "COACHING", "family": "profile", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_academy.coaching"},
	"club.academy_mentoring": {"label": "MENTORING", "family": "profile", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_academy.mentoring"},
	"club.style_possession": {"label": "POSSESSION", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_possession"},
	"club.style_tempo": {"label": "TEMPO", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_tempo"},
	"club.style_press": {"label": "PRESS", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_press"},
	"club.style_line": {"label": "LINE", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_line"},
	"club.style_width": {"label": "WIDTH", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_width"},
	"club.style_directness": {"label": "DIRECTNESS", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_directness"},
	"club.style_crossing": {"label": "CROSSING", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_crossing"},
	"club.style_aggression": {"label": "AGGRESSION", "family": "profile", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club.style_aggression"},
	"club.season_position": {"label": "POSITION", "family": "season", "direction": LOWER, "default_scope": LEAGUE, "source": "league_table.position"},
	"club.season_points": {"label": "POINTS", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_table.points"},
	"club.season_played": {"label": "PLAYED", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_table.played"},
	"club.season_won": {"label": "WON", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_table.won"},
	"club.season_drawn": {"label": "DRAWN", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_table.drawn"},
	"club.season_lost": {"label": "LOST", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_table.lost"},
	"club.season_gf": {"label": "GOALS FOR", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_table.gf"},
	"club.season_ga": {"label": "GOALS AGAINST", "family": "season", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "league_table.ga"},
	"club.season_gd": {"label": "GOAL DIFFERENCE", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_table.gf-ga"},
	"club.transfer_spend": {"label": "TRANSFER SPEND", "family": "finances", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_ledger.fee_spend"},
	"club.transfer_income": {"label": "TRANSFER INCOME", "family": "finances", "direction": HIGHER, "default_scope": LEAGUE, "source": "club_ledger.fee_income"},
	"club.net_spend": {"label": "NET SPEND", "family": "finances", "direction": NEUTRAL, "default_scope": LEAGUE, "source": "club_ledger.net_spend"},
	"club.wage_vs_position": {"label": "WAGE VS POSITION", "family": "finances", "direction": HIGHER, "default_scope": LEAGUE, "source": "wage_rank-position"},
	"club.clean_sheets": {"label": "CLEAN SHEETS", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_fixture.clean_sheets"},
	"club.win_streak": {"label": "WIN STREAK", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_fixture.win_streak"},
	"club.unbeaten_streak": {"label": "UNBEATEN STREAK", "family": "season", "direction": HIGHER, "default_scope": LEAGUE, "source": "league_fixture.unbeaten_streak"},
}

const PLAYER_METRICS := {
	"player.overall": {"label": "OVERALL", "family": "overall", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.ovr"},
	"player.pac": {"label": "PACE", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.pac"},
	"player.sho": {"label": "SHOOTING", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.sho"},
	"player.pas": {"label": "PASSING", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.pas"},
	"player.dri": {"label": "DRIBBLING", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.dri"},
	"player.def": {"label": "DEFENDING", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.def"},
	"player.phy": {"label": "PHYSICAL", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.phy"},
	"player.gk_div": {"label": "DIVING", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.gk_div"},
	"player.gk_han": {"label": "HANDLING", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.gk_han"},
	"player.gk_kic": {"label": "KICKING", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.gk_kic"},
	"player.gk_ref": {"label": "REFLEXES", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.gk_ref"},
	"player.gk_spd": {"label": "SPEED", "family": "attributes", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.gk_spd"},
	"player.market_value": {"label": "MARKET VALUE", "family": "value", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "valuation.value"},
	"player.wage": {"label": "WAGE", "family": "value", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player_contract.wage"},
	"player.wage_ask": {"label": "WAGE ASK", "family": "value", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "valuation.weekly_wage"},
	"player.form": {"label": "FORM", "family": "form", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player_form.rating"},
	"player.season_apps": {"label": "APPS", "family": "season", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "season.apps"},
	"player.season_starts": {"label": "STARTS", "family": "season", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "season_stat.starts"},
	"player.season_minutes": {"label": "MINUTES", "family": "season", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "season_stat.minutes"},
	"player.season_goals": {"label": "GOALS", "family": "season", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "season.goals"},
	"player.season_assists": {"label": "ASSISTS", "family": "season", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "season.assists"},
	"player.season_cards": {"label": "CARDS", "family": "season", "direction": LOWER, "default_scope": POSITION_LEAGUE, "source": "season.cards"},
	"player.career_apps": {"label": "APPS", "family": "career", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "career.apps"},
	"player.career_goals": {"label": "GOALS", "family": "career", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "career.goals"},
	"player.career_assists": {"label": "ASSISTS", "family": "career", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "career.assists"},
	"player.career_cards": {"label": "CARDS", "family": "career", "direction": LOWER, "default_scope": POSITION_LEAGUE, "source": "career.cards"},
	"player.season_goal_contributions": {"label": "GOAL CONTRIBUTIONS", "family": "season", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "season.goals+assists"},
	"player.season_clean_sheets": {"label": "CLEAN SHEETS", "family": "season", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "season.clean_sheets"},
	"player.career_goal_contributions": {"label": "GOAL CONTRIBUTIONS", "family": "career", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "career.goals+assists"},
	"player.career_clean_sheets": {"label": "CLEAN SHEETS", "family": "career", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "career.clean_sheets"},
	"player.ovr_change": {"label": "OVR CHANGE", "family": "overall", "direction": HIGHER, "default_scope": POSITION_LEAGUE, "source": "player.ovr-season_start_ovr"},
}

const DETAIL_KEYS := [
	"crossing", "finishing", "heading_accuracy", "short_passing", "volleys",
	"dribbling", "curve", "fk_accuracy", "long_passing", "ball_control",
	"acceleration", "sprint_speed", "agility", "reactions", "balance",
	"shot_power", "jumping", "stamina", "strength", "long_shots",
	"aggression", "interceptions", "positioning", "vision", "penalties", "composure",
	"marking_awareness", "standing_tackle", "sliding_tackle",
	"gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes",
]

const DETAIL_TITLES := {
	"crossing": "CROSSING", "finishing": "FINISHING", "heading_accuracy": "HEADING",
	"short_passing": "SHORT PASSING", "volleys": "VOLLEYS", "dribbling": "DRIBBLING",
	"curve": "CURVE", "fk_accuracy": "FREE KICKS", "long_passing": "LONG PASSING",
	"ball_control": "BALL CONTROL", "acceleration": "ACCELERATION",
	"sprint_speed": "SPRINT SPEED", "agility": "AGILITY", "reactions": "REACTIONS",
	"balance": "BALANCE", "shot_power": "SHOT POWER", "jumping": "JUMPING",
	"stamina": "STAMINA", "strength": "STRENGTH", "long_shots": "LONG SHOTS",
	"aggression": "AGGRESSION", "interceptions": "INTERCEPTIONS",
	"positioning": "POSITIONING", "vision": "VISION", "penalties": "PENALTIES",
	"composure": "COMPOSURE", "marking_awareness": "MARKING",
	"standing_tackle": "STANDING TACKLE", "sliding_tackle": "SLIDING TACKLE",
	"gk_diving": "DIVING", "gk_handling": "HANDLING", "gk_kicking": "KICKING",
	"gk_positioning": "POSITIONING", "gk_reflexes": "REFLEXES",
}


static func kind_of(metric_id: String) -> String:
	if CLUB_METRICS.has(metric_id):
		return CLUB
	if PLAYER_METRICS.has(metric_id) or is_detailed(metric_id):
		return PLAYER
	return ""


static func meta(metric_id: String) -> Dictionary:
	if CLUB_METRICS.has(metric_id):
		var club: Dictionary = (CLUB_METRICS[metric_id] as Dictionary).duplicate()
		club["id"] = metric_id
		club["kind"] = CLUB
		return club
	if PLAYER_METRICS.has(metric_id):
		var player: Dictionary = (PLAYER_METRICS[metric_id] as Dictionary).duplicate()
		player["id"] = metric_id
		player["kind"] = PLAYER
		return player
	if is_detailed(metric_id):
		var key := metric_id.substr(7)
		return {"id": metric_id, "kind": PLAYER, "family": "attributes", "direction": HIGHER,
			"default_scope": POSITION_LEAGUE,
			"label": str(DETAIL_TITLES.get(key, key.to_upper().replace("_", " "))),
			"source": "player.subs.%s" % key}
	return {}


static func has(metric_id: String) -> bool:
	return not meta(metric_id).is_empty()


static func is_detailed(metric_id: String) -> bool:
	return metric_id.begins_with("player.") and DETAIL_KEYS.has(metric_id.substr(7))


static func family(metric_id: String) -> String:
	return str(meta(metric_id).get("family", ""))


static func direction(metric_id: String) -> String:
	return str(meta(metric_id).get("direction", ""))


static func default_scope(metric_id: String) -> String:
	return str(meta(metric_id).get("default_scope", ""))


static func label(metric_id: String) -> String:
	return str(meta(metric_id).get("label", ""))


static func all_ids() -> Array:
	var out: Array = []
	out.append_array(CLUB_METRICS.keys())
	out.append_array(PLAYER_METRICS.keys())
	for key in DETAIL_KEYS:
		out.append("player.%s" % key)
	return out
