class_name LeagueViewClubBuilders
extends RefCounted


static func market_hub(screen: Object) -> Dictionary:
	return LeagueMarketView.hub(screen)


static func market_deal(screen: Object) -> Dictionary:
	return LeagueMarketDealView.deal(screen)


static func market_war(screen: Object) -> Dictionary:
	return LeagueMarketWarView.war(screen)


static func market_news(screen: Object) -> Dictionary:
	return LeagueMarketView.news(screen)


static func market_networks(screen: Object) -> Dictionary:
	return LeagueNetworksView.build(screen)


static func jobs(screen: Object) -> Dictionary:
	return JobView.hub(screen)


static func job(screen: Object) -> Dictionary:
	return JobView.episode(screen)


static func job_pick(screen: Object) -> Dictionary:
	return JobView.pick(screen)


static func europe_hub(screen: Object) -> Dictionary:
	return LeagueEuropeView.hub(screen)


static func europe_stage(screen: Object) -> Dictionary:
	return LeagueEuropeView.stage(screen)


static func europe_draw(screen: Object) -> Dictionary:
	return LeagueEuropeView.draw(screen)


static func conmebol_hub(screen: Object) -> Dictionary:
	return LeagueConmebolView.hub(screen)


static func conmebol_stage(screen: Object) -> Dictionary:
	return LeagueConmebolView.stage(screen)


static func afc_hub(screen: Object) -> Dictionary:
	return LeagueAfcView.hub(screen)


static func afc_stage(screen: Object) -> Dictionary:
	return LeagueAfcView.stage(screen)
