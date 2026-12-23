class_name ConstraintCommon
extends RefCounted


const HOME_CLUB := "COALESCE((SELECT hl.parent_club_id FROM player_loan hl WHERE hl.player_id = p.id " \
	+ "AND hl.status = 'active' AND COALESCE(hl.deal_id, '') = '' LIMIT 1), p.club_id, '')"


static func breach(id: String, detail: String, deal_id: String = "") -> Dictionary:
	return {"id": id, "detail": detail, "deal_id": deal_id}


static func marks(count: int) -> String:
	var out := PackedStringArray()
	for _i in range(count):
		out.append("?")
	return ", ".join(out)


static func scoped(ctx: Dictionary, column: String = "l.deal_id") -> String:
	if str(ctx.get("deal_id", "")) == "":
		return ""
	return " AND " + column + " = ?"


static func binds(ctx: Dictionary, base: Array = []) -> Array:
	var out: Array = base.duplicate()
	if str(ctx.get("deal_id", "")) != "":
		out.append(str(ctx["deal_id"]))
	return out


static func deals(ctx: Dictionary, extra: String = "") -> Array:
	var sql := "SELECT * FROM deal WHERE state = 'signed'" + extra + scoped(ctx, "id") \
		+ " ORDER BY id LIMIT 400;"
	return PLDatabase.rows(sql, binds(ctx))


static func cash_marks() -> String:
	return marks(MarketFinance.CASH_KINDS.size())
