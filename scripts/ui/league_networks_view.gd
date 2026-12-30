class_name LeagueNetworksView
extends RefCounted


const FILTERS := ["all", "affiliations", "multi_club", "pact"]
const CHIP_LABELS := {"all": "ALL", "affiliations": "AFFILIATIONS",
	"multi_club": "MULTI-CLUB", "pact": "PACT"}
const PAGE_SIZE := 12
const MOVES_LIMIT := 12
const CORRIDOR_LIMIT := 4
const MOVES_SEASONS := 3


static func build(screen: Object) -> Dictionary:
	var filter := str(screen.get_meta("networks_filter", "all"))
	if not FILTERS.has(filter):
		filter = "all"
	var counts := ClubLinkFlows.counts()
	var chips: Array = []
	for key in FILTERS:
		chips.append({"id": "networks:filter:" + str(key),
			"label": "%s %d" % [str(CHIP_LABELS[key]), int(counts.get(key, 0))],
			"filter": key, "selected": filter == str(key)})
	var page := LeagueMarketView.band(screen, "networks", ClubLinkFlows.links(filter),
		PAGE_SIZE, "id", {})
	var index := LeagueMarketView.season_index(screen)
	var since := maxi(index - MOVES_SEASONS + 1, 0)
	return {"date": LeagueMarketView.date(screen), "touch": bool(screen.touch),
		"filter": filter, "chips": chips, "links": page.get("rows", []), "page": page,
		"moves": ClubLinkFlows.recent_moves(since, MOVES_LIMIT),
		"corridors": ClubLinkFlows.corridors(index, CORRIDOR_LIMIT), "counts": counts}
