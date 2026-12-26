class_name CompetitionProjectionTiebreakers
extends RefCounted


const DEFAULT := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const WINS := ["POINTS", "WINS", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const GREEK := ["POINTS", "HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE",
	"REGULAR-SEASON FINISH", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const GREEK_TWO := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const TURKEY := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE",
	"GOALS FOR", "FORFEIT LOSSES", "CLUB NAME"]
const CZECH := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE",
	"GOALS FOR", "CLUB NAME"]
const AUSTRIA := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE",
	"GOALS FOR", "WINS", "AWAY WINS", "AWAY GOALS FOR", "CLUB NAME"]
const NORWAY := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR",
	"HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR",
	"CLUB NAME"]
const SWEDEN := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR",
	"HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR",
	"CLUB NAME"]
const ARTICLE_18 := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "AWAY GOALS", "WINS",
	"COEFFICIENT"]


const STEPS := {
	"points": "POINTS", "gd": "GOAL DIFFERENCE", "gf": "GOALS FOR", "wins": "WINS",
	"h2h_points": "HEAD-TO-HEAD POINTS", "h2h_gd": "HEAD-TO-HEAD GOAL DIFFERENCE",
	"h2h_gf": "HEAD-TO-HEAD GOALS FOR", "fair_play": "FEWEST FAIR PLAY POINTS",
	"h2h_away_games": "AWAY GAMES IN DIRECT ENCOUNTERS",
	"away_gf": "TOTAL AWAY GOALS", "away_gd": "AWAY GOAL DIFFERENCE",
	"away_goals_rate": "AWAY GOALS PER AWAY MATCH", "home_gd": "HOME GOAL DIFFERENCE",
	"home_goals_rate": "HOME GOALS PER HOME MATCH", "lots": "SEEDED LOTS",
	"name": "CLUB NAME", "club_name": "CLUB NAME",
}


static func pick(competition_id: String, rules: Dictionary) -> Array:
	var order: Variant = rules.get("tiebreak_order", [])
	if order is Array and not (order as Array).is_empty():
		return (order as Array).map(func(step: Variant) -> String:
			return str(STEPS.get(str(step), str(step).to_upper())))
	if bool(rules.get("wins_before_gd", false)):
		return WINS
	var country := LeagueTiers.country_of(competition_id)
	if country == "Greece":
		return GREEK if competition_id == "GSL" else GREEK_TWO
	if country == "Turkey":
		return TURKEY
	if country == "Czechia" or country == "Poland":
		return CZECH
	if country == "Austria":
		return AUSTRIA
	if country == "Norway":
		return NORWAY
	if country == "Sweden":
		return SWEDEN
	return DEFAULT
