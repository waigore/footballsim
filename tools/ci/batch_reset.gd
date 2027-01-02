extends GdToolsTest


func before_all() -> void:
	LeagueSeasonCore.active = null
	LeagueSave.current = null
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLDatabase.trace_enabled = false
	PLRepository.shared().invalidate()
	TestScratch.save_dir = ""
	NewsIngest.quiet = false
	MarketSandbox.quiet = false
	AddedTimeConstraints.assert_on_breach = false
	AddedTimeConstraints.enabled = false
	AttrLiveConstraints.assert_on_breach = false
	AttrLiveConstraints.enabled = false
	AvailabilityConstraints.audit_enabled = false
	ConditionsConstraints.assert_on_breach = false
	ConditionsConstraints.enabled = false
	DevelopmentConstraints.assert_on_breach = false
	DugoutConstraints.assert_on_breach = false
	DugoutConstraints.enabled = false
	FeederNetworkConstraints.assert_on_breach = false
	FixturesConstraints.assert_on_breach = false
	FoulConstraints.assert_on_breach = false
	FoulConstraints.enabled = false
	FriendliesConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false
	HandballConstraints.enabled = false
	InterestConstraints.assert_on_breach = false
	JobsConstraints.assert_on_breach = false
	KnockoutConstraints.assert_on_breach = false
	LeagueSetupConstraints.assert_on_breach = false
	LeagueTieQuietCache.enabled = false
	LineupConstraints.audit_enabled = false
	LineupSeating.assert_on_breach = false
	LineupSeating.enabled = false
	MarkingConstraints.assert_on_breach = false
	MarkingConstraints.enabled = false
	MatchClockConstraints.assert_on_breach = false
	MatchClockConstraints.enabled = false
	MatchContactConstraints.assert_on_breach = false
	MatchContactConstraints.enabled = false
	MatchKeeperChecks.assert_on_breach = false
	MatchKeeperChecks.enabled = false
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.enabled = false
	MatchPhaseConstraints.assert_on_breach = false
	MatchPhaseConstraints.enabled = false
	MatchPhaseOffside.assert_on_breach = false
	MatchPhaseOffside.enabled = false
	MatchReportConstraints.audit_enabled = false
	MatchShapeConstraints.assert_on_breach = false
	MatchShapeConstraints.enabled = false
	MatchTraceConstraints.assert_on_breach = false
	NewsConstraints.assert_on_breach = false
	PassVolumeConstraints.assert_on_breach = false
	PassVolumeConstraints.enabled = false
	PlayerInterestConstraints.assert_on_breach = false
	PulseConstraints.assert_on_breach = false
	SeasonAdvanceConstraints.assert_on_breach = false
	SeasonGeometryConstraints.audit_enabled = false
	StaminaConstraints.assert_on_breach = false
	StatCohortConstraints.assert_on_breach = false
	StorylineConstraints.audit_enabled = false
