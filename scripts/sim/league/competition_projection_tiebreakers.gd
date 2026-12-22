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
const ARTICLE_18 := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "AWAY GOALS", "WINS",
	"COEFFICIENT"]


static func pick(competition_id: String, rules: Dictionary) -> Array:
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
	return DEFAULT
