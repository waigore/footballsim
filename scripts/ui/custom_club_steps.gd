class_name CustomClubSteps
extends RefCounted

static var _codes: Array = []


static func rows(draft: CustomClubDraft) -> Array:
	return CustomClubStepPages.rows(draft)


static func nation_codes() -> Array:
	if not _codes.is_empty():
		return _codes
	for row in MarketNationalities.rows():
		var code := str((row as Dictionary).get("code", ""))
		if CustomClubSchema.nation_ok(code):
			_codes.append(code)
	return _codes
