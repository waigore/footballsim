class_name LeaguePlanRows
extends RefCounted


static func clubs_x(rect: Rect2, kickoff: String, font: Font) -> float:
	if kickoff == "":
		return rect.position.x + LeagueBlock.INSET
	return rect.position.x + 8.0 + InterestNames.width(font, kickoff, 10) + 8.0

