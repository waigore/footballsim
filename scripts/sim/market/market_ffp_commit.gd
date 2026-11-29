class_name MarketFFPCommit
extends RefCounted


static func check_at_commit(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	if bool(mode.get("force", false)):
		return {"ok": true, "code": "ok", "note": "ffp_override"}
	var buyer := str(deal.get("to_club_id", ""))
	if buyer == "":
		return {"ok": true, "code": "ok"}
	if MarketFFPMeasure.embargoed(buyer):
		return {"ok": false, "code": "ffp", "note": MarketFFP.EMBARGO}
	if int(projection(deal).get("remaining", 0)) < 0:
		return {"ok": false, "code": "ffp", "note": "headroom"}
	return {"ok": true, "code": "ok"}


static func projected_cost(deal: Dictionary) -> int:
	var fee := int(deal.get("fee", 0))
	var cost := MarketFinance.amortisation(fee, int(deal.get("years", 1)))
	cost += int(deal.get("wage", 0)) * 52
	cost += MarketAttribution.buyer_cost(deal) - fee
	return maxi(cost, 0)


static func projection(deal: Dictionary, season: int = -1) -> Dictionary:
	var cost := projected_cost(deal)
	var room := MarketFFPMeasure.headroom(str(deal.get("to_club_id", "")), season)
	return {"cost": cost, "headroom": room, "remaining": room - cost, "fits": room - cost >= 0}
