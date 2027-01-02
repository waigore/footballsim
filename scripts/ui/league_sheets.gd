class_name LeagueSheets
extends RefCounted


var hub := LeagueSheet.new()
var start := LeagueStartSheet.new()
var load_sheet := LeagueLoadSheet.new()
var book := LeagueBook.new()
var system := LeagueSystemSheet.new()
var stats := LeagueStatsSheet.new()
var interest := LeagueInterestSheet.new()
var interest_news := LeagueInterestNewsSheet.new()
var pulse := LeaguePulseSheet.new()
var setup := LeagueSetupSheet.new()
var place := LeaguePlaceSheet.new()
var player_interest := LeaguePlayerInterestSheet.new()
var player_brief := LeaguePlayerBrief.new()
var europe := LeagueEuropeSheet.new()
var europe_stage := LeagueEuropeStage.new()
var europe_draw := LeagueEuropeDraw.new()
var conmebol := LeagueConmebolSheet.new()
var afc := LeagueAfcSheet.new()
var cups := LeagueCupsSheet.new()
var friendly := LeagueFriendlySheet.new()
var cup := LeagueCupSheet.new()
var bracket := LeagueCupBracket.new()
var cup_draw := LeagueCupDrawSheet.new()
var transfers := LeagueTransferSheet.new()
var deal := LeagueDealSheet.new()
var war := LeagueWarSheet.new()
var news := LeagueNewsSheet.new()
var news_hub := LeagueNewsHubSheet.new()
var news_article := LeagueNewsArticleSheet.new()
var networks := LeagueNetworksSheet.new()
var jobs := LeagueJobsSheet.new()
var job := LeagueJobSheet.new()
var job_pick := LeagueJobPickSheet.new()
var rules := LeagueRulesSheet.new()
var detail := LeagueDetailSheet.new()

var _by_name: Dictionary = {}


func _init() -> void:
	_by_name = {
		"hub": hub,
		"start": start,
		"load_sheet": load_sheet,
		"book": book,
		"system": system,
		"stats": stats,
		"interest": interest,
		"interest_news": interest_news,
		"pulse": pulse,
		"setup": setup,
		"place": place,
		"player_interest": player_interest,
		"player_brief": player_brief,
		"europe": europe,
		"europe_stage": europe_stage,
		"europe_draw": europe_draw,
		"conmebol": conmebol,
		"afc": afc,
		"cups": cups,
		"friendly": friendly,
		"cup": cup,
		"bracket": bracket,
		"cup_draw": cup_draw,
		"transfers": transfers,
		"deal": deal,
		"war": war,
		"news": news,
		"news_hub": news_hub,
		"news_article": news_article,
		"networks": networks,
		"jobs": jobs,
		"job": job,
		"job_pick": job_pick,
		"rules": rules,
		"detail": detail,
	}


func get_sheet(name: String) -> RefCounted:
	return _by_name.get(name) as RefCounted


func has_sheet(name: String) -> bool:
	return _by_name.has(name)
