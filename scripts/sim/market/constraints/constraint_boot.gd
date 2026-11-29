class_name ConstraintBoot
extends RefCounted


static func ids() -> Array:
	return ["C-BOOT-01"]


static func check(_ctx: Dictionary) -> Array:
	var out: Array = []
	if not MarketFinance.available():
		return out
	for row in PLDatabase.rows("SELECT * FROM club_finance ORDER BY club_id LIMIT 400;"):
		var club_id := str(row.get("club_id", ""))
		var cash := int(row.get("cash", 0))
		if cash < 0:
			out.append(ConstraintCommon.breach("C-BOOT-01",
				"%s opens with %d in cash" % [club_id, cash]))
		if int(row.get("wage_budget", 0)) > 0 \
				and MarketFinance.annual_wages(club_id) > int(row.get("wage_budget", 0)):
			out.append(ConstraintCommon.breach("C-BOOT-01",
				"%s opens over its wage budget" % club_id))
		if MarketFFPMeasure.headroom(club_id, 0) < 0:
			out.append(ConstraintCommon.breach("C-BOOT-01",
				"%s opens with negative FFP headroom" % club_id))
	return out
